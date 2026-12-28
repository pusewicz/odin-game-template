package main

import "core:fmt"
import "core:hash"
import "core:log"
import "core:mem"
import "core:os"
import "core:slice"
import "core:strings"
import "core:time"

import "../../build/game_info"
import "../shared"

SESSION_MAGIC :: [4]u8{'R', 'P', 'L', 'Y'}
SESSION_FORMAT :: 1
SESSION_SIZE_LIMIT :: 16 * 1024 * 1024
SESSION_HASH_TICKS :: shared.TICKS_PER_SECOND
SESSIONS_KEPT :: 5
@(private = "file")
SESSION_PREFIX :: "replay-"

Session_Header :: struct #packed {
  magic:        [4]u8,
  format:       u32le,
  version:      [32]u8,
  commit:       [48]u8,
  layout:       u64le,
  seed:         u64le,
  save_version: u32le,
  save_size:    u32le,
}

Session_Entry_Kind :: enum u32 {
  Input  = 1,
  Hash   = 2,
  Reload = 3,
  End    = 4,
}

Session_Entry :: struct #packed {
  tick:    u32le,
  kind:    u32le,
  move:    [2]f32le,
  held:    u32le,
  pressed: u32le,
  hash:    u64le,
}

Loaded_Save :: struct {
  version: u32,
  bytes:   []u8,
}

Session :: struct {
  file:  ^os.File,
  tick:  u32,
  size:  int,
  input: shared.Input,
}

session_layout :: proc(m: ^Module) -> u64 {
  parts := [?]u64{m.api.game.layout, m.api.save.layout, shared.layout_hash(shared.Input)}
  return hash.fnv64a(slice.to_bytes(parts[:]))
}

session_checksum :: proc(header: ^Session_Header, save: []u8) -> u32le {
  return u32le(hash.crc32(save, hash.crc32(mem.ptr_to_bytes(header))))
}

session_open :: proc(
  session: ^Session,
  directory: string,
  m: ^Module,
  save: Loaded_Save,
) -> (
  name: string,
  ok: bool,
) {
  remove_old_sessions(directory)
  path: string
  name, path = session_name(directory)
  file, error := os.create(path)
  if error != nil {
    log.warnf("Cannot create the replay file: %v", error)
    return "", false
  }
  session^ = {
    file = file,
  }
  header := Session_Header {
    magic        = SESSION_MAGIC,
    format       = SESSION_FORMAT,
    layout       = u64le(session_layout(m)),
    seed         = u64le(m.seed),
    save_version = u32le(save.version),
    save_size    = u32le(len(save.bytes)),
  }
  copy(header.version[:], game_info.VERSION)
  copy(header.commit[:], game_info.COMMIT)
  checksum := session_checksum(&header, save.bytes)
  write_bytes(session, mem.ptr_to_bytes(&header))
  write_bytes(session, save.bytes)
  write_bytes(session, mem.ptr_to_bytes(&checksum))
  return name, session.file != nil
}

session_input :: proc(session: ^Session, input: shared.Input) {
  if session.file == nil {
    return
  }
  if session.tick == 0 || session.input != input {
    write_entry(
      session,
      {
        kind = u32le(Session_Entry_Kind.Input),
        move = {f32le(input.move.x), f32le(input.move.y)},
        held = u32le(transmute(u32)input.held),
        pressed = u32le(transmute(u32)input.pressed),
      },
    )
    session.input = input
  }
  session.tick += 1
}

session_hash :: proc(session: ^Session, m: ^Module) {
  if session.file == nil || session.tick % SESSION_HASH_TICKS != 0 {
    return
  }
  state_hash := m.api.game_status(m.game).hash
  write_entry(session, {kind = u32le(Session_Entry_Kind.Hash), hash = u64le(state_hash)})
}

session_close :: proc(session: ^Session, kind := Session_Entry_Kind.End) {
  if session.file == nil {
    return
  }
  entry := Session_Entry {
    tick = u32le(session.tick),
    kind = u32le(kind),
  }
  write_bytes(session, mem.ptr_to_bytes(&entry))
  os.close(session.file)
  session.file = nil
}

@(private = "file")
write_entry :: proc(session: ^Session, entry: Session_Entry) {
  if session.size + 2 * size_of(Session_Entry) > SESSION_SIZE_LIMIT {
    log.warn("The replay file is full. The rest of this session is not in it")
    session_close(session)
    return
  }
  entry := entry
  entry.tick = u32le(session.tick)
  write_bytes(session, mem.ptr_to_bytes(&entry))
}

@(private = "file")
write_bytes :: proc(session: ^Session, bytes: []u8) {
  if session.file == nil {
    return
  }
  if _, error := os.write(session.file, bytes); error != nil {
    log.warnf("Cannot write the replay file: %v", error)
    os.close(session.file)
    session.file = nil
    return
  }
  session.size += len(bytes)
}

@(private = "file")
session_name :: proc(directory: string) -> (name, path: string) {
  now := time.now()
  year, month, day := time.date(now)
  hour, minute, second := time.clock(now)
  for number := 0;; number += 1 {
    name = fmt.tprintf(
      "%s%04d%02d%02d-%02d%02d%02d-%d.dat",
      SESSION_PREFIX,
      year,
      int(month),
      day,
      hour,
      minute,
      second,
      number,
    )
    path = fmt.tprintf("%s/%s", directory, name)
    if !os.exists(path) {
      return name, path
    }
  }
}

@(private = "file")
remove_old_sessions :: proc(directory: string) {
  files, error := os.read_all_directory_by_path(directory, context.temp_allocator)
  if error != nil {
    log.warnf("Cannot read the folder of the replay files: %v", error)
    return
  }
  paths := make([dynamic]string, context.temp_allocator)
  for file in files {
    if strings.has_prefix(file.name, SESSION_PREFIX) && strings.has_suffix(file.name, ".dat") {
      append(&paths, file.fullpath)
    }
  }
  slice.sort(paths[:])
  for path in paths[:max(len(paths) - SESSIONS_KEPT + 1, 0)] {
    if remove_error := os.remove(path); remove_error != nil {
      log.warnf("Cannot remove an old replay file: %v", remove_error)
    }
  }
}

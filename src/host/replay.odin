package main

import "core:log"
import "core:mem"
import "core:os"
import "core:slice"
import "core:strings"

import "../../build/game_info"
import "../shared"

Replay_End :: enum {
  None,
  Complete,
  Cut,
  Reloaded,
  Different,
}

Replay :: struct {
  bytes:    []u8,
  header:   Session_Header,
  save:     Loaded_Save,
  entries:  []Session_Entry,
  index:    int,
  tick:     u32,
  input:    shared.Input,
  equal:    u32,
  checks:   int,
  end:      Replay_End,
  reported: bool,
}

replay_load :: proc(replay: ^Replay, path: string) -> bool {
  bytes, error := os.read_entire_file(path, context.allocator)
  if error != nil {
    log.errorf("Cannot read the replay file: %v", error)
    return false
  }
  if !replay_parse(replay, bytes) {
    log.error("The file is not a replay of this format, or its start is damaged")
    replay_destroy(replay)
    return false
  }
  return true
}

replay_destroy :: proc(replay: ^Replay) {
  delete(replay.bytes)
  replay^ = {}
}

replay_is_loaded :: proc(replay: ^Replay) -> bool {
  return replay.bytes != nil
}

replay_fits :: proc(replay: ^Replay, m: ^Module) -> bool {
  version := field_text(&replay.header.version)
  commit := field_text(&replay.header.commit)
  if version != game_info.VERSION || commit != game_info.COMMIT {
    log.warnf(
      "The replay is from version %s, commit %s. This game is version %s, commit %s. The result can be different",
      version,
      commit,
      game_info.VERSION,
      game_info.COMMIT,
    )
    return false
  }
  if u64(replay.header.layout) != session_layout(m) {
    log.warn("The types of the rules changed after the replay. The result can be different")
    return false
  }
  if commit == "none" || strings.has_suffix(commit, "-dirty") {
    log.warnf("The commit %s does not identify the rules. The result can be different", commit)
  }
  return true
}

replay_begin :: proc(replay: ^Replay, m: ^Module) -> bool {
  replay_fits(replay, m)
  save := replay.save
  if save.version != 0 && !m.api.game_load(m.game, save.version, save.bytes) {
    log.errorf("The game cannot use the save of version %d in the replay", save.version)
    return false
  }
  return true
}

replay_input :: proc(replay: ^Replay) -> (input: shared.Input, ok: bool) {
  if replay.end != .None {
    return {}, false
  }
  for replay.index < len(replay.entries) {
    entry := &replay.entries[replay.index]
    if u32(entry.tick) != replay.tick {
      break
    }
    switch Session_Entry_Kind(entry.kind) {
    case .Input:
      replay.input = {
        move    = {f32(entry.move.x), f32(entry.move.y)},
        held    = transmute(shared.Actions)u32(entry.held),
        pressed = transmute(shared.Actions)u32(entry.pressed),
      }
    case .Hash:
    case .Reload:
      replay.end = .Reloaded
      return {}, false
    case .End:
      replay.end = .Complete
      return {}, false
    }
    replay.index += 1
  }
  if replay.index == len(replay.entries) && replay.tick >= cut_tick(replay.entries) {
    replay.end = .Cut
    return {}, false
  }
  replay.tick += 1
  return replay.input, true
}

replay_hash :: proc(replay: ^Replay, m: ^Module) {
  if replay.index >= len(replay.entries) {
    return
  }
  entry := &replay.entries[replay.index]
  if Session_Entry_Kind(entry.kind) != .Hash || u32(entry.tick) != replay.tick {
    return
  }
  replay.index += 1
  if u64(entry.hash) != m.api.game_status(m.game).hash {
    replay.end = .Different
    return
  }
  replay.checks += 1
  replay.equal = replay.tick
}

replay_report :: proc(replay: ^Replay) -> (equal: bool) {
  if !replay.reported {
    replay.reported = true
    switch replay.end {
    case .None:
      log.infof("The replay stopped before its end, at tick %d", replay.tick)
    case .Complete:
      log.infof("The replay is complete, at tick %d", replay.tick)
    case .Cut:
      log.warnf(
        "The replay file has no end. The last ticks are a guess, up to tick %d",
        replay.tick,
      )
    case .Reloaded:
      log.warnf("The code was reloaded at tick %d. The replay is not valid after it", replay.tick)
    case .Different:
      log.errorf(
        "The replay is different at tick %d. It was equal at tick %d",
        replay.tick,
        replay.equal,
      )
    }
    log.infof("%d state hashes are equal", replay.checks)
  }
  return replay.end != .Different
}

replay_parse :: proc(replay: ^Replay, bytes: []u8) -> bool {
  replay^ = {
    bytes = bytes,
  }
  rest := bytes
  if len(rest) < size_of(Session_Header) {
    return false
  }
  mem.copy(&replay.header, raw_data(rest), size_of(Session_Header))
  rest = rest[size_of(Session_Header):]
  size := int(replay.header.save_size)
  checksum: u32le
  if replay.header.magic != SESSION_MAGIC ||
     replay.header.format != SESSION_FORMAT ||
     len(rest) < size + size_of(checksum) {
    return false
  }
  replay.save = {u32(replay.header.save_version), rest[:size]}
  mem.copy(&checksum, raw_data(rest[size:]), size_of(checksum))
  if checksum != session_checksum(&replay.header, replay.save.bytes) {
    return false
  }
  rest = rest[size + size_of(checksum):]
  count := len(rest) / size_of(Session_Entry)
  entries := slice.reinterpret([]Session_Entry, rest[:count * size_of(Session_Entry)])
  replay.entries = entries[:good_entries(entries)]
  return true
}

@(private = "file")
good_entries :: proc(entries: []Session_Entry) -> int {
  tick: u32le
  for entry, index in entries {
    known :=
      entry.kind >= u32le(min(Session_Entry_Kind)) && entry.kind <= u32le(max(Session_Entry_Kind))
    if !known || entry.tick < tick {
      return index
    }
    tick = entry.tick
  }
  return len(entries)
}

@(private = "file")
cut_tick :: proc(entries: []Session_Entry) -> u32 {
  if len(entries) == 0 {
    return 0
  }
  last := u32(entries[len(entries) - 1].tick)
  return (last / SESSION_HASH_TICKS + 1) * SESSION_HASH_TICKS
}

@(private = "file")
field_text :: proc(field: ^[$N]u8) -> string {
  return strings.truncate_to_byte(string(field[:]), 0)
}

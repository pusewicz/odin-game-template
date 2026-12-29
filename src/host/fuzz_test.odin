package main

import "base:runtime"
import "core:math/rand"
import "core:mem"
import "core:slice"
import "core:testing"

import "../shared"
import "engine:storage"

@(private = "file")
FUZZ_ROUNDS :: #config(FUZZ_ROUNDS, 20_000)
@(private = "file")
FUZZ_SEED :: #config(FUZZ_SEED, 1)
@(private = "file")
PAYLOAD_LIMIT :: 200
@(private = "file")
STEP_LIMIT :: 300

@(private = "file", rodata)
EDGE_NUMBERS := [?]u32{0, 1, 2, 4, 16, 0x7fffffff, 0x80000000, 0xfffffffe, 0xffffffff}

@(private = "file")
random_bytes :: proc(bytes: []u8) {
  for &byte in bytes {
    byte = u8(rand.uint32())
  }
}

@(private = "file")
damage_bytes :: proc(bytes: ^[dynamic]u8) {
  for _ in 0 ..= rand.int_max(4) {
    if len(bytes) < size_of(u32) {
      append(bytes, u8(rand.uint32()))
      continue
    }
    switch rand.int_max(4) {
    case 0:
      bytes[rand.int_max(len(bytes))] ~= 1 << uint(rand.int_max(8))
    case 1:
      number := rand.choice(EDGE_NUMBERS[:])
      place := rand.int_max(len(bytes) - size_of(u32) + 1)
      copy(bytes[place:], mem.ptr_to_bytes(&number))
    case 2:
      resize(bytes, rand.int_max(len(bytes)))
    case 3:
      append(bytes, u8(rand.uint32()))
    }
  }
}

@(private = "file")
exact_copy :: proc(bytes: []u8) -> []u8 {
  return slice.clone(bytes, runtime.heap_allocator())
}

@(private = "file")
seal_replay :: proc(bytes: []u8) {
  if len(bytes) < size_of(Session_Header) + size_of(u32le) {
    return
  }
  header: Session_Header
  copy(mem.ptr_to_bytes(&header), bytes)
  rest := bytes[size_of(Session_Header):]
  header.magic = SESSION_MAGIC
  header.format = SESSION_FORMAT
  header.save_size %= u32le(len(rest) - size_of(u32le) + 1)
  size := int(header.save_size)
  checksum := session_checksum(&header, rest[:size])
  copy(bytes, mem.ptr_to_bytes(&header))
  copy(rest[size:], mem.ptr_to_bytes(&checksum))
}

@(private = "file")
random_replay :: proc(bytes: ^[dynamic]u8) {
  clear(bytes)
  save: [PAYLOAD_LIMIT]u8
  save_size := rand.int_max(len(save) + 1)
  random_bytes(save[:save_size])
  header := Session_Header {
    magic        = SESSION_MAGIC,
    format       = SESSION_FORMAT,
    save_version = 1,
    save_size    = u32le(save_size),
  }
  checksum := session_checksum(&header, save[:save_size])
  append(bytes, ..mem.ptr_to_bytes(&header))
  append(bytes, ..save[:save_size])
  append(bytes, ..mem.ptr_to_bytes(&checksum))
  tick: u32
  count := rand.int_max(12)
  for _ in 0 ..< count {
    entry := Session_Entry {
      tick = u32le(tick),
      kind = u32le(1 + rand.int_max(len(Session_Entry_Kind))),
      held = u32le(rand.uint32()),
    }
    append(bytes, ..mem.ptr_to_bytes(&entry))
    tick += u32(rand.int_max(40))
  }
}

@(private = "file")
replay_fault :: proc(bytes: []u8, m: ^Module) -> (parsed: bool, fault: string) {
  replay: Replay
  if !replay_parse(&replay, bytes) {
    return false, ""
  }
  start := size_of(Session_Header) + size_of(u32le) + len(replay.save.bytes)
  if start + len(replay.entries) * size_of(Session_Entry) > len(bytes) {
    return true, "The entries are longer than the file"
  }
  for index in 1 ..< len(replay.entries) {
    if replay.entries[index].tick < replay.entries[index - 1].tick {
      return true, "The ticks go back"
    }
  }
  for _ in 0 ..< STEP_LIMIT {
    replay_input(&replay) or_break
    replay_hash(&replay, m)
    if replay.index > len(replay.entries) {
      return true, "The replay reads after its last entry"
    }
  }
  return true, ""
}

@(test)
damaged_replays_are_refused_or_safe :: proc(t: ^testing.T) {
  state := rand.create(u64(FUZZ_SEED))
  context.random_generator = rand.default_random_generator(&state)
  m: Module
  testing.expect(t, module_init(&m, 1))
  defer module_destroy(&m)
  bytes: [dynamic]u8
  defer delete(bytes)
  accepted, refused: int
  for round in 0 ..< FUZZ_ROUNDS {
    random_replay(&bytes)
    whole := round % 4 == 0
    if !whole {
      damage_bytes(&bytes)
    }
    if round % 4 == 1 {
      seal_replay(bytes[:])
    }
    file := exact_copy(bytes[:])
    defer delete(file, runtime.heap_allocator())
    parsed, fault := replay_fault(file, &m)
    accepted += int(parsed)
    refused += int(!parsed)
    good := fault == "" && (parsed || !whole)
    if !testing.expectf(t, good, "Seed %d, round %d: %q, %x", FUZZ_SEED, round, fault, file) {
      return
    }
  }
  testing.expect(t, accepted > 0 && refused > 0)
}

@(test)
damaged_saves_are_refused_or_safe :: proc(t: ^testing.T) {
  state := rand.create(u64(FUZZ_SEED))
  context.random_generator = rand.default_random_generator(&state)
  m: Module
  testing.expect(t, module_init(&m, 1))
  defer module_destroy(&m)
  bytes: [dynamic]u8
  defer delete(bytes)
  loaded, refused: int
  for round in 0 ..< FUZZ_ROUNDS {
    payload: [PAYLOAD_LIMIT]u8
    size := m.api.save.size if round % 2 == 0 else rand.int_max(len(payload) + 1)
    random_bytes(payload[:size])
    version := u32(rand.int_max(4))
    whole := round % 4 < 2
    clear(&bytes)
    formatted := storage.save_format(version, payload[:size])
    append(&bytes, ..formatted)
    delete(formatted)
    if !whole {
      damage_bytes(&bytes)
    }
    file := exact_copy(bytes[:])
    defer delete(file, runtime.heap_allocator())
    data, found, ok := storage.save_parse(file)
    good := !whole || (ok && found == version && slice.equal(data, payload[:size]))
    if ok {
      again := storage.save_format(found, data)
      defer delete(again)
      good &&= slice.equal(again, file)
    }
    if !testing.expectf(t, good, "Seed %d, round %d: %x", FUZZ_SEED, round, file) {
      return
    }
    if ok && m.api.game_load(m.game, found, data) {
      loaded += 1
      m.api.game_step(m.game, shared.Input{})
    } else {
      refused += 1
    }
  }
  testing.expect(t, loaded > 0 && refused > 0)
}

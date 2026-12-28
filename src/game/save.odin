package game

import "../shared"

SAVE_VERSION :: 1
@(private = "file")
SAVE_WORDS :: 32

// GAME: replace the count with what a player keeps between two runs.
Save :: struct {
  count: u32,
}

#assert(size_of(Save) <= SAVE_WORDS * size_of(u64))

@(private = "file", rodata)
SAVE_STEPS := [SAVE_VERSION]shared.Save_Step{{size = size_of(Save)}}

save_write :: proc(state: ^State, data: []u8) {
  copy(data, ([^]u8)(&state.save)[:size_of(Save)])
}

save_read :: proc(state: ^State, version: u32, data: []u8) -> bool {
  words: [SAVE_WORDS]u64
  shared.save_upgrade(SAVE_STEPS[:], version, data, words[:]) or_return
  state.save = (^Save)(&words)^
  return true
}

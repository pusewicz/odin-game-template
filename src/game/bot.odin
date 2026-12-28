package game

import "core:math/linalg"

import "../shared"

// GAME: replace with a bot that finishes one run of your game.
@(private = "file")
ARRIVED_DISTANCE :: 1.0

@(private = "file", rodata)
POINTS := [?][2]f32{{40, 40}, {260, 40}, {260, 120}, {40, 120}}

bot_input :: proc(state: ^State) -> shared.Input {
  if bot_finished(state) {
    return {}
  }
  offset := POINTS[state.beeps] - state.square.position
  if linalg.length(offset) < ARRIVED_DISTANCE {
    return {pressed = {.Primary}}
  }
  return {move = linalg.normalize(offset)}
}

bot_finished :: proc(state: ^State) -> bool {
  return state.beeps >= len(POINTS)
}

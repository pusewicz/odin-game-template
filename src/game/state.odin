package game

import "core:math/linalg"

import "../shared"

ROOM_SIZE :: shared.CANVAS_SMALLEST
SQUARE_SIZE :: 16
SQUARE_SPEED :: 80
@(private = "file", rodata)
SQUARE_LIMIT := [2]f32{f32(ROOM_SIZE.x - SQUARE_SIZE), f32(ROOM_SIZE.y - SQUARE_SIZE)}

// GAME: replace the square, its state and its rules with your own.
// Keep the names state_init, state_step and state_is_valid.
Square :: struct {
  position: [2]f32,
  previous: [2]f32,
}

State :: struct {
  seed:          u64,
  random:        Random,
  tick:          u64,
  square:        Square,
  beeps:         int,
  save:          Save,
  save_revision: int,
}

state_init :: proc(state: ^State, seed: u64) {
  state^ = {}
  state.seed = seed
  state.random.state = seed
  for &position, axis in state.square.position {
    position = f32(random_index(&state.random, int(SQUARE_LIMIT[axis]) + 1))
  }
  state.square.previous = state.square.position
}

state_step :: proc(state: ^State, input: shared.Input) {
  state.tick += 1
  move_square(&state.square, input.move)
  if .Primary in input.pressed {
    state.beeps += 1
    state.save.count += 1
    state.save_revision += 1
  }
}

state_is_valid :: proc(state: ^State) -> bool {
  for position, axis in state.square.position {
    if !(position >= 0 && position <= SQUARE_LIMIT[axis]) {
      return false
    }
  }
  return true
}

@(private = "file")
move_square :: proc(square: ^Square, move: [2]f32) {
  direction := move
  if length := linalg.length(move); length > 1 {
    direction /= length
  }
  square.previous = square.position
  square.position += direction * SQUARE_SPEED * shared.TICK_SECONDS
  square.position = linalg.clamp(square.position, [2]f32{}, SQUARE_LIMIT)
}

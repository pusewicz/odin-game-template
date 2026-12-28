#+build !freestanding
package game

import "core:mem"
import "core:testing"

import "../shared"

@(private = "file")
LIMIT_TICKS :: 60 * shared.TICKS_PER_SECOND

@(private = "file")
play :: proc(state: ^State) {
  context.allocator = mem.panic_allocator()
  context.temp_allocator = mem.panic_allocator()
  for !bot_finished(state) && state.tick < LIMIT_TICKS {
    state_step(state, bot_input(state))
  }
}

@(test)
the_same_seed_gives_the_same_game :: proc(t: ^testing.T) {
  first, second, other: State
  state_init(&first, 7)
  state_init(&second, 7)
  state_init(&other, 8)
  testing.expect(t, first.square != other.square)
  play(&first)
  play(&second)
  testing.expect(t, bot_finished(&first))
  testing.expect(t, first == second)
}

@(test)
the_square_stays_inside_the_screen :: proc(t: ^testing.T) {
  for move in ([4][2]f32{{-1, -0.3}, {1, 0.3}, {0.2, -1}, {-0.2, 1}}) {
    state: State
    state_init(&state, 3)
    for _ in 0 ..< 10 * shared.TICKS_PER_SECOND {
      state_step(&state, {move = move})
      testing.expect(t, state_is_valid(&state))
    }
  }
}

@(test)
one_press_counts_one_time_and_changes_the_save :: proc(t: ^testing.T) {
  state: State
  state_init(&state, 1)
  state_step(&state, {pressed = {.Primary}})
  state_step(&state, {held = {.Primary}})
  testing.expect_value(t, state.beeps, 1)
  testing.expect_value(t, state.save, Save{count = 1})
  testing.expect_value(t, state.save_revision, 1)
}

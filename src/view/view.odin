package view

import "core:fmt"
import "core:math/linalg"

import "../game"
import "../shared"

State :: struct {
  beeps: int,
  menu:  Menu,
}

state_init :: proc(state: ^State, rules: ^game.State) {
  state^ = {
    beeps = rules.beeps,
  }
}

// GAME: replace the drawing and the sounds of the square.
// Keep the calls of the menu.
state_update :: proc(
  state: ^State,
  rules: ^game.State,
  input: shared.View_Input,
  settings: ^shared.Settings,
  frame: ^shared.Frame,
) {
  input := input
  if rules.beeps > state.beeps {
    shared.frame_sound(frame, int(Sound.Beep))
  }
  state.beeps = rules.beeps

  frame.background = DARK
  canvas := shared.picture_canvas(frame)
  room := [2]f32{f32(game.ROOM_SIZE.x), f32(game.ROOM_SIZE.y)}
  corner := linalg.floor((canvas - room) / 2)
  square := &rules.square
  position := linalg.lerp(square.previous, square.position, input.tick_fraction)
  draw_picture(frame, .Square, corner + linalg.round(position), ACCENT)
  draw_interface(rules, &input, &TEXTS[settings.language], frame)
  menu_update(&state.menu, input, settings, frame)
  menu_draw(&state.menu, &input, settings, frame)
}

@(private = "file")
draw_interface :: proc(
  rules: ^game.State,
  input: ^shared.View_Input,
  texts: ^[Text]string,
  frame: ^shared.Frame,
) {
  buffer: [128]u8
  draw_text(frame, fmt.bprintf(buffer[:], texts[.Count], rules.save.count), {6, 6}, LIGHT)
  draw_hint(frame, texts[.Hint], &input.prompts[.Primary], shared.picture_canvas(frame).y - 14)
}

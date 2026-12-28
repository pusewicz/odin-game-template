package shared

PROMPT_LIMIT :: 20

// GAME: add your actions. The menu needs those that are here.
Action :: enum u8 {
  Up,
  Down,
  Left,
  Right,
  Primary,
  Menu,
}

Actions :: bit_set[Action;u32]

Input :: struct {
  move:    [2]f32,
  held:    Actions,
  pressed: Actions,
}

Device :: enum u8 {
  Keyboard,
  Gamepad,
}

Prompt :: struct {
  name:          [dynamic; PROMPT_LIMIT]u8,
  position_name: [dynamic; PROMPT_LIMIT]u8,
}

package platform

import sdl "vendor:sdl3"

import "../../shared"

Codes :: [shared.Action]int

Captured :: struct {
  device: shared.Device,
  action: shared.Action,
  code:   int,
}

// GAME: choose the default keys, and below them the default buttons.
@(private, rodata)
DEFAULT_KEYS := Codes {
  .Up      = int(sdl.Scancode.W),
  .Down    = int(sdl.Scancode.S),
  .Left    = int(sdl.Scancode.A),
  .Right   = int(sdl.Scancode.D),
  .Primary = int(sdl.Scancode.SPACE),
  .Menu    = int(sdl.Scancode.ESCAPE),
}

@(private, rodata)
DEFAULT_BUTTONS := Codes {
  .Up      = int(sdl.GamepadButton.DPAD_UP) + BUTTON_OFFSET,
  .Down    = int(sdl.GamepadButton.DPAD_DOWN) + BUTTON_OFFSET,
  .Left    = int(sdl.GamepadButton.DPAD_LEFT) + BUTTON_OFFSET,
  .Right   = int(sdl.GamepadButton.DPAD_RIGHT) + BUTTON_OFFSET,
  .Primary = int(sdl.GamepadButton.SOUTH) + BUTTON_OFFSET,
  .Menu    = int(sdl.GamepadButton.START) + BUTTON_OFFSET,
}

@(private = "file", rodata)
EXTRA_KEYS := [?]struct {
  code:   sdl.Scancode,
  action: shared.Action,
}{{.UP, .Up}, {.DOWN, .Down}, {.LEFT, .Left}, {.RIGHT, .Right}, {.RETURN, .Primary}}

KEY_LIMIT :: int(max(sdl.Scancode))
BUTTON_LIMIT :: int(max(sdl.GamepadButton)) + BUTTON_OFFSET
@(private)
BUTTON_OFFSET :: 1

bindings_codes :: proc(settings: ^shared.Settings, device: shared.Device) -> Codes {
  codes := DEFAULT_KEYS if device == .Keyboard else DEFAULT_BUTTONS
  chosen := &settings.keys if device == .Keyboard else &settings.buttons
  for code, action in chosen {
    if code != 0 {
      codes[action] = code
    }
  }
  return codes
}

bindings_assign :: proc(settings: ^shared.Settings, captured: Captured) {
  codes := bindings_codes(settings, captured.device)
  chosen := &settings.keys if captured.device == .Keyboard else &settings.buttons
  for code, action in codes {
    if code == captured.code && action != captured.action {
      chosen[action] = codes[captured.action]
    }
  }
  chosen[captured.action] = captured.code
}

bindings_have_conflict :: proc(settings: ^shared.Settings, device: shared.Device) -> bool {
  codes := bindings_codes(settings, device)
  for first in shared.Action {
    for second in shared.Action {
      if first < second && codes[first] == codes[second] {
        return true
      }
    }
  }
  return false
}

@(private)
find_action :: proc(codes: ^Codes, code: int) -> (action: shared.Action, ok: bool) {
  for bound, candidate in codes {
    if bound == code {
      return candidate, true
    }
  }
  return {}, false
}

@(private)
find_key_action :: proc(codes: ^Codes, code: sdl.Scancode) -> (action: shared.Action, ok: bool) {
  if action, ok = find_action(codes, int(code)); ok {
    return action, true
  }
  for entry in EXTRA_KEYS {
    if entry.code == code {
      return entry.action, true
    }
  }
  return {}, false
}

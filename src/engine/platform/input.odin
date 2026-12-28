package platform

import "core:math/linalg"
import sdl "vendor:sdl3"

import "../../shared"

Window_Input :: struct {
  using input: shared.Input,
  device:      shared.Device,
  captured:    Maybe(Captured),
  full_screen: Maybe(bool),
  interrupted: bool,
}

@(private)
Device_State :: struct {
  held:       [shared.Device]shared.Actions,
  stick:      [2]f32,
  stick_held: shared.Actions,
}

@(private = "file")
STICK_DEAD_ZONE :: 0.2
@(private = "file")
STICK_PRESS :: 0.5
@(private = "file")
AXIS_RANGE :: 32767

window_take_input :: proc(window: ^Window) -> Window_Input {
  devices := &window.devices
  input := window.input
  input.held = devices.held[.Keyboard] | devices.held[.Gamepad]
  input.move = move_direction(input.held, devices.stick)
  window.input = {
    device = input.device,
  }
  return input
}

window_set_bindings :: proc(window: ^Window, settings: ^shared.Settings) {
  for &codes, device in window.codes {
    codes = bindings_codes(settings, device)
  }
  window.devices = {}
}

move_direction :: proc(held: shared.Actions, stick: [2]f32) -> [2]f32 {
  move := stick
  move.x += f32(int(.Right in held)) - f32(int(.Left in held))
  move.y += f32(int(.Down in held)) - f32(int(.Up in held))
  length := linalg.length(move)
  return move / length if length > 1 else move
}

@(private)
input_handle_event :: proc(window: ^Window, event: sdl.Event) {
  #partial switch event.type {
  case .KEY_DOWN, .KEY_UP:
    handle_key(window, event.key)
  case .GAMEPAD_BUTTON_DOWN, .GAMEPAD_BUTTON_UP:
    code := int(event.gbutton.button) + BUTTON_OFFSET
    action, bound := find_action(&window.codes[.Gamepad], code)
    handle_code(window, .Gamepad, code, action, bound, event.gbutton.down)
  case .WINDOW_FOCUS_LOST:
    window.devices = {}
    window.away += {.Unfocused}
    window.input.interrupted = true
  case .WINDOW_FOCUS_GAINED:
    window.away -= {.Unfocused}
  case .WINDOW_MINIMIZED:
    window.away += {.Minimized}
    window.input.interrupted = true
  case .WINDOW_RESTORED, .WINDOW_MAXIMIZED:
    window.away -= {.Minimized}
  case .WINDOW_ENTER_FULLSCREEN:
    window.input.full_screen = true
  case .WINDOW_LEAVE_FULLSCREEN:
    window.input.full_screen = false
  case .GAMEPAD_ADDED:
    if window.gamepad == nil {
      window.gamepad = sdl.OpenGamepad(event.gdevice.which)
    }
  case .GAMEPAD_REMOVED:
    if window.gamepad != nil && sdl.GetGamepadID(window.gamepad) == event.gdevice.which {
      sdl.CloseGamepad(window.gamepad)
      window.gamepad = nil
      window.input.interrupted |= window.input.device == .Gamepad
      window.devices = {}
      open_first_gamepad(window)
    }
  }
}

@(private)
input_poll_gamepad :: proc(window: ^Window) {
  if window.gamepad == nil || .Unfocused in window.away {
    return
  }
  x := f32(sdl.GetGamepadAxis(window.gamepad, .LEFTX)) / AXIS_RANGE
  y := f32(sdl.GetGamepadAxis(window.gamepad, .LEFTY)) / AXIS_RANGE
  input_move_stick(window, {x, y})
}

@(private)
input_move_stick :: proc(window: ^Window, raw: [2]f32) {
  devices := &window.devices
  devices.stick = stick_position(raw)
  if devices.stick != {} {
    window.input.device = .Gamepad
  }
  held: shared.Actions
  if devices.stick.x < -STICK_PRESS {
    held += {.Left}
  }
  if devices.stick.x > STICK_PRESS {
    held += {.Right}
  }
  if devices.stick.y < -STICK_PRESS {
    held += {.Up}
  }
  if devices.stick.y > STICK_PRESS {
    held += {.Down}
  }
  window.input.pressed += held - devices.stick_held
  devices.stick_held = held
}

@(private)
stick_position :: proc(raw: [2]f32) -> [2]f32 {
  length := linalg.length(raw)
  if length < STICK_DEAD_ZONE {
    return {}
  }
  return raw / length * min((length - STICK_DEAD_ZONE) / (1 - STICK_DEAD_ZONE), 1)
}

@(private = "file")
handle_key :: proc(window: ^Window, event: sdl.KeyboardEvent) {
  if event.repeat || (event.down && event.mod & sdl.KMOD_GUI != {}) {
    return
  }
  action, bound := find_key_action(&window.codes[.Keyboard], event.scancode)
  handle_code(window, .Keyboard, int(event.scancode), action, bound, event.down)
}

@(private = "file")
handle_code :: proc(
  window: ^Window,
  device: shared.Device,
  code: int,
  action: shared.Action,
  bound, down: bool,
) {
  if down {
    window.input.device = device
    if wanted, capturing := window.capture.?; capturing {
      window.input.captured = Captured{device, wanted, code}
      window.capture = nil
      return
    }
  }
  if !bound {
    return
  }
  held := &window.devices.held[device]
  if down {
    held^ += {action}
    window.input.pressed += {action}
  } else {
    held^ -= {action}
  }
}

@(private = "file")
open_first_gamepad :: proc(window: ^Window) {
  count: i32
  gamepads := sdl.GetGamepads(&count)
  defer sdl.free(gamepads)
  if count > 0 {
    window.gamepad = sdl.OpenGamepad(gamepads[0])
  }
}

package platform

import sdl "vendor:sdl3"

import "../../shared"

@(private)
Family :: enum {
  Xbox,
  PlayStation,
  Nintendo,
}

window_prompts :: proc(window: ^Window) -> (prompts: [shared.Action]shared.Prompt) {
  type := sdl.GetGamepadType(window.gamepad) if window.gamepad != nil else .STANDARD
  for &prompt, action in prompts {
    if window.input.device == .Gamepad {
      button := sdl.GamepadButton(window.codes[.Gamepad][action] - BUTTON_OFFSET)
      append(&prompt.name, button_name(type, button))
      append(&prompt.position_name, button_name(type, button))
    } else {
      code := sdl.Scancode(window.codes[.Keyboard][action])
      append(&prompt.name, string(sdl.GetKeyName(sdl.GetKeyFromScancode(code, {}, false))))
      append(&prompt.position_name, string(sdl.GetScancodeName(code)))
    }
  }
  return prompts
}

@(private)
button_name :: proc(type: sdl.GamepadType, button: sdl.GamepadButton) -> string {
  switch sdl.GetGamepadButtonLabelForType(type, button) {
  case .A:
    return "A"
  case .B:
    return "B"
  case .X:
    return "X"
  case .Y:
    return "Y"
  case .CROSS:
    return "×"
  case .CIRCLE:
    return "○"
  case .SQUARE:
    return "□"
  case .TRIANGLE:
    return "△"
  case .UNKNOWN:
  }
  names: [Family]string
  #partial switch button {
  case .BACK:
    names = {
      .Xbox        = "View",
      .PlayStation = "Create",
      .Nintendo    = "-",
    }
  case .START:
    names = {
      .Xbox        = "Menu",
      .PlayStation = "Options",
      .Nintendo    = "+",
    }
  case .LEFT_SHOULDER:
    names = {
      .Xbox        = "LB",
      .PlayStation = "L1",
      .Nintendo    = "L",
    }
  case .RIGHT_SHOULDER:
    names = {
      .Xbox        = "RB",
      .PlayStation = "R1",
      .Nintendo    = "R",
    }
  case:
    return string(sdl.GetGamepadStringForButton(button))
  }
  return names[gamepad_family(type)]
}

@(private = "file")
gamepad_family :: proc(type: sdl.GamepadType) -> Family {
  #partial switch type {
  case .PS3, .PS4, .PS5:
    return .PlayStation
  case .NINTENDO_SWITCH_PRO,
       .NINTENDO_SWITCH_JOYCON_LEFT,
       .NINTENDO_SWITCH_JOYCON_RIGHT,
       .NINTENDO_SWITCH_JOYCON_PAIR,
       .GAMECUBE:
    return .Nintendo
  }
  return .Xbox
}

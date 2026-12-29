package platform

import "core:sync"
import "core:testing"
import sdl "vendor:sdl3"

import "../../shared"

@(private = "file")
window_create_fake :: proc() -> Window {
  window: Window
  settings := shared.settings_default()
  window_set_bindings(&window, &settings)
  return window
}

@(private = "file")
send_key :: proc(window: ^Window, code: sdl.Scancode, down: bool, mod := sdl.Keymod{}) {
  event: sdl.Event
  event.type = .KEY_DOWN if down else .KEY_UP
  event.key.scancode = code
  event.key.down = down
  event.key.mod = mod
  input_handle_event(window, event)
}

@(private = "file")
send_button :: proc(window: ^Window, button: sdl.GamepadButton) {
  event: sdl.Event
  event.type = .GAMEPAD_BUTTON_DOWN
  event.gbutton.button = u8(button)
  event.gbutton.down = true
  input_handle_event(window, event)
}

@(private = "file")
send_window_event :: proc(window: ^Window, type: sdl.EventType) {
  event: sdl.Event
  event.type = type
  input_handle_event(window, event)
}

@(private = "file")
system_lock: sync.Mutex

@(test)
a_short_press_between_two_frames_is_not_lost :: proc(t: ^testing.T) {
  window := window_create_fake()
  send_key(&window, .SPACE, true)
  send_key(&window, .SPACE, false)
  input := window_take_input(&window)
  testing.expect_value(t, input.pressed, shared.Actions{.Primary})
  testing.expect_value(t, input.held, shared.Actions{})
  testing.expect_value(t, window_take_input(&window).pressed, shared.Actions{})
}

@(test)
keys_and_stick_move_with_full_speed_at_most :: proc(t: ^testing.T) {
  window := window_create_fake()
  send_key(&window, .D, true)
  testing.expect_value(t, window_take_input(&window).move, [2]f32{1, 0})
  window.devices.stick = {1, 0}
  testing.expect_value(t, window_take_input(&window).move, [2]f32{1, 0})
}

@(test)
system_shortcuts_do_not_play :: proc(t: ^testing.T) {
  window := window_create_fake()
  send_key(&window, .W, true, sdl.KMOD_LGUI)
  testing.expect_value(t, window_take_input(&window).held, shared.Actions{})
}

@(test)
lost_focus_and_a_minimized_window_interrupt_the_game :: proc(t: ^testing.T) {
  window := window_create_fake()
  send_key(&window, .W, true)
  send_window_event(&window, .WINDOW_FOCUS_LOST)
  input := window_take_input(&window)
  testing.expect(t, input.interrupted)
  testing.expect_value(t, input.held, shared.Actions{})
  testing.expect(t, window.away != {})
  testing.expect(t, !window_take_input(&window).interrupted)
  send_window_event(&window, .WINDOW_FOCUS_GAINED)
  testing.expect(t, window.away == {})
  send_window_event(&window, .WINDOW_MINIMIZED)
  testing.expect(t, window_take_input(&window).interrupted)
  testing.expect(t, window.away != {})
  send_window_event(&window, .WINDOW_RESTORED)
  testing.expect(t, window.away == {})
}

@(test)
the_stick_has_a_dead_zone_and_presses_one_time :: proc(t: ^testing.T) {
  testing.expect_value(t, stick_position({0.1, 0.1}), [2]f32{})
  testing.expect_value(t, stick_position({0, -1}), [2]f32{0, -1})
  window := window_create_fake()
  input_move_stick(&window, {0, 1})
  testing.expect_value(t, window_take_input(&window).pressed, shared.Actions{.Down})
  input_move_stick(&window, {0, 0.9})
  testing.expect_value(t, window_take_input(&window).pressed, shared.Actions{})
}

@(test)
a_captured_key_swaps_with_the_action_that_had_it :: proc(t: ^testing.T) {
  window := window_create_fake()
  settings := shared.settings_default()
  window.capture = .Primary
  send_key(&window, .W, true)
  input := window_take_input(&window)
  testing.expect_value(t, input.pressed, shared.Actions{})
  captured, ok := input.captured.?
  if !testing.expect(t, ok) {
    return
  }
  bindings_assign(&settings, captured)
  window_set_bindings(&window, &settings)
  testing.expect(t, !bindings_have_conflict(&settings, .Keyboard))
  send_key(&window, .W, true)
  testing.expect_value(t, window_take_input(&window).pressed, shared.Actions{.Primary})
  send_key(&window, .SPACE, true)
  testing.expect_value(t, window_take_input(&window).pressed, shared.Actions{.Up})
  settings.keys = {}
  window_set_bindings(&window, &settings)
  send_key(&window, .SPACE, true)
  testing.expect_value(t, window_take_input(&window).pressed, shared.Actions{.Primary})
}

@(test)
an_extra_key_works_until_an_action_takes_it :: proc(t: ^testing.T) {
  window := window_create_fake()
  settings := shared.settings_default()
  send_key(&window, .RETURN, true)
  testing.expect_value(t, window_take_input(&window).pressed, shared.Actions{.Primary})
  bindings_assign(&settings, {.Keyboard, .Menu, int(sdl.Scancode.RETURN)})
  window_set_bindings(&window, &settings)
  send_key(&window, .RETURN, true)
  testing.expect_value(t, window_take_input(&window).pressed, shared.Actions{.Menu})
}

@(test)
prompts_follow_the_device_and_the_gamepad_type :: proc(t: ^testing.T) {
  defer sdl.CleanupTLS()
  window := window_create_fake()
  send_key(&window, .H, true)
  prompts := window_prompts(&window)
  testing.expect_value(t, string(prompts[.Primary].name[:]), "Space")
  send_button(&window, .SOUTH)
  testing.expect_value(t, window_take_input(&window).pressed, shared.Actions{.Primary})
  testing.expect_value(t, window.input.device, shared.Device.Gamepad)
  prompts = window_prompts(&window)
  testing.expect(t, string(prompts[.Primary].name[:]) != "Space")
  testing.expect_value(t, button_name(.XBOXONE, .SOUTH), "A")
  testing.expect_value(t, button_name(.PS5, .SOUTH), "×")
  testing.expect_value(t, button_name(.NINTENDO_SWITCH_PRO, .SOUTH), "B")
  testing.expect_value(t, button_name(.PS5, .START), "Options")
}

@(test)
events_in_the_sdl_queue_pause_and_continue :: proc(t: ^testing.T) {
  defer sdl.CleanupTLS()
  sync.guard(&system_lock)
  window := window_create_fake()
  if !testing.expect(t, sdl.InitSubSystem({.EVENTS})) {
    return
  }
  defer sdl.QuitSubSystem({.EVENTS})
  event: sdl.Event
  event.type = .WINDOW_FOCUS_LOST
  testing.expect(t, sdl.PushEvent(&event))
  poll_events(&window)
  testing.expect(t, window_take_input(&window).interrupted)
  testing.expect(t, window.away != {})
  event.type = .WINDOW_FOCUS_GAINED
  testing.expect(t, sdl.PushEvent(&event))
  event.type = .QUIT
  testing.expect(t, sdl.PushEvent(&event))
  poll_events(&window)
  testing.expect(t, window.away == {})
  testing.expect(t, window.quit_requested)
}

@(test)
a_removed_gamepad_interrupts_the_game :: proc(t: ^testing.T) {
  defer sdl.CleanupTLS()
  sync.guard(&system_lock)
  window := window_create_fake()
  if !testing.expect(t, sdl.InitSubSystem({.GAMEPAD})) {
    return
  }
  defer sdl.QuitSubSystem({.GAMEPAD})
  desc: sdl.VirtualJoystickDesc
  sdl.INIT_INTERFACE(&desc)
  desc.type = u16(sdl.JoystickType.GAMEPAD)
  desc.naxes = 6
  desc.nbuttons = 15
  id := sdl.AttachVirtualJoystick(desc)
  if !testing.expect(t, id != 0) {
    return
  }
  added: sdl.Event
  added.type = .GAMEPAD_ADDED
  added.gdevice.which = id
  input_handle_event(&window, added)
  testing.expect(t, window.gamepad != nil)
  send_button(&window, .SOUTH)
  testing.expect(t, !window_take_input(&window).interrupted)
  testing.expect(t, sdl.DetachVirtualJoystick(id))
  removed := added
  removed.type = .GAMEPAD_REMOVED
  input_handle_event(&window, removed)
  testing.expect(t, window_take_input(&window).interrupted)
}

@(test)
the_default_keys_and_buttons_have_no_conflict :: proc(t: ^testing.T) {
  settings := shared.settings_default()
  testing.expect(t, !bindings_have_conflict(&settings, .Keyboard))
  testing.expect(t, !bindings_have_conflict(&settings, .Gamepad))
}

@(test)
each_key_and_button_name_fits_in_a_prompt :: proc(t: ^testing.T) {
  defer sdl.CleanupTLS()
  for code in sdl.Scancode {
    name := string(sdl.GetScancodeName(code))
    testing.expectf(t, len(name) <= shared.PROMPT_LIMIT, "%q is too long", name)
  }
  for type in sdl.GamepadType {
    for button in sdl.GamepadButton {
      if button != .INVALID {
        name := button_name(type, button)
        testing.expectf(t, len(name) <= shared.PROMPT_LIMIT, "%q is too long", name)
      }
    }
  }
}

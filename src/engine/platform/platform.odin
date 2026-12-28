package platform

import "base:runtime"
import "core:c"
import "core:log"
import "core:strings"
import sdl "vendor:sdl3"

import "../../shared"

Window_Desc :: struct {
  title:   string,
  id:      string,
  version: string,
  size:    [2]int,
  minimum: [2]int,
}

Callbacks :: struct {
  user_data: rawptr,
  start:     proc(user_data: rawptr, window: ^Window) -> bool,
  frame:     proc(user_data: rawptr, window: ^Window),
  stop:      proc(user_data: rawptr),
}

Away :: enum {
  Unfocused,
  Minimized,
}

Window :: struct {
  handle:         ^sdl.Window,
  gamepad:        ^sdl.Gamepad,
  input:          Window_Input,
  devices:        Device_State,
  codes:          [shared.Device]Codes,
  capture:        Maybe(shared.Action),
  away:           bit_set[Away],
  callbacks:      Callbacks,
  saved_context:  runtime.Context,
  quit_requested: bool,
  failed:         bool,
  minimum:        [2]int,
  display:        sdl.DisplayID,
  content_scale:  f32,
}

window_run :: proc(window: ^Window, desc: Window_Desc, callbacks: Callbacks) -> bool {
  window.callbacks = callbacks
  window.saved_context = context
  defer window_destroy(window)
  window_create(window, desc) or_return
  defer callbacks.stop(callbacks.user_data)
  callbacks.start(callbacks.user_data, window) or_return
  if !sdl.AddEventWatch(on_event, window) || !sdl.ShowWindow(window.handle) {
    log.errorf("Cannot show the window: %s", sdl.GetError())
    return false
  }
  defer sdl.RemoveEventWatch(on_event, window)

  for !window.quit_requested {
    poll_events(window)
    if !window.quit_requested {
      callbacks.frame(callbacks.user_data, window)
    }
  }
  return !window.failed
}

window_quit :: proc(window: ^Window, failed := false) {
  window.quit_requested = true
  window.failed |= failed
}

window_set_full_screen :: proc(window: ^Window, full_screen: bool) {
  if !sdl.SetWindowFullscreen(window.handle, full_screen) {
    log.warnf("Cannot change the full screen mode: %s", sdl.GetError())
  }
}

user_directory :: proc(id: string, allocator := context.allocator) -> (path: string, ok: bool) {
  directory := sdl.GetPrefPath(nil, strings.clone_to_cstring(id, context.temp_allocator))
  if directory == nil {
    log.errorf("Cannot find the folder for user data: %s", sdl.GetError())
    return "", false
  }
  defer sdl.free(directory)
  return strings.clone(string(cstring(directory)), allocator), true
}

window_is_visible :: proc(window: ^Window) -> bool {
  return sdl.GetWindowFlags(window.handle) & {.HIDDEN, .MINIMIZED, .OCCLUDED} == {}
}

window_size :: proc(window: ^Window) -> [2]int {
  width, height: c.int
  if !sdl.GetWindowSizeInPixels(window.handle, &width, &height) {
    return {}
  }
  return {int(width), int(height)}
}

show_failure :: proc(title, message: string) {
  shown := sdl.ShowSimpleMessageBox(
    {.ERROR},
    strings.clone_to_cstring(title, context.temp_allocator),
    strings.clone_to_cstring(message, context.temp_allocator),
    nil,
  )
  if !shown {
    log.error(message)
  }
}

@(private = "file")
window_create :: proc(window: ^Window, desc: Window_Desc) -> bool {
  title := strings.clone_to_cstring(desc.title, context.temp_allocator)
  version := strings.clone_to_cstring(desc.version, context.temp_allocator)
  id := strings.clone_to_cstring(desc.id, context.temp_allocator)
  if !sdl.SetAppMetadata(title, version, id) || !sdl.Init({.VIDEO, .GAMEPAD}) {
    log.errorf("Cannot start SDL: %s", sdl.GetError())
    return false
  }
  window.handle = sdl.CreateWindow(
    title,
    c.int(desc.size.x),
    c.int(desc.size.y),
    {.HIDDEN, .RESIZABLE, .HIGH_PIXEL_DENSITY},
  )
  if window.handle == nil {
    log.errorf("Cannot create the window: %s", sdl.GetError())
    return false
  }
  return display_start(window, desc.size, desc.minimum)
}

@(private = "file")
window_destroy :: proc(window: ^Window) {
  sdl.CloseGamepad(window.gamepad)
  sdl.DestroyWindow(window.handle)
  sdl.Quit()
  window.gamepad = nil
  window.handle = nil
}

@(private)
poll_events :: proc(window: ^Window) {
  event: sdl.Event
  display_changed := false
  for sdl.PollEvent(&event) {
    #partial switch event.type {
    case .WINDOW_DISPLAY_CHANGED, .WINDOW_DISPLAY_SCALE_CHANGED:
      display_changed = true
    case .QUIT, .WINDOW_CLOSE_REQUESTED:
      window_quit(window)
    case:
      display_changed |= event.type == .WINDOW_RESTORED || event.type == .WINDOW_LEAVE_FULLSCREEN
      input_handle_event(window, event)
    }
  }
  if display_changed {
    display_follow(window)
  }
  input_poll_gamepad(window)
}

@(private = "file")
on_event :: proc "c" (user_data: rawptr, event: ^sdl.Event) -> bool {
  window := (^Window)(user_data)
  live_resize := event.type == .WINDOW_EXPOSED && event.window.data1 != 0
  if live_resize && !window.quit_requested {
    context = window.saved_context
    window.callbacks.frame(window.callbacks.user_data, window)
  }
  return true
}

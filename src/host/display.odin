package main

import "core:fmt"
import "core:log"
import "core:time"

import "../shared"
import "engine:diagnostics"
import "engine:platform"

@(private = "file")
DISPLAY_LOG_DELAY :: 500 * time.Millisecond
@(private = "file")
DISPLAY_OPTION_TIME :: time.Second

Display_Log :: struct {
  scale:   platform.Window_Scale,
  changed: time.Tick,
  written: bool,
}

display_text :: proc(scale: platform.Window_Scale, layout: shared.Picture_Layout) -> string {
  return fmt.tprintf(
    "window %dx%d, pixels %dx%d, density %v, display scale %v, canvas %dx%d, picture scale %d, full screen %v",
    scale.size.x,
    scale.size.y,
    scale.pixels.x,
    scale.pixels.y,
    scale.density,
    scale.display,
    layout.canvas.x,
    layout.canvas.y,
    shared.canvas_scale(layout, scale.pixels),
    scale.full_screen,
  )
}

display_update :: proc(app: ^App, window: ^platform.Window) {
  state := &app.display
  if app.options.display && time.tick_since(app.started) > DISPLAY_OPTION_TIME {
    platform.window_log_displays(window)
    platform.window_quit(window)
    state.written = false
  }
  scale := platform.window_scale(window)
  changed := scale != state.scale
  if !changed && state.written {
    return
  }
  text := display_text(scale, shared.picture_layout(scale.pixels))
  if changed {
    state.scale = scale
    state.written = false
    state.changed = time.tick_now()
    diagnostics.crash_set_fact("Display", text)
  }
  if window.quit_requested || time.tick_since(state.changed) > DISPLAY_LOG_DELAY {
    log.infof("Display: %s", text)
    state.written = true
  }
}

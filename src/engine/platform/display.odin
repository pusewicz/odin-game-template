package platform

import "core:c"
import "core:log"
import "core:math"
import sdl "vendor:sdl3"

Window_Scale :: struct {
  size:        [2]int,
  pixels:      [2]int,
  density:     f32,
  display:     f32,
  full_screen: bool,
}

@(private)
Area :: struct {
  position: [2]int,
  size:     [2]int,
}

@(private)
Placement :: struct {
  minimum: [2]int,
  size:    [2]int,
  move:    bool,
  target:  [2]int,
}

window_scale :: proc(window: ^Window) -> (scale: Window_Scale) {
  scale.size = window_units(window)
  scale.pixels = window_size(window)
  scale.density = sdl.GetWindowPixelDensity(window.handle)
  scale.display = sdl.GetWindowDisplayScale(window.handle)
  scale.full_screen = .FULLSCREEN in sdl.GetWindowFlags(window.handle)
  return scale
}

log_dpi_awareness :: proc() {
  if awareness := dpi_awareness(); awareness != "" {
    log.infof("DPI awareness before SDL: %s", awareness)
  }
}

window_log_displays :: proc(window: ^Window) {
  if awareness := dpi_awareness(); awareness != "" {
    log.infof("DPI awareness now: %s", awareness)
  }
  log.infof("Video driver: %s", sdl.GetCurrentVideoDriver())
  position: [2]c.int
  sdl.GetWindowPosition(window.handle, &position.x, &position.y)
  current := sdl.GetDisplayForWindow(window.handle)
  log.infof("Window position: %d, %d on display %d", position.x, position.y, current)
  count: c.int
  displays := sdl.GetDisplays(&count)
  defer sdl.free(displays)
  for display in displays[:count] {
    bounds, usable: sdl.Rect
    sdl.GetDisplayBounds(display, &bounds)
    sdl.GetDisplayUsableBounds(display, &usable)
    log.infof(
      "Display %d: %dx%d at %d, %d, usable %dx%d at %d, %d, content scale %v",
      display,
      bounds.w,
      bounds.h,
      bounds.x,
      bounds.y,
      usable.w,
      usable.h,
      usable.x,
      usable.y,
      sdl.GetDisplayContentScale(display),
    )
  }
}

@(private)
first_size :: proc(wanted: [2]int, scale: Window_Scale, available: [2]int) -> [2]int {
  size := [2]f32{f32(wanted.x), f32(wanted.y)} * scale.display / scale.density
  size *= min(1, f32(available.x) / size.x, f32(available.y) / size.y)
  return {int(math.round(size.x)), int(math.round(size.y))}
}

@(private)
smallest_size :: proc(minimum: [2]int, scale: Window_Scale, available: [2]int) -> (size: [2]int) {
  steps := math.ceil(scale.display)
  for axis in 0 ..< 2 {
    units := int(math.ceil(f32(minimum[axis]) * steps / scale.density))
    size[axis] = min(units, available[axis])
  }
  return size
}

@(private)
keep_inside :: proc(position, size: [2]int, area: Area) -> (inside: [2]int) {
  for axis in 0 ..< 2 {
    last := area.position[axis] + area.size[axis] - size[axis]
    inside[axis] = max(min(position[axis], last), area.position[axis])
  }
  return inside
}

@(private)
follow_display :: proc(
  minimum: [2]int,
  scale: Window_Scale,
  window, usable: Area,
  same_display, content_changed: bool,
) -> (
  placement: Placement,
) {
  placement.minimum = smallest_size(minimum, scale, usable.size)
  for axis in 0 ..< 2 {
    size := min(window.size[axis], usable.size[axis])
    placement.size[axis] = max(size, placement.minimum[axis])
  }
  placement.target = keep_inside(window.position, placement.size, usable)
  placement.move = same_display && content_changed && placement.target != window.position
  return placement
}

@(private)
display_start :: proc(window: ^Window, wanted, minimum: [2]int) -> bool {
  usable := usable_area(window) or_return
  scale := window_scale(window)
  size := first_size(wanted, scale, usable.size)
  smallest := smallest_size(minimum, scale, usable.size)
  window.minimum = minimum
  window.display = sdl.GetDisplayForWindow(window.handle)
  window.content_scale = scale.display / scale.density
  if !sdl.SetWindowMinimumSize(window.handle, c.int(smallest.x), c.int(smallest.y)) ||
     !sdl.SetWindowSize(window.handle, c.int(size.x), c.int(size.y)) {
    log.errorf("Cannot set the size of the window: %s", sdl.GetError())
    return false
  }
  center := sdl.WINDOWPOS_CENTERED_DISPLAY(c.int(window.display))
  if !sdl.SetWindowPosition(window.handle, center, center) {
    log.infof("The system places the window: %s", sdl.GetError())
  }
  return true
}

@(private)
display_follow :: proc(window: ^Window) {
  usable, ok := usable_area(window)
  scale := window_scale(window)
  if !ok || scale.density <= 0 {
    return
  }
  if sdl.GetWindowFlags(window.handle) & {.FULLSCREEN, .MAXIMIZED, .MINIMIZED} != {} {
    return
  }
  position: [2]c.int
  sdl.GetWindowPosition(window.handle, &position.x, &position.y)
  area := Area{{int(position.x), int(position.y)}, scale.size}
  display := sdl.GetDisplayForWindow(window.handle)
  content := scale.display / scale.density
  placement := follow_display(
    window.minimum,
    scale,
    area,
    usable,
    same_display = display == window.display,
    content_changed = content != window.content_scale,
  )
  window.display = display
  window.content_scale = content
  minimum := placement.minimum
  done := bool(sdl.SetWindowMinimumSize(window.handle, c.int(minimum.x), c.int(minimum.y)))
  if placement.size != area.size {
    size := placement.size
    done &= bool(sdl.SetWindowSize(window.handle, c.int(size.x), c.int(size.y)))
  }
  if placement.move {
    target := placement.target
    done &= bool(sdl.SetWindowPosition(window.handle, c.int(target.x), c.int(target.y)))
  }
  if !done {
    log.warnf("Cannot fit the window to the display: %s", sdl.GetError())
  }
}

@(private = "file")
usable_area :: proc(window: ^Window) -> (area: Area, ok: bool) {
  usable: sdl.Rect
  if !sdl.GetDisplayUsableBounds(sdl.GetDisplayForWindow(window.handle), &usable) {
    log.errorf("Cannot read the size of the display: %s", sdl.GetError())
    return {}, false
  }
  top, left, bottom, right: c.int
  sdl.GetWindowBordersSize(window.handle, &top, &left, &bottom, &right)
  area.position = {int(usable.x + left), int(usable.y + top)}
  area.size = {int(usable.w - left - right), int(usable.h - top - bottom)}
  return area, area.size.x > 0 && area.size.y > 0
}

@(private = "file")
window_units :: proc(window: ^Window) -> [2]int {
  width, height: c.int
  if !sdl.GetWindowSize(window.handle, &width, &height) {
    return {}
  }
  return {int(width), int(height)}
}

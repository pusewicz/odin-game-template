package shared

MAX_SOUNDS :: 32
MAX_LOOPS :: 8

Sound_Group :: enum u8 {
  Effects,
  Music,
  Interface,
}

Sound_Request :: struct {
  sound: int,
  group: Sound_Group,
  gain:  f32,
  pan:   f32,
  pitch: f32,
}

Loop_Request :: struct {
  handle:        int,
  using request: Sound_Request,
}

Frame :: struct {
  using picture: Picture,
  sounds:        [dynamic; MAX_SOUNDS]Sound_Request,
  loops:         [dynamic; MAX_LOOPS]Loop_Request,
  paused:        bool,
  quit:          bool,
  capture:       Maybe(Action),
}

frame_clear :: proc(frame: ^Frame, layout: Picture_Layout) {
  picture_clear(&frame.picture, layout)
  clear(&frame.sounds)
  clear(&frame.loops)
  frame.paused = false
  frame.quit = false
  frame.capture = nil
}

frame_sound :: proc(
  frame: ^Frame,
  sound: int,
  group := Sound_Group.Effects,
  gain: f32 = 1,
  pan: f32 = 0,
  pitch: f32 = 1,
) {
  added := append(&frame.sounds, Sound_Request{sound, group, gain, pan, pitch})
  assert(added == 1, "MAX_SOUNDS is too small")
}

frame_loop :: proc(
  frame: ^Frame,
  handle: int,
  sound: int,
  group := Sound_Group.Music,
  gain: f32 = 1,
  pan: f32 = 0,
  pitch: f32 = 1,
) {
  request := Sound_Request{sound, group, gain, pan, pitch}
  assert(append(&frame.loops, Loop_Request{handle, request}) == 1, "MAX_LOOPS is too small")
}

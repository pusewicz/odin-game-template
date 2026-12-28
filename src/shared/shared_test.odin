#+build !freestanding
package shared

import "core:hash"
import "core:math"
import "core:mem"
import "core:testing"

@(test)
both_kinds_of_picture_have_room_for_the_smallest_canvas :: proc(t: ^testing.T) {
  smallest := CANVAS_SMALLEST
  for kind in Picture_Kind {
    testing.expect_value(
      t,
      picture_layout(smallest, kind),
      Picture_Layout{pixels = smallest, canvas = smallest, scale = 1},
    )
    for output in ([?][2]int{{}, {1, 5000}, smallest * 3 + 7, {1000, 900}, {3840, 2160}}) {
      layout := picture_layout(output, kind)
      testing.expect(t, layout.canvas.x >= smallest.x && layout.canvas.y >= smallest.y)
      testing.expect_value(t, layout.canvas, layout.pixels / layout.scale)
    }
  }
  testing.expect_value(t, picture_layout(smallest * 4, .Fixed).pixels, smallest)
  testing.expect_value(t, picture_layout(smallest * 4, .Window).pixels, smallest * 4)
  testing.expect_value(t, picture_layout(smallest * 4, .Window).scale, 4)
}

@(test)
the_picture_grows_in_whole_steps :: proc(t: ^testing.T) {
  size := [2]int{320, 180}
  testing.expect_value(t, fit_whole_steps(size, {1280, 720}), Fit{{}, size, {}, {1280, 720}})
  testing.expect_value(t, fit_whole_steps(size, {1280, 800}), Fit{{}, size, {0, 40}, {1280, 720}})
  testing.expect_value(t, fit_whole_steps(size, {1000, 900}), Fit{{}, size, {20, 180}, {960, 540}})
  testing.expect_value(
    t,
    fit_whole_steps(size, {300, 170}),
    Fit{{10, 5}, {300, 170}, {}, {300, 170}},
  )
}

@(test)
a_window_position_becomes_a_canvas_position :: proc(t: ^testing.T) {
  size := [2]int{320, 180}
  Case :: struct {
    point:   [2]f32,
    density: f32,
    output:  [2]int,
    layout:  Picture_Layout,
    canvas:  [2]f32,
    inside:  bool,
  }
  fixed := Picture_Layout{size, size, 1}
  cases := [?]Case {
    {{640, 360}, 1, {1280, 720}, fixed, {160, 90}, true},
    {{640, 360}, 2, {2560, 1440}, fixed, {160, 90}, true},
    {{427, 240}, 1.5, {1281, 720}, fixed, {160.125, 90}, true},
    {{0, 0}, 1, {1280, 800}, fixed, {0, -10}, false},
    {{0, 40}, 1, {1280, 800}, fixed, {0, 0}, true},
    {{0, 20}, 2, {2560, 1600}, fixed, {0, -5}, false},
    {{1279, 759}, 1, {1280, 800}, fixed, {319.75, 179.75}, true},
    {{1280, 760}, 1, {1280, 800}, fixed, {320, 180}, false},
    {{0, 0}, 1, {300, 170}, fixed, {10, 5}, true},
    {{500, 350}, 2, {1000, 700}, {{1000, 700}, {333, 233}, 3}, {1000.0 / 3, 700.0 / 3}, false},
    {{250, 175}, 2, {1000, 700}, {{1000, 700}, {333, 233}, 3}, {500.0 / 3, 350.0 / 3}, true},
  }
  for c in cases {
    canvas, inside := window_to_canvas(c.point, c.density, c.output, c.layout)
    near := math.abs(canvas.x - c.canvas.x) < 0.001 && math.abs(canvas.y - c.canvas.y) < 0.001
    testing.expectf(t, near && inside == c.inside, "%v gives %v, %v", c, canvas, inside)
  }
}

@(test)
the_layout_hash_finds_changes_that_keep_the_size :: proc(t: ^testing.T) {
  Before :: struct {
    inner: struct {
      health: f32,
      speed:  f32,
    },
  }
  Swapped :: struct {
    inner: struct {
      speed:  f32,
      health: f32,
    },
  }
  Retyped :: struct {
    inner: struct {
      health: i32,
      speed:  f32,
    },
  }
  before := layout_hash(type_of(Before{}.inner))
  testing.expect_value(t, layout_hash(type_of(Before{}.inner)), before)
  testing.expect(t, layout_hash(type_of(Swapped{}.inner)) != before)
  testing.expect(t, layout_hash(type_of(Retyped{}.inner)) != before)
}

@(test)
the_layout_hash_follows_procedure_parameters :: proc(t: ^testing.T) {
  Before :: struct {
    update: proc(input: ^struct {
        x: f32,
      }),
  }
  After :: struct {
    update: proc(input: ^struct {
        y: f32,
      }),
  }
  testing.expect(t, layout_hash(type_of(Before{}.update)) != layout_hash(type_of(After{}.update)))
}

@(test)
frame_requests_are_kept_until_the_next_clear :: proc(t: ^testing.T) {
  frame := new(Frame)
  defer free(frame)
  frame_sprite(frame, {size = {1, 1}})
  frame_sound(frame, 3)
  frame_loop(frame, 7, 2, gain = 0.5)
  testing.expect_value(t, len(frame.sprites), 1)
  testing.expect_value(t, frame.sounds[0], Sound_Request{3, .Effects, 1, 0, 1})
  testing.expect_value(t, frame.loops[0], Loop_Request{7, {2, .Music, 0.5, 0, 1}})
  frame_clear(frame, {scale = 1})
  testing.expect_value(t, len(frame.sprites) + len(frame.sounds) + len(frame.loops), 0)
}

@(test)
math_gives_the_same_bits_on_each_system :: proc(t: ^testing.T) {
  sum: u64
  for step in 1 ..= 2000 {
    x := f32(step) * 0.37
    values := [?]f32 {
      math.sin(x),
      math.cos(x),
      math.tan(x),
      math.ln(x),
      math.pow(x, 1.3),
      math.exp(x * 0.01),
    }
    wide := [?]f64{math.ln(f64(x)), math.pow(f64(x), 1.3), math.exp(f64(x) * 0.01)}
    sum = hash.fnv64a(mem.ptr_to_bytes(&values), sum)
    sum = hash.fnv64a(mem.ptr_to_bytes(&wide), sum)
  }
  testing.expect_value(t, sum, 3480249316860166591)
}

@(private = "file")
Save_First :: struct {
  count: u32,
}

@(private = "file")
Save_Second :: struct {
  best, count: u32,
}

@(private = "file")
Save_Third :: struct {
  count: u64,
  best:  u32,
  extra: u32,
}

@(test)
a_save_goes_through_each_upgrade_after_its_version :: proc(t: ^testing.T) {
  steps := [?]Save_Step{{size_of(Save_First), proc(data: rawptr) {
        old := (^Save_First)(data)^
        (^Save_Second)(data)^ = {
          best  = 100,
          count = old.count,
        }
      }}, {size_of(Save_Second), proc(data: rawptr) {
        old := (^Save_Second)(data)^
        (^Save_Third)(data)^ = {
          count = u64(old.count),
          best  = old.best,
          extra = 5,
        }
      }}, {size = size_of(Save_Third)}}
  first := Save_First{7}
  second := Save_Second{30, 8}
  third := Save_Third{9, 40, 1}
  buffer: [4]u64
  testing.expect(t, save_upgrade(steps[:], 1, mem.ptr_to_bytes(&first), buffer[:]))
  testing.expect_value(t, (^Save_Third)(&buffer)^, Save_Third{7, 100, 5})
  testing.expect(t, save_upgrade(steps[:], 2, mem.ptr_to_bytes(&second), buffer[:]))
  testing.expect_value(t, (^Save_Third)(&buffer)^, Save_Third{8, 30, 5})
  testing.expect(t, save_upgrade(steps[:], 3, mem.ptr_to_bytes(&third), buffer[:]))
  testing.expect_value(t, (^Save_Third)(&buffer)^, third)
  testing.expect(t, !save_upgrade(steps[:], 0, mem.ptr_to_bytes(&first), buffer[:]))
  testing.expect(t, !save_upgrade(steps[:], 4, mem.ptr_to_bytes(&third), buffer[:]))
  testing.expect(t, !save_upgrade(steps[:], 3, mem.ptr_to_bytes(&first), buffer[:]))
  testing.expect_value(t, (^Save_Third)(&buffer)^, third)
}

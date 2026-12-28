package platform

import "core:testing"

import "../../shared"

@(private = "file")
WANTED :: [2]int{1280, 720}
@(private = "file")
MINIMUM :: [2]int{320, 180}

@(test)
the_first_window_fits_the_scale_and_the_display :: proc(t: ^testing.T) {
  cases := [?]struct {
    name:             string,
    density, display: f32,
    available:        [2]int,
    size, minimum:    [2]int,
  } {
    {"Windows 100 %", 1, 1, {2560, 1360}, {1280, 720}, {320, 180}},
    {"Windows 125 %", 1, 1.25, {1920, 1000}, {1600, 900}, {640, 360}},
    {"Windows 150 %", 1, 1.5, {2560, 1360}, {1920, 1080}, {640, 360}},
    {"Windows 200 %", 1, 2, {3840, 2064}, {2560, 1440}, {640, 360}},
    {"Windows 200 %, small", 1, 2, {1920, 990}, {1760, 990}, {640, 360}},
    {"macOS", 2, 2, {1728, 1000}, {1280, 720}, {320, 180}},
    {"macOS without Retina", 1, 1, {1920, 1000}, {1280, 720}, {320, 180}},
    {"Wayland 150 %", 1.5, 1.5, {1707, 900}, {1280, 720}, {427, 240}},
    {"Wayland 200 %", 2, 2, {1920, 1040}, {1280, 720}, {320, 180}},
    {"X11 200 %", 1, 2, {3840, 2100}, {2560, 1440}, {640, 360}},
    {"Narrow display", 1, 1, {600, 1000}, {600, 338}, {320, 180}},
  }
  for c in cases {
    scale := Window_Scale {
      density = c.density,
      display = c.display,
    }
    size := first_size(WANTED, scale, c.available)
    testing.expectf(t, size == c.size, "%s: the size is %v", c.name, size)
    minimum := smallest_size(MINIMUM, scale, c.available)
    testing.expectf(t, minimum == c.minimum, "%s: the minimum is %v", c.name, minimum)
    pixels := [2]int{int(f32(minimum.x) * c.density), int(f32(minimum.y) * c.density)}
    for kind in shared.Picture_Kind {
      text := shared.canvas_scale(shared.picture_layout(pixels, kind), pixels)
      testing.expectf(
        t,
        f32(text) >= c.display,
        "%s: the smallest text has scale %d",
        c.name,
        text,
      )
    }
  }
}

@(test)
the_window_stays_in_the_display_when_its_scale_changes :: proc(t: ^testing.T) {
  usable := Area{{0, 0}, {2560, 1360}}
  double := Window_Scale {
    density = 1,
    display = 2,
  }
  window := Area{{1200, 600}, {2560, 1440}}
  placement := follow_display(MINIMUM, double, window, usable, true, true)
  testing.expect_value(t, placement, Placement{{640, 360}, {2560, 1360}, true, {0, 0}})

  window = {{1500, 500}, {1280, 720}}
  placement = follow_display(MINIMUM, double, window, usable, true, true)
  testing.expect_value(t, placement, Placement{{640, 360}, {1280, 720}, true, {1280, 500}})
  placement = follow_display(MINIMUM, double, window, usable, false, true)
  testing.expect(t, !placement.move)
  placement = follow_display(MINIMUM, double, window, usable, true, false)
  testing.expect(t, !placement.move)

  window = {{-1900, 40}, {400, 200}}
  usable = {{-1920, 30}, {1920, 1050}}
  placement = follow_display(MINIMUM, double, window, usable, true, true)
  testing.expect_value(t, placement, Placement{{640, 360}, {640, 360}, false, {-1900, 40}})
}

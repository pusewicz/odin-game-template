#+build !freestanding
package view

import "core:image/png"
import "core:mem"
import "core:strings"
import "core:testing"

import "../game"
import "../shared"

@(private)
Fixture :: struct {
  rules:    game.State,
  view:     State,
  settings: shared.Settings,
  frame:    shared.Frame,
}

@(private)
fixture_create :: proc() -> ^Fixture {
  fixture := new(Fixture)
  fixture.settings = shared.settings_default()
  game.state_init(&fixture.rules, 1)
  state_init(&fixture.view, &fixture.rules)
  return fixture
}

@(private)
fixture_update :: proc(
  fixture: ^Fixture,
  input := shared.View_Input{seconds = 1.0 / 60},
  layout := shared.Picture_Layout{shared.CANVAS_SMALLEST, shared.CANVAS_SMALLEST, 1},
) {
  context.allocator = mem.panic_allocator()
  context.temp_allocator = mem.panic_allocator()
  shared.frame_clear(&fixture.frame, layout)
  state_update(&fixture.view, &fixture.rules, input, &fixture.settings, &fixture.frame)
}

@(private = "file")
fixture_press :: proc(fixture: ^Fixture, actions: ..shared.Action) {
  for action in actions {
    fixture_update(fixture, {pressed = {action}})
  }
}

@(test)
the_whole_font_draws_inside_the_atlas :: proc(t: ^testing.T) {
  fixture := fixture_create()
  defer free(fixture)
  draw_text(&fixture.frame, " ~", {}, shared.WHITE)
  last := fixture.frame.sprites[len(fixture.frame.sprites) - 1]
  testing.expect_value(t, last.source, [2]f32{240, 40})
  draw_text(&fixture.frame, "△", {}, shared.WHITE)
  last = fixture.frame.sprites[len(fixture.frame.sprites) - 1]
  testing.expect_value(t, last.source, [2]f32{120, 136})
  testing.expect_value(t, text_width("aßc"), 18)
}

@(private = "file")
glyph_is_visible :: proc(atlas: ^png.Image, glyph: int) -> bool {
  extent := [2]int{int(GLYPH_EXTENT.x), int(GLYPH_EXTENT.y)}
  left := glyph % GLYPH_COLUMNS * extent.x
  top := int(GLYPH_ORIGIN.y) + glyph / GLYPH_COLUMNS * extent.y
  if left + extent.x > atlas.width || top + extent.y > atlas.height {
    return false
  }
  for row in top ..< top + extent.y {
    for column in left ..< left + extent.x {
      if atlas.pixels[(row * atlas.width + column) * atlas.channels + 3] > 0 {
        return true
      }
    }
  }
  return false
}

@(test)
the_atlas_and_the_font_have_the_same_letters :: proc(t: ^testing.T) {
  atlas, error := png.load_from_bytes(ATLAS, {.alpha_add_if_missing}, context.temp_allocator)
  if !testing.expect_value(t, error, nil) {
    return
  }
  space, _ := font_glyph(' ')
  fixed_space, _ := font_glyph(0xa0)
  count := font_glyph_count()
  for glyph in 0 ..< count {
    blank := glyph == space || glyph == fixed_space
    testing.expectf(
      t,
      glyph_is_visible(atlas, glyph) != blank,
      "Letter %d is wrong in the atlas",
      glyph,
    )
  }
  testing.expect(t, !glyph_is_visible(atlas, count), "The atlas has more letters than the font")
  last, _ := font_glyph('△')
  testing.expect_value(t, last, count - 1)
  testing.expect(
    t,
    font_has("Łódź, Čeština, Français, Ñandú, Þór, “…” – € ← ↑ → ↓"),
  )
  testing.expect(t, !font_has("Ж"))
}

@(test)
each_language_has_all_texts_and_the_font_has_their_letters :: proc(t: ^testing.T) {
  for texts, language in TEXTS {
    for text, id in texts {
      testing.expectf(t, len(text) > 0, "%v has no text for %v", language, id)
      testing.expectf(t, font_has(text), "The font has not all letters of %v %v", language, id)
      english := TEXTS[.English][id]
      for mark in ([2]string{"%", "@"}) {
        same := strings.count(text, mark) == strings.count(english, mark)
        testing.expectf(t, same, "%v %v has a wrong number of %s", language, id, mark)
      }
      testing.expectf(t, text_width(text) <= 180, "%v %v is too wide", language, id)
    }
  }
}

@(test)
the_menu_pauses_and_changes_the_settings :: proc(t: ^testing.T) {
  fixture := fixture_create()
  defer free(fixture)
  fixture_update(fixture)
  testing.expect(t, !fixture.frame.paused)
  fixture_press(fixture, .Menu)
  testing.expect(t, fixture.frame.paused)
  fixture_press(fixture, .Down, .Primary, .Left)
  testing.expect_value(t, fixture.settings.volumes[.Master], 7)
  fixture_press(fixture, .Up, .Up, .Right)
  testing.expect_value(t, fixture.settings.language, shared.Language.German)
  fixture_press(fixture, .Menu, .Menu)
  testing.expect(t, !fixture.frame.paused)
  fixture_press(fixture, .Menu, .Up, .Primary)
  testing.expect(t, fixture.frame.quit)
}

@(test)
the_menu_asks_for_a_new_key :: proc(t: ^testing.T) {
  fixture := fixture_create()
  defer free(fixture)
  fixture_press(fixture, .Menu, .Down, .Down, .Primary, .Down, .Primary)
  action, waiting := fixture.frame.capture.?
  testing.expect(t, waiting)
  testing.expect_value(t, action, shared.Action.Down)
  fixture_update(fixture, {captured = true})
  testing.expect(t, fixture.frame.capture == nil)
  fixture.settings.keys[.Up] = 5
  fixture_press(fixture, .Up, .Up, .Up, .Primary)
  testing.expect_value(t, fixture.settings.keys, [shared.Action]int{})
}

@(test)
an_interruption_opens_the_menu :: proc(t: ^testing.T) {
  fixture := fixture_create()
  defer free(fixture)
  fixture_update(fixture, {interrupted = true})
  testing.expect(t, fixture.frame.paused)
  testing.expect_value(t, len(fixture.frame.sounds), 0)
}

@(test)
a_missing_letter_in_a_key_name_selects_the_position_name :: proc(t: ^testing.T) {
  prompt: shared.Prompt
  append(&prompt.name, "Щ")
  append(&prompt.position_name, "O")
  testing.expect_value(t, prompt_text(&prompt), "O")
}

@(test)
a_mirrored_picture_reads_the_same_place_from_the_right :: proc(t: ^testing.T) {
  fixture := fixture_create()
  defer free(fixture)
  draw_picture(&fixture.frame, .Square, {3, 4})
  draw_picture(&fixture.frame, .Square, {3, 4}, mirrored = true)
  plain, mirrored := fixture.frame.sprites[0], fixture.frame.sprites[1]
  testing.expect_value(t, mirrored.position, plain.position)
  testing.expect_value(t, mirrored.size, plain.size)
  testing.expect_value(t, mirrored.source, plain.source + {TILE_EXTENT.x, 0})
  testing.expect_value(t, mirrored.extent, plain.extent * {-1, 1})
}

@(test)
each_picture_is_in_the_atlas :: proc(t: ^testing.T) {
  atlas, error := png.load_from_bytes(ATLAS, {.alpha_add_if_missing}, context.temp_allocator)
  if !testing.expect_value(t, error, nil) {
    return
  }
  testing.expect_value(t, atlas.depth, 8)
  extent := int(TILE_EXTENT.x)
  for picture in Picture {
    visible := false
    left := int(picture) * extent
    if left + extent <= atlas.width {
      for row in 0 ..< extent {
        for column in left ..< left + extent {
          visible ||= atlas.pixels[(row * atlas.width + column) * atlas.channels + 3] > 0
        }
      }
    }
    testing.expectf(t, visible, "assets/atlas.png has no picture for %v", picture)
  }
}

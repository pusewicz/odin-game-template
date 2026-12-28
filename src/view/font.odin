package view

import "core:math"
import "core:strings"
import "core:unicode/utf8"

import "../shared"

GLYPH_EXTENT :: [2]f32{6, 8}
GLYPH_COLUMNS :: 16
GLYPH_ORIGIN :: [2]f32{0, 16}
FONT_FIRST :: ' '
FONT_LAST :: '~'
FONT_EXTRA :: "äöüÄÖÜß×○□△"
PROMPT_HEIGHT :: 10
@(private = "file")
SHADE :: shared.Color{0.06, 0.07, 0.12, 1}

font_glyph :: proc(letter: rune) -> (glyph: int, ok: bool) {
  if letter >= FONT_FIRST && letter <= FONT_LAST {
    return int(letter - FONT_FIRST), true
  }
  index := int(FONT_LAST - FONT_FIRST) + 1
  for extra in FONT_EXTRA {
    if extra == letter {
      return index, true
    }
    index += 1
  }
  return 0, false
}

font_has :: proc(text: string) -> bool {
  for letter in text {
    if _, ok := font_glyph(letter); !ok {
      return false
    }
  }
  return true
}

text_width :: proc(text: string) -> f32 {
  return f32(utf8.rune_count_in_string(text)) * GLYPH_EXTENT.x
}

draw_text :: proc(frame: ^shared.Frame, text: string, position: [2]f32, color: shared.Color) {
  draw_glyphs(frame, text, position + 1, SHADE)
  draw_glyphs(frame, text, position, color)
}

prompt_text :: proc(prompt: ^shared.Prompt) -> string {
  name := string(prompt.name[:])
  return name if len(name) > 0 && font_has(name) else string(prompt.position_name[:])
}

prompt_width :: proc(prompt: ^shared.Prompt) -> f32 {
  return text_width(prompt_text(prompt)) + 5
}

draw_prompt :: proc(frame: ^shared.Frame, prompt: ^shared.Prompt, position: [2]f32) {
  size := [2]f32{prompt_width(prompt), PROMPT_HEIGHT}
  draw_box(frame, position + {1, 0}, size - {2, 0}, SHADE)
  draw_box(frame, position + {0, 1}, size - {0, 2}, SHADE)
  draw_box(frame, position + 1, size - 2, LIGHT)
  draw_glyphs(frame, prompt_text(prompt), position + {3, 1}, SHADE)
}

draw_centered :: proc(frame: ^shared.Frame, text: string, top: f32, color: shared.Color) {
  left := math.floor((shared.picture_canvas(&frame.picture).x - text_width(text)) / 2)
  draw_text(frame, text, {left, top}, color)
}

draw_right :: proc(frame: ^shared.Frame, text: string, right: [2]f32, color: shared.Color) {
  draw_text(frame, text, {right.x - text_width(text), right.y}, color)
}

draw_hint :: proc(frame: ^shared.Frame, text: string, prompt: ^shared.Prompt, top: f32) {
  mark := strings.index_rune(text, PROMPT_MARK)
  before, after := text[:mark], text[mark + 1:]
  width := text_width(before) + prompt_width(prompt) + text_width(after)
  left := math.floor((shared.picture_canvas(&frame.picture).x - width) / 2)
  draw_text(frame, before, {left, top}, LIGHT)
  left += text_width(before)
  draw_prompt(frame, prompt, {left, top - 1})
  draw_text(frame, after, {left + prompt_width(prompt), top}, LIGHT)
}

@(private = "file")
draw_glyphs :: proc(frame: ^shared.Frame, text: string, position: [2]f32, color: shared.Color) {
  left := position.x
  for letter in text {
    glyph, ok := font_glyph(letter)
    if !ok {
      glyph, _ = font_glyph('?')
    }
    cell := [2]f32{f32(glyph % GLYPH_COLUMNS), f32(glyph / GLYPH_COLUMNS)}
    source := GLYPH_ORIGIN + cell * GLYPH_EXTENT
    shared.frame_sprite(frame, {{left, position.y}, GLYPH_EXTENT, source, GLYPH_EXTENT, color})
    left += GLYPH_EXTENT.x
  }
}

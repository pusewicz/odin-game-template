---
name: add-content
description: Lists the files that change together for a new sprite, sound, loop, text, language, action, button, shader or setting in this game. Use before you add or rename one of them.
---

# Add content

`rake` finds each missing part marked "found by". Prove the result with the skill `verify-change`.

## Sprite

1. Draw it in `assets/atlas.png`: 16 x 16 pixels in the first row, after the last picture. The example makes the atlas with `rake assets:draw`: change `assets/draw.rb`, or delete it and draw by hand.
2. Add a value at the end of `Picture` in `src/view/atlas.odin`. An empty place in the atlas is found by a test.
3. Call `draw_picture` in `src/view/view.odin`. `mirrored` turns it to the left. No check finds a picture that is never drawn: look at `rake shot`.

## Sound or loop

1. Add a WAV file in `assets/sounds`.
2. Add a value and a `#load` in `src/view/sounds.odin`. A missing one is found by the compiler.
3. Call `shared.frame_sound` at the event, or `shared.frame_loop` in each frame. A loop fades out when the call stops. The example has no loop. The argument `group` selects
   effects, music or interface. No check finds a sound that is never played.

## Text or language

- Text: add a value in `Text` and a line for each language in `src/view/text.odin`. `@` shows the key or button of an action. A missing language is found by the
  compiler. A letter that the font lacks, a wrong number of `%` or `@`, and a text that is too wide are found by a test.
- Language: add it in `Language` in `src/shared/settings.odin`, and a table in `src/view/text.odin`. The font has the letters of
  Western and Central Europe. For others, add them in `LETTERS` in `assets/draw.rb` and at the same place in `FONT_RANGES` or `FONT_EXTRA` in `src/view/font.odin`, and
  run `rake assets:draw`. The TTF also has Greek and Cyrillic. A test finds a difference between the two lists.
- Font: put a pixel font as TTF in `assets/fonts`, and change `FONT` and `FONT_PIXELS` in `assets/draw.rb`. `FONT_PIXELS` is the size where each pixel of the font is
  one pixel. The script stops if the size is wrong or a letter is larger than its place. Then change `GLYPH_SIZE`, `GLYPH_BASELINE` and `ATLAS_SIZE`, and
  `GLYPH_EXTENT`, `GLYPH_ADVANCE` and `GLYPH_OVERHANG` in `src/view/font.odin`. All letters have the same width.

## Action, key or button

1. `src/shared/input.odin`: add it in `Action`.
2. `src/engine/platform/bindings.odin`: a default key and a default button. A missing one is found by the compiler, and one that is used two
   times by a test.
3. `src/view/menu.odin`: the item in `Item`, in the same order as `Action`, its text, and the two `case` lines with all actions. A missing item is found by the compiler.
   A wrong order is not found: look at the page Controls.
4. `src/view/text.odin`: its name.
5. `src/game`: use it in the rules.

The type `Input` changes, so stop `rake run` and start it again.

## Setting

1. `src/shared/settings.odin`: the field and its default.
2. `src/host/settings.odin`: a line in `settings_entries`, with the limit. A missing line is found by a test.
3. `src/view/menu.odin`: the item, its text, what a press does, and how the value looks. No check finds a setting that is not in the menu.
4. `src/host/main.odin`: apply it in `app_apply_settings`, if the engine needs it.

## Shader or pass

1. Add `<name>.vert.slang` or `<name>.frag.slang` in `src/passes/shaders`. Rake compiles it. A mistake is found by the shader compiler.
2. SDL_GPU needs fixed binding sets in SPIR-V: vertex textures 0, vertex uniforms 1, fragment textures 2, fragment uniforms 3. Write them with
   `vk::binding(slot, set)`, and declare uniforms before storage buffers for Metal.
3. Write the pass in its own file in `src/passes`, with the same procedures as `sprite.odin`: `init`, `load`, `draw`, `destroy`. Load the shaders with their resource
   counts in `renderer.pipeline_create`. Wrong counts are found only by `rake smoke` and `rake smoke:linux`.
4. Call it in `src/passes/passes.odin`. Only the first pass that draws in a texture uses `.CLEAR`, the next ones `.LOAD`. A depth target
   with `cycle` needs `.CLEAR` or `.DONT_CARE` for depth and for stencil.
5. Put its data in `Picture` in `src/shared/picture.odin`, and fill it in `src/view`.

A pass usually needs no change in `src/engine/renderer`. If it needs one, change the renderer.

## Marks

A comment that starts with `GAME:` marks an example part. When you replace the part, tell the person that the mark can go. Do not add marks.

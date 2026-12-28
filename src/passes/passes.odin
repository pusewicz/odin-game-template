package passes

import sdl "vendor:sdl3"

import "../shared"
import "engine:renderer"

// GAME: add your passes here and in the procedures below. passes_draw is the list, in the order of drawing.
Passes :: struct {
  picture:      ^sdl.GPUTexture,
  picture_size: [2]int,
  sprites:      Sprite_Pass,
}

passes_init :: proc(passes: ^Passes, base: ^renderer.Renderer) -> bool {
  return sprite_pass_init(&passes.sprites, base)
}

passes_load :: proc(
  passes: ^Passes,
  base: ^renderer.Renderer,
  assets: shared.Picture_Assets,
) -> bool {
  return sprite_pass_load(&passes.sprites, base, assets.atlas)
}

passes_destroy :: proc(passes: ^Passes, base: ^renderer.Renderer) {
  if base.device == nil {
    return
  }
  sprite_pass_destroy(&passes.sprites, base)
  sdl.ReleaseGPUTexture(base.device, passes.picture)
  passes^ = {}
}

passes_draw :: proc(
  passes: ^Passes,
  base: ^renderer.Renderer,
  target: ^renderer.Target,
  picture: ^shared.Picture,
) -> bool {
  resize_picture(passes, base, picture.layout.pixels) or_return
  sprite_pass_draw(
    &passes.sprites,
    base,
    target.commands,
    passes.picture,
    picture,
    load_op = .CLEAR,
  ) or_return
  fit := shared.fit_whole_steps(passes.picture_size, target.size)
  renderer.target_show(
    target,
    passes.picture,
    rectangle(fit.source, fit.source_size),
    rectangle(fit.output, fit.output_size),
    picture.background,
  )
  return true
}

@(private = "file")
rectangle :: proc(position, size: [2]int) -> sdl.Rect {
  return {i32(position.x), i32(position.y), i32(size.x), i32(size.y)}
}

@(private = "file")
resize_picture :: proc(passes: ^Passes, base: ^renderer.Renderer, size: [2]int) -> bool {
  if passes.picture_size == size {
    return true
  }
  created := renderer.texture_create(base, size, {.SAMPLER, .COLOR_TARGET}) or_return
  sdl.ReleaseGPUTexture(base.device, passes.picture)
  passes.picture = created
  passes.picture_size = size
  return true
}

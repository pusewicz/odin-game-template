package passes

import "core:slice"
import sdl "vendor:sdl3"

import "../shared"
import "engine:renderer"

@(private = "file")
SHADERS :: "../../build/shaders/"
@(private = "file")
VERTEX_SHADER :: #load(SHADERS + "sprite.vert" + renderer.SHADER_EXTENSION)
@(private = "file")
FRAGMENT_SHADER :: #load(SHADERS + "sprite.frag" + renderer.SHADER_EXTENSION)
@(private = "file")
VERTICES_PER_SPRITE :: 6

@(private = "file", rodata)
CORNERS := [VERTICES_PER_SPRITE][2]f32{{0, 0}, {1, 0}, {1, 1}, {0, 0}, {1, 1}, {0, 1}}

Sprite_Pass :: struct {
  pipeline: ^sdl.GPUGraphicsPipeline,
  sampler:  ^sdl.GPUSampler,
  atlas:    ^sdl.GPUTexture,
  vertices: renderer.Stream,
}

@(private = "file")
Vertex :: struct {
  position: [2]f32,
  texel:    [2]f32,
  color:    [4]f32,
}

sprite_pass_init :: proc(pass: ^Sprite_Pass, base: ^renderer.Renderer) -> bool {
  size := shared.MAX_SPRITES * VERTICES_PER_SPRITE * size_of(Vertex)
  pass.vertices = renderer.stream_create(base, {.VERTEX}, size) or_return
  pass.sampler = sdl.CreateGPUSampler(
    base.device,
    {
      min_filter = .NEAREST,
      mag_filter = .NEAREST,
      mipmap_mode = .NEAREST,
      address_mode_u = .CLAMP_TO_EDGE,
      address_mode_v = .CLAMP_TO_EDGE,
      address_mode_w = .CLAMP_TO_EDGE,
    },
  )
  if pass.sampler == nil {
    return renderer.report("Cannot create the sampler")
  }
  buffer := sdl.GPUVertexBufferDescription {
    pitch      = size_of(Vertex),
    input_rate = .VERTEX,
  }
  attributes := [?]sdl.GPUVertexAttribute {
    {location = 0, format = .FLOAT2, offset = u32(offset_of(Vertex, position))},
    {location = 1, format = .FLOAT2, offset = u32(offset_of(Vertex, texel))},
    {location = 2, format = .FLOAT4, offset = u32(offset_of(Vertex, color))},
  }
  target := sdl.GPUColorTargetDescription {
    format = renderer.PICTURE_FORMAT,
    blend_state = {
      enable_blend = true,
      src_color_blendfactor = .SRC_ALPHA,
      dst_color_blendfactor = .ONE_MINUS_SRC_ALPHA,
      color_blend_op = .ADD,
      src_alpha_blendfactor = .ONE,
      dst_alpha_blendfactor = .ONE_MINUS_SRC_ALPHA,
      alpha_blend_op = .ADD,
    },
  }
  pass.pipeline = renderer.pipeline_create(
    base,
    {code = VERTEX_SHADER, uniform_buffers = 1},
    {code = FRAGMENT_SHADER, samplers = 1},
    {
      vertex_input_state = {
        vertex_buffer_descriptions = &buffer,
        num_vertex_buffers = 1,
        vertex_attributes = raw_data(attributes[:]),
        num_vertex_attributes = len(attributes),
      },
      primitive_type = .TRIANGLELIST,
      target_info = {color_target_descriptions = &target, num_color_targets = 1},
    },
  ) or_return
  return true
}

sprite_pass_load :: proc(pass: ^Sprite_Pass, base: ^renderer.Renderer, atlas: []u8) -> bool {
  loaded := renderer.texture_load(base, atlas) or_return
  sdl.ReleaseGPUTexture(base.device, pass.atlas)
  pass.atlas = loaded
  return true
}

sprite_pass_destroy :: proc(pass: ^Sprite_Pass, base: ^renderer.Renderer) {
  sdl.ReleaseGPUGraphicsPipeline(base.device, pass.pipeline)
  sdl.ReleaseGPUSampler(base.device, pass.sampler)
  sdl.ReleaseGPUTexture(base.device, pass.atlas)
  renderer.stream_destroy(base, &pass.vertices)
}

sprite_pass_draw :: proc(
  pass: ^Sprite_Pass,
  base: ^renderer.Renderer,
  commands: ^sdl.GPUCommandBuffer,
  output: ^sdl.GPUTexture,
  picture: ^shared.Picture,
  load_op: sdl.GPULoadOp,
) -> bool {
  upload_sprites(pass, base, commands, picture.sprites[:]) or_return
  target := sdl.GPUColorTargetInfo {
    texture     = output,
    clear_color = sdl.FColor(picture.background),
    load_op     = load_op,
    store_op    = .STORE,
    cycle       = load_op == .CLEAR,
  }
  pixels := picture.layout.pixels
  view_size := [2]f32{f32(pixels.x), f32(pixels.y)} / f32(picture.layout.scale)
  sdl.PushGPUVertexUniformData(commands, 0, &view_size, size_of(view_size))
  render := sdl.BeginGPURenderPass(commands, &target, 1, nil)
  if len(picture.sprites) > 0 {
    vertices := sdl.GPUBufferBinding {
      buffer = pass.vertices.buffer,
    }
    atlas := sdl.GPUTextureSamplerBinding {
      texture = pass.atlas,
      sampler = pass.sampler,
    }
    sdl.BindGPUGraphicsPipeline(render, pass.pipeline)
    sdl.BindGPUVertexBuffers(render, 0, &vertices, 1)
    sdl.BindGPUFragmentSamplers(render, 0, &atlas, 1)
    sdl.DrawGPUPrimitives(render, u32(len(picture.sprites) * VERTICES_PER_SPRITE), 1, 0, 0)
  }
  sdl.EndGPURenderPass(render)
  return true
}

@(private = "file")
upload_sprites :: proc(
  pass: ^Sprite_Pass,
  base: ^renderer.Renderer,
  commands: ^sdl.GPUCommandBuffer,
  sprites: []shared.Sprite,
) -> bool {
  if len(sprites) == 0 {
    return true
  }
  bytes := renderer.stream_map(base, &pass.vertices) or_return
  vertices := slice.reinterpret([]Vertex, bytes)
  for sprite, index in sprites {
    for corner, vertex in CORNERS {
      vertices[index * VERTICES_PER_SPRITE + vertex] = {
        position = sprite.position + sprite.size * corner,
        texel    = sprite.source + sprite.extent * corner,
        color    = sprite.color,
      }
    }
  }
  size := len(sprites) * VERTICES_PER_SPRITE * size_of(Vertex)
  renderer.stream_upload(base, commands, &pass.vertices, size)
  return true
}

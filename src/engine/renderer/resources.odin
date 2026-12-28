package renderer

import "core:slice"
import sdl "vendor:sdl3"

PICTURE_FORMAT :: sdl.GPUTextureFormat.R8G8B8A8_UNORM

when ODIN_OS == .Darwin {
  SHADER_EXTENSION :: ".msl"
  @(private = "file")
  SHADER_FORMATS :: sdl.GPUShaderFormat{.MSL}
  @(private)
  SHADER_PROPERTY :: sdl.PROP_GPU_DEVICE_CREATE_SHADERS_MSL_BOOLEAN
} else {
  SHADER_EXTENSION :: ".spv"
  @(private = "file")
  SHADER_FORMATS :: sdl.GPUShaderFormat{.SPIRV}
  @(private)
  SHADER_PROPERTY :: sdl.PROP_GPU_DEVICE_CREATE_SHADERS_SPIRV_BOOLEAN
}

Shader :: struct {
  code:            []u8,
  samplers:        u32,
  storage_buffers: u32,
  uniform_buffers: u32,
}

Stream :: struct {
  buffer:   ^sdl.GPUBuffer,
  transfer: ^sdl.GPUTransferBuffer,
  size:     int,
}

texture_create :: proc(
  renderer: ^Renderer,
  size: [2]int,
  usage: sdl.GPUTextureUsageFlags,
  format := PICTURE_FORMAT,
) -> (
  texture: ^sdl.GPUTexture,
  ok: bool,
) {
  texture = sdl.CreateGPUTexture(
    renderer.device,
    {
      type = .D2,
      format = format,
      usage = usage,
      width = u32(size.x),
      height = u32(size.y),
      layer_count_or_depth = 1,
      num_levels = 1,
    },
  )
  if texture == nil {
    return nil, report("Cannot create a texture")
  }
  return texture, true
}

texture_load :: proc(renderer: ^Renderer, png: []u8) -> (texture: ^sdl.GPUTexture, ok: bool) {
  image := image_decode(png, context.temp_allocator) or_return
  texture = texture_create(renderer, image.size, {.SAMPLER}) or_return
  if !upload_texture(renderer, texture, image.size, slice.to_bytes(image.pixels)) {
    sdl.ReleaseGPUTexture(renderer.device, texture)
    return nil, false
  }
  return texture, true
}

stream_create :: proc(
  renderer: ^Renderer,
  usage: sdl.GPUBufferUsageFlags,
  size: int,
) -> (
  stream: Stream,
  ok: bool,
) {
  stream.size = size
  stream.transfer = transfer_create(renderer, .UPLOAD, size) or_return
  stream.buffer = sdl.CreateGPUBuffer(renderer.device, {usage = usage, size = u32(size)})
  if stream.buffer == nil {
    stream_destroy(renderer, &stream)
    return {}, report("Cannot create a buffer")
  }
  return stream, true
}

stream_destroy :: proc(renderer: ^Renderer, stream: ^Stream) {
  sdl.ReleaseGPUBuffer(renderer.device, stream.buffer)
  sdl.ReleaseGPUTransferBuffer(renderer.device, stream.transfer)
  stream^ = {}
}

stream_map :: proc(renderer: ^Renderer, stream: ^Stream) -> (bytes: []u8, ok: bool) {
  mapped := ([^]u8)(sdl.MapGPUTransferBuffer(renderer.device, stream.transfer, true))
  if mapped == nil {
    return nil, report("Cannot map a buffer")
  }
  return mapped[:stream.size], true
}

stream_upload :: proc(
  renderer: ^Renderer,
  commands: ^sdl.GPUCommandBuffer,
  stream: ^Stream,
  size: int,
) {
  sdl.UnmapGPUTransferBuffer(renderer.device, stream.transfer)
  pass := sdl.BeginGPUCopyPass(commands)
  sdl.UploadToGPUBuffer(
    pass,
    {transfer_buffer = stream.transfer},
    {buffer = stream.buffer, size = u32(size)},
    true,
  )
  sdl.EndGPUCopyPass(pass)
}

pipeline_create :: proc(
  renderer: ^Renderer,
  vertex, fragment: Shader,
  info: sdl.GPUGraphicsPipelineCreateInfo,
) -> (
  pipeline: ^sdl.GPUGraphicsPipeline,
  ok: bool,
) {
  info := info
  info.vertex_shader = create_shader(renderer, vertex, "vertex_main", .VERTEX) or_return
  defer sdl.ReleaseGPUShader(renderer.device, info.vertex_shader)
  info.fragment_shader = create_shader(renderer, fragment, "fragment_main", .FRAGMENT) or_return
  defer sdl.ReleaseGPUShader(renderer.device, info.fragment_shader)
  pipeline = sdl.CreateGPUGraphicsPipeline(renderer.device, info)
  if pipeline == nil {
    return nil, report("Cannot create a pipeline")
  }
  return pipeline, true
}

@(private)
transfer_create :: proc(
  renderer: ^Renderer,
  usage: sdl.GPUTransferBufferUsage,
  size: int,
) -> (
  buffer: ^sdl.GPUTransferBuffer,
  ok: bool,
) {
  buffer = sdl.CreateGPUTransferBuffer(renderer.device, {usage = usage, size = u32(size)})
  if buffer == nil {
    return nil, report("Cannot create a transfer buffer")
  }
  return buffer, true
}

@(private = "file")
upload_texture :: proc(
  renderer: ^Renderer,
  texture: ^sdl.GPUTexture,
  size: [2]int,
  bytes: []u8,
) -> bool {
  buffer := transfer_create(renderer, .UPLOAD, len(bytes)) or_return
  defer sdl.ReleaseGPUTransferBuffer(renderer.device, buffer)
  mapped := ([^]u8)(sdl.MapGPUTransferBuffer(renderer.device, buffer, false))
  if mapped == nil {
    return report("Cannot map the texture")
  }
  copy(mapped[:len(bytes)], bytes)
  sdl.UnmapGPUTransferBuffer(renderer.device, buffer)
  commands := sdl.AcquireGPUCommandBuffer(renderer.device)
  if commands == nil {
    return report("Cannot create a command buffer")
  }
  pass := sdl.BeginGPUCopyPass(commands)
  sdl.UploadToGPUTexture(
    pass,
    {transfer_buffer = buffer},
    {texture = texture, w = u32(size.x), h = u32(size.y), d = 1},
    false,
  )
  sdl.EndGPUCopyPass(pass)
  return submit(commands)
}

@(private = "file")
create_shader :: proc(
  renderer: ^Renderer,
  desc: Shader,
  entry: cstring,
  stage: sdl.GPUShaderStage,
) -> (
  shader: ^sdl.GPUShader,
  ok: bool,
) {
  shader = sdl.CreateGPUShader(
    renderer.device,
    {
      code = raw_data(desc.code),
      code_size = len(desc.code),
      entrypoint = entry,
      format = SHADER_FORMATS,
      stage = stage,
      num_samplers = desc.samplers,
      num_storage_buffers = desc.storage_buffers,
      num_uniform_buffers = desc.uniform_buffers,
    },
  )
  if shader == nil {
    return nil, report("Cannot create a shader")
  }
  return shader, true
}

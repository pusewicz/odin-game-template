package renderer

import "core:fmt"
import "core:log"
import "core:slice"
import "core:strings"
import sdl "vendor:sdl3"
import vk "vendor:vulkan"

Result :: enum {
  Ready,
  Skipped,
  Failed,
}

Renderer :: struct {
  device: ^sdl.GPUDevice,
  window: ^sdl.Window,
}

Target :: struct {
  commands: ^sdl.GPUCommandBuffer,
  output:   ^sdl.GPUTexture,
  size:     [2]int,
}

renderer_init :: proc(renderer: ^Renderer, window: ^sdl.Window) -> bool {
  if window == nil {
    sdl.SetHint(sdl.HINT_MAC_BACKGROUND_APP, "1")
    when ODIN_OS == .Linux {
      sdl.SetHint(sdl.HINT_VIDEO_DRIVER, "offscreen")
    }
  }
  if !sdl.InitSubSystem({.VIDEO}) {
    return report("Cannot start the SDL video system")
  }
  renderer.device = create_device()
  if renderer.device == nil {
    return report("Cannot create the GPU device")
  }
  if window != nil {
    if !sdl.ClaimWindowForGPUDevice(renderer.device, window) {
      return report("Cannot connect the GPU and the window")
    }
    renderer.window = window
  }
  return true
}

renderer_wait :: proc(renderer: ^Renderer) {
  if renderer.device != nil && !sdl.WaitForGPUIdle(renderer.device) {
    report("Cannot wait for the GPU")
  }
}

renderer_destroy :: proc(renderer: ^Renderer) {
  if renderer.device != nil {
    renderer_wait(renderer)
    if renderer.window != nil {
      sdl.ReleaseWindowFromGPUDevice(renderer.device, renderer.window)
    }
    sdl.DestroyGPUDevice(renderer.device)
  }
  sdl.QuitSubSystem({.VIDEO})
  renderer^ = {}
}

renderer_describe :: proc(renderer: ^Renderer) -> (gpu, driver: string) {
  properties := sdl.GetGPUDeviceProperties(renderer.device)
  name :: proc(properties: sdl.PropertiesID, property, missing: cstring) -> string {
    return string(sdl.GetStringProperty(properties, property, missing))
  }
  gpu = name(properties, sdl.PROP_GPU_DEVICE_NAME_STRING, "unknown")
  driver = fmt.tprintf(
    "%s %s %s",
    sdl.GetGPUDeviceDriver(renderer.device),
    name(properties, sdl.PROP_GPU_DEVICE_DRIVER_NAME_STRING, ""),
    name(properties, sdl.PROP_GPU_DEVICE_DRIVER_VERSION_STRING, ""),
  )
  return gpu, strings.trim_space(driver)
}

window_begin :: proc(renderer: ^Renderer) -> (target: Target, result: Result) {
  assert(renderer.window != nil, "Use capture_begin without a window")
  target.commands = sdl.AcquireGPUCommandBuffer(renderer.device)
  if target.commands == nil {
    report("Cannot create a command buffer")
    return {}, .Failed
  }
  size: [2]u32
  if !sdl.WaitAndAcquireGPUSwapchainTexture(
    target.commands,
    renderer.window,
    &target.output,
    &size.x,
    &size.y,
  ) {
    report("Cannot get a window picture")
    submit(target.commands)
    return {}, .Failed
  }
  if target.output == nil {
    return {}, .Skipped if submit(target.commands) else .Failed
  }
  target.size = {int(size.x), int(size.y)}
  return target, .Ready
}

window_end :: proc(target: ^Target) -> bool {
  return submit(target.commands)
}

target_show :: proc(
  target: ^Target,
  picture: ^sdl.GPUTexture,
  source, output: sdl.Rect,
  background: [4]f32,
) {
  sdl.BlitGPUTexture(
    target.commands,
    {
      source = {
        texture = picture,
        x = u32(source.x),
        y = u32(source.y),
        w = u32(source.w),
        h = u32(source.h),
      },
      destination = {
        texture = target.output,
        x = u32(output.x),
        y = u32(output.y),
        w = u32(output.w),
        h = u32(output.h),
      },
      load_op = .CLEAR,
      clear_color = sdl.FColor(background),
      filter = .NEAREST,
    },
  )
}

capture_begin :: proc(renderer: ^Renderer, size: [2]int) -> (target: Target, ok: bool) {
  target.size = size
  target.output = texture_create(renderer, size, {.COLOR_TARGET}) or_return
  target.commands = sdl.AcquireGPUCommandBuffer(renderer.device)
  if target.commands == nil {
    sdl.ReleaseGPUTexture(renderer.device, target.output)
    return {}, report("Cannot create a command buffer")
  }
  return target, true
}

capture_end :: proc(
  renderer: ^Renderer,
  target: ^Target,
  allocator := context.allocator,
) -> (
  image: Image,
  ok: bool,
) {
  defer sdl.ReleaseGPUTexture(renderer.device, target.output)
  size := target.size
  download, created := transfer_create(renderer, .DOWNLOAD, size.x * size.y * size_of([4]u8))
  defer sdl.ReleaseGPUTransferBuffer(renderer.device, download)
  if created {
    pass := sdl.BeginGPUCopyPass(target.commands)
    sdl.DownloadFromGPUTexture(
      pass,
      {texture = target.output, w = u32(size.x), h = u32(size.y), d = 1},
      {transfer_buffer = download},
    )
    sdl.EndGPUCopyPass(pass)
  }
  if !submit_and_wait(renderer, target.commands) || !created {
    return {}, false
  }

  mapped := sdl.MapGPUTransferBuffer(renderer.device, download, false)
  if mapped == nil {
    return {}, report("Cannot read the picture")
  }
  defer sdl.UnmapGPUTransferBuffer(renderer.device, download)
  pixels := slice.from_ptr((^[4]u8)(mapped), size.x * size.y)
  return {size = size, pixels = slice.clone(pixels, allocator)}, true
}

@(private)
submit :: proc(commands: ^sdl.GPUCommandBuffer) -> bool {
  if !sdl.SubmitGPUCommandBuffer(commands) {
    return report("Cannot submit the frame")
  }
  return true
}

@(private = "file")
submit_and_wait :: proc(renderer: ^Renderer, commands: ^sdl.GPUCommandBuffer) -> bool {
  fence := sdl.SubmitGPUCommandBufferAndAcquireFence(commands)
  if fence == nil {
    return report("Cannot submit the frame")
  }
  defer sdl.ReleaseGPUFence(renderer.device, fence)
  if !sdl.WaitForGPUFences(renderer.device, true, &fence, 1) {
    return report("The GPU did not complete the frame")
  }
  return true
}

@(private = "file")
create_device :: proc() -> ^sdl.GPUDevice {
  properties := sdl.CreateProperties()
  defer sdl.DestroyProperties(properties)
  sdl.SetBooleanProperty(properties, sdl.PROP_GPU_DEVICE_CREATE_DEBUGMODE_BOOLEAN, ODIN_DEBUG)
  sdl.SetBooleanProperty(properties, SHADER_PROPERTY, true)
  vulkan := sdl.GPUVulkanOptions {
    vulkan_api_version = vk.API_VERSION_1_1,
  }
  sdl.SetPointerProperty(properties, sdl.PROP_GPU_DEVICE_CREATE_VULKAN_OPTIONS_POINTER, &vulkan)
  return sdl.CreateGPUDeviceWithProperties(properties)
}

report :: proc(message: string, location := #caller_location) -> bool {
  log.errorf("%s: %s", message, sdl.GetError(), location = location)
  return false
}

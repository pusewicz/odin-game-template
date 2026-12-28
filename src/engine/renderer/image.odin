package renderer

import "core:strings"
import sdl "vendor:sdl3"

Image :: struct {
  size:   [2]int,
  pixels: [][4]u8,
}

image_decode :: proc(png: []u8, allocator := context.allocator) -> (image: Image, ok: bool) {
  decoded := sdl.LoadPNG_IO(sdl.IOFromConstMem(raw_data(png), len(png)), true)
  if decoded == nil {
    return {}, report("Cannot read a PNG picture")
  }
  defer sdl.DestroySurface(decoded)
  surface := sdl.ConvertSurface(decoded, .RGBA32)
  if surface == nil {
    return {}, report("Cannot convert a PNG picture")
  }
  defer sdl.DestroySurface(surface)

  image.size = {int(surface.w), int(surface.h)}
  image.pixels = make([][4]u8, image.size.x * image.size.y, allocator)
  for row in 0 ..< image.size.y {
    source := ([^][4]u8)(uintptr(surface.pixels) + uintptr(row * int(surface.pitch)))
    copy(image.pixels[row * image.size.x:][:image.size.x], source[:image.size.x])
  }
  return image, true
}

image_save :: proc(image: Image, path: string) -> bool {
  width := i32(image.size.x)
  surface := sdl.CreateSurfaceFrom(
    width,
    i32(image.size.y),
    .RGBA32,
    raw_data(image.pixels),
    width * size_of([4]u8),
  )
  defer sdl.DestroySurface(surface)
  if !sdl.SavePNG(surface, strings.clone_to_cstring(path, context.temp_allocator)) {
    return report("Cannot save the picture")
  }
  return true
}

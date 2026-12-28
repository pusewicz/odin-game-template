package reference

import "core:fmt"
import "core:os"

import "engine:renderer"

TOLERANCE :: 2

main :: proc() {
  expected := load(os.args[1])
  actual := load(os.args[2])
  if expected.size != actual.size {
    fmt.printfln("The size is %v, not %v", actual.size, expected.size)
    os.exit(1)
  }
  different := 0
  for &pixel, index in actual.pixels {
    if near(pixel, expected.pixels[index]) {
      pixel = {pixel.r / 4, pixel.g / 4, pixel.b / 4, 255}
    } else {
      pixel = {255, 0, 255, 255}
      different += 1
    }
  }
  if different > 0 {
    fmt.printfln("%d of %d pixels are different", different, len(actual.pixels))
    renderer.image_save(actual, os.args[3])
    os.exit(1)
  }
}

@(private = "file")
load :: proc(path: string) -> renderer.Image {
  bytes, error := os.read_entire_file(path, context.allocator)
  if error != nil {
    fmt.printfln("Cannot read %s: %v", path, error)
    os.exit(1)
  }
  image, ok := renderer.image_decode(bytes)
  if !ok {
    os.exit(1)
  }
  return image
}

@(private = "file")
near :: proc(a, b: [4]u8) -> bool {
  for channel in 0 ..< 4 {
    if abs(int(a[channel]) - int(b[channel])) > TOLERANCE {
      return false
    }
  }
  return true
}

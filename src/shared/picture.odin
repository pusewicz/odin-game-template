package shared

// GAME: choose the size of the picture. Fixed is pixel art of this size, Window is the size of the window.
CANVAS_SMALLEST :: [2]int{320, 180}
PICTURE_KIND :: Picture_Kind.Fixed
MAX_SPRITES :: 2048

Picture_Kind :: enum {
  Fixed,
  Window,
}

Picture_Layout :: struct {
  pixels: [2]int,
  canvas: [2]int,
  scale:  int,
}

Color :: [4]f32

WHITE :: Color{1, 1, 1, 1}

Sprite :: struct {
  position: [2]f32,
  size:     [2]f32,
  source:   [2]f32,
  extent:   [2]f32,
  color:    Color,
}

// GAME: add the data that your passes need, for example a camera and models.
Picture :: struct {
  layout:     Picture_Layout,
  background: Color,
  sprites:    [dynamic; MAX_SPRITES]Sprite,
}

Picture_Assets :: struct {
  atlas: []u8,
}

picture_layout :: proc(output: [2]int, kind := PICTURE_KIND) -> Picture_Layout {
  if kind == .Fixed {
    return {pixels = CANVAS_SMALLEST, canvas = CANVAS_SMALLEST, scale = 1}
  }
  pixels := [2]int{max(output.x, CANVAS_SMALLEST.x), max(output.y, CANVAS_SMALLEST.y)}
  scale := min(pixels.x / CANVAS_SMALLEST.x, pixels.y / CANVAS_SMALLEST.y)
  return {pixels = pixels, canvas = pixels / scale, scale = scale}
}

picture_clear :: proc(picture: ^Picture, layout: Picture_Layout) {
  picture.layout = layout
  picture.background = {0, 0, 0, 1}
  clear(&picture.sprites)
}

picture_canvas :: proc(picture: ^Picture) -> [2]f32 {
  return {f32(picture.layout.canvas.x), f32(picture.layout.canvas.y)}
}

frame_sprite :: proc(frame: ^Frame, sprite: Sprite) {
  assert(append(&frame.sprites, sprite) == 1, "MAX_SPRITES is too small")
}

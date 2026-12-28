package shared

Fit :: struct {
  source:      [2]int,
  source_size: [2]int,
  output:      [2]int,
  output_size: [2]int,
}

fit_steps :: proc(picture, output: [2]int) -> int {
  return max(min(output.x / picture.x, output.y / picture.y), 1)
}

fit_whole_steps :: proc(picture, output: [2]int) -> (fit: Fit) {
  fit.source_size = picture
  fit.output_size = picture * fit_steps(picture, output)
  fit.output = (output - fit.output_size) / 2
  for axis in 0 ..< 2 {
    if fit.output[axis] < 0 {
      fit.source[axis] = -fit.output[axis]
      fit.source_size[axis] = output[axis]
      fit.output[axis] = 0
      fit.output_size[axis] = output[axis]
    }
  }
  return fit
}

canvas_scale :: proc(layout: Picture_Layout, output: [2]int) -> int {
  return layout.scale * fit_steps(layout.pixels, output)
}

// GAME: if your game has a mouse, give the position of each SDL mouse event to this procedure.
window_to_canvas :: proc(
  point: [2]f32,
  density: f32,
  output: [2]int,
  layout: Picture_Layout,
) -> (
  canvas: [2]f32,
  inside: bool,
) {
  fit := fit_whole_steps(layout.pixels, output)
  steps := f32(fit_steps(layout.pixels, output))
  for axis in 0 ..< 2 {
    picture := (point[axis] * density - f32(fit.output[axis])) / steps + f32(fit.source[axis])
    canvas[axis] = picture / f32(layout.scale)
  }
  size := [2]f32{f32(layout.canvas.x), f32(layout.canvas.y)}
  inside = min(canvas.x, canvas.y) >= 0 && canvas.x < size.x && canvas.y < size.y
  return canvas, inside
}

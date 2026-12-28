package view

import "../shared"

ATLAS :: #load("../../assets/atlas.png")

TILE_EXTENT :: [2]f32{16, 16}
SOLID_SOURCE :: [2]f32{100, 20}
LIGHT :: shared.Color{0.92, 0.94, 0.96, 1}
ACCENT :: shared.Color{1.00, 0.80, 0.30, 1}
DARK :: shared.Color{0.09, 0.11, 0.19, 1}

// GAME: replace the square with the pictures of your atlas, and choose the colors above.
Picture :: enum {
  Square,
}

draw_picture :: proc(
  frame: ^shared.Frame,
  picture: Picture,
  position: [2]f32,
  color := shared.WHITE,
  mirrored := false,
) {
  source := [2]f32{f32(picture) * TILE_EXTENT.x, 0}
  extent := TILE_EXTENT
  if mirrored {
    source.x += extent.x
    extent.x = -extent.x
  }
  shared.frame_sprite(frame, {position, TILE_EXTENT, source, extent, color})
}

draw_box :: proc(frame: ^shared.Frame, position, size: [2]f32, color: shared.Color) {
  shared.frame_sprite(frame, {position, size, SOLID_SOURCE, {1, 1}, color})
}

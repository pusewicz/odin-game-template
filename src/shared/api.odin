package shared

TICKS_PER_SECOND :: 60
TICK_SECONDS :: 1.0 / TICKS_PER_SECOND

Assets :: struct {
  picture: Picture_Assets,
  sounds:  [][]u8,
}

Memory_Block :: struct {
  size:   int,
  align:  int,
  layout: u64,
}

Status :: struct {
  seed:          u64,
  tick:          u64,
  hash:          u64,
  valid:         bool,
  bot_finished:  bool,
  save_revision: int,
}

View_Input :: struct {
  seconds:       f32,
  tick_fraction: f32,
  pressed:       Actions,
  device:        Device,
  prompts:       [Action]Prompt,
  captured:      bool,
  interrupted:   bool,
}

Save_Format :: struct {
  version: u32,
  size:    int,
  layout:  u64,
}

Api :: struct {
  assets:      Assets,
  game:        Memory_Block,
  view:        Memory_Block,
  save:        Save_Format,
  game_init:   proc(game: rawptr, seed: u64),
  game_step:   proc(game: rawptr, input: Input),
  game_bot:    proc(game: rawptr) -> Input,
  game_status: proc(game: rawptr) -> Status,
  game_save:   proc(game: rawptr, data: []u8),
  game_load:   proc(game: rawptr, version: u32, data: []u8) -> bool,
  view_init:   proc(view, game: rawptr),
  view_update: proc(view, game: rawptr, input: View_Input, settings: ^Settings, frame: ^Frame),
}

api_layout :: proc() -> u64 {
  return layout_hash(Api)
}

package module

import "core:slice"

import "../game"
import "../shared"
import "../view"

@(export)
module_layout :: proc() -> u64 {
  return shared.api_layout()
}

@(export)
module_api :: proc() -> shared.Api {
  return {
    assets = {picture = {atlas = view.ATLAS}, sounds = slice.enumerated_array(&view.SOUNDS)},
    game = {
      size = size_of(game.State),
      align = align_of(game.State),
      layout = shared.layout_hash(game.State),
    },
    view = {
      size = size_of(view.State),
      align = align_of(view.State),
      layout = shared.layout_hash(view.State),
    },
    save = {
      version = game.SAVE_VERSION,
      size = size_of(game.Save),
      layout = shared.layout_hash(game.Save),
    },
    game_init = proc(rules: rawptr, seed: u64) {
      game.state_init((^game.State)(rules), seed)
    },
    game_step = proc(rules: rawptr, input: shared.Input) {
      game.state_step((^game.State)(rules), input)
    },
    game_bot = proc(rules: rawptr) -> shared.Input {
      return game.bot_input((^game.State)(rules))
    },
    game_status = proc(rules: rawptr) -> shared.Status {
      state := (^game.State)(rules)
      return {
        seed = state.seed,
        tick = state.tick,
        hash = game.state_hash(state),
        valid = game.state_is_valid(state),
        bot_finished = game.bot_finished(state),
        save_revision = state.save_revision,
      }
    },
    game_save = proc(rules: rawptr, data: []u8) {
      game.save_write((^game.State)(rules), data)
    },
    game_load = proc(rules: rawptr, version: u32, data: []u8) -> bool {
      return game.save_read((^game.State)(rules), version, data)
    },
    view_init = proc(state, rules: rawptr) {
      view.state_init((^view.State)(state), (^game.State)(rules))
    },
    view_update = proc(
      state, rules: rawptr,
      input: shared.View_Input,
      settings: ^shared.Settings,
      frame: ^shared.Frame,
    ) {
      view.state_update((^view.State)(state), (^game.State)(rules), input, settings, frame)
    },
  }
}

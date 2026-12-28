package main

import "core:dynlib"
import "core:log"
import "core:mem"

import "../module"
import "../shared"
import "engine:hot_reload"

HOT_RELOAD :: #config(HOT_RELOAD, false)
MODULE_LIBRARY_NAME :: "module"

Module :: struct {
  api:    shared.Api,
  game:   rawptr,
  view:   rawptr,
  seed:   u64,
  loader: hot_reload.Loader,
}

module_init :: proc(m: ^Module, seed: u64) -> bool {
  when HOT_RELOAD {
    hot_reload.loader_init(&m.loader, MODULE_LIBRARY_NAME) or_return
    library, loaded := hot_reload.loader_poll(&m.loader)
    if !loaded {
      log.errorf("Cannot load %s", m.loader.source_path)
      return false
    }
    api := library_api(library) or_return
  } else {
    api := module.module_api()
  }
  module_start(m, api, seed)
  return true
}

module_start :: proc(m: ^Module, api: shared.Api, seed: u64) {
  m.api = api
  m.seed = seed
  m.game = block_allocate(api.game)
  m.view = block_allocate(api.view)
  api.game_init(m.game, seed)
  api.view_init(m.view, m.game)
}

module_destroy :: proc(m: ^Module) {
  block_free(m.game, m.api.game)
  block_free(m.view, m.api.view)
  hot_reload.loader_destroy(&m.loader)
  m^ = {}
}

module_poll :: proc(m: ^Module) -> (reloaded, game_reset: bool) {
  when HOT_RELOAD {
    library, changed := hot_reload.loader_poll(&m.loader)
    if !changed {
      return false, false
    }
    api, compatible := library_api(library)
    if !compatible {
      return false, false
    }
    return true, module_replace(m, api)
  } else {
    return false, false
  }
}

module_replace :: proc(m: ^Module, api: shared.Api) -> (game_reset: bool) {
  previous := m.api
  tick := previous.game_status(m.game).tick
  m.api = api
  keep_game := api.game.layout == previous.game.layout
  if !keep_game {
    block_free(m.game, previous.game)
    m.game = block_allocate(api.game)
    api.game_init(m.game, m.seed)
  }
  keep_view := api.view.layout == previous.view.layout
  if !keep_view {
    block_free(m.view, previous.view)
    m.view = block_allocate(api.view)
    api.view_init(m.view, m.game)
  }
  log.infof(
    "Reloaded the library: game state %s (tick %d -> %d), view state %s",
    "kept" if keep_game else "reset",
    tick,
    api.game_status(m.game).tick,
    "kept" if keep_view else "reset",
  )
  return !keep_game
}

@(private = "file")
block_allocate :: proc(block: shared.Memory_Block) -> rawptr {
  memory, error := mem.alloc(block.size, block.align)
  assert(error == nil, "There is no memory for the state")
  return memory
}

@(private = "file")
block_free :: proc(memory: rawptr, block: shared.Memory_Block) {
  if memory != nil {
    mem.free_with_size(memory, block.size)
  }
}

@(private = "file")
library_api :: proc(library: dynlib.Library) -> (api: shared.Api, ok: bool) {
  layout := cast(type_of(module.module_layout))dynlib.symbol_address(library, "module_layout")
  create := cast(type_of(module.module_api))dynlib.symbol_address(library, "module_api")
  if layout == nil || create == nil {
    log.error("The library does not export the module API")
    return {}, false
  }
  if layout() != shared.api_layout() {
    log.error("The types in src/shared changed. Build and start the game again")
    return {}, false
  }
  return create(), true
}

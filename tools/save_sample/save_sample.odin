package save_sample

import "core:flags"
import "core:fmt"
import "core:mem"
import "core:os"

import "../../src/module"
import "../../src/shared"
import "engine:storage"

TICK_LIMIT :: 300 * shared.TICKS_PER_SECOND

Options :: struct {
  directory: string `args:"pos=0,required" usage:"The folder of the samples."`,
  check:     bool `usage:"Only fail if the newest save version has no sample."`,
}

main :: proc() {
  options: Options
  flags.parse_or_exit(&options, os.args)
  api := module.module_api()
  path := fmt.tprintf("%s/%d-%016x.save", options.directory, api.save.version, api.save.layout)
  if options.check {
    if !os.exists(path) {
      fmt.printfln("Save version %d has no sample. Run `rake save:sample`", api.save.version)
      os.exit(1)
    }
    return
  }
  if os.exists(path) {
    fmt.printfln("%s exists already. A released sample must not change", path)
    return
  }
  if !sample_store(api, options.directory, path) {
    os.exit(1)
  }
  fmt.println(path)
}

@(private = "file")
sample_store :: proc(api: shared.Api, directory, path: string) -> bool {
  game, error := mem.alloc(api.game.size, api.game.align)
  assert(error == nil)
  api.game_init(game, 7)
  for _ in 0 ..< TICK_LIMIT {
    if api.game_status(game).save_revision > 0 {
      break
    }
    api.game_step(game, api.game_bot(game))
  }
  data := make([]u8, api.save.size)
  api.game_save(game, data)
  if !os.is_directory(directory) {
    if directory_error := os.make_directory_all(directory); directory_error != nil {
      fmt.printfln("Cannot create %s: %v", directory, directory_error)
      return false
    }
  }
  return storage.save_store(path, api.save.version, data)
}

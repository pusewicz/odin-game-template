package playtest

import "core:flags"
import "core:fmt"
import "core:mem"
import "core:os"

import "../../src/module"
import "../../src/shared"

@(private = "file")
HASH_PRIME :: 0x100000001b3

Options :: struct {
  seeds:   int `usage:"Play this number of seeds. The default is 100."`,
  seconds: int `usage:"Stop a game after this time. The default is 300."`,
}

main :: proc() {
  options := Options {
    seeds   = 100,
    seconds = 300,
  }
  flags.parse_or_exit(&options, os.args)
  api := module.module_api()
  game, error := mem.alloc(api.game.size, api.game.align)
  assert(error == nil)
  context.allocator = mem.panic_allocator()
  finished := 0
  hash: u64
  slowest: u64
  for seed in u64(1) ..= u64(options.seeds) {
    status := play(api, game, seed, u64(options.seconds) * shared.TICKS_PER_SECOND)
    hash = (hash ~ status.hash) * HASH_PRIME
    if !status.valid {
      fmt.printfln("Seed %d has a wrong state at tick %d", seed, status.tick)
    } else if !status.bot_finished {
      fmt.printfln("Seed %d: the bot did not finish", seed)
    } else {
      finished += 1
      slowest = max(slowest, status.tick)
    }
  }
  fmt.printfln(
    "The bot finished %d of %d games. The longest game took %.1f s. State hash %x",
    finished,
    options.seeds,
    f64(slowest) * shared.TICK_SECONDS,
    hash,
  )
  if finished < options.seeds {
    os.exit(1)
  }
}

@(private = "file")
play :: proc(api: shared.Api, game: rawptr, seed, limit: u64) -> shared.Status {
  api.game_init(game, seed)
  for {
    status := api.game_status(game)
    if !status.valid || status.bot_finished || status.tick >= limit {
      return status
    }
    api.game_step(game, api.game_bot(game))
  }
}

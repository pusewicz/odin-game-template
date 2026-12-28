package speed

import "core:fmt"
import "core:mem"
import "core:slice"
import "core:time"

import "../../src/module"
import "../../src/shared"

SAMPLES :: 5000
TICKS_PER_SAMPLE :: 10

main :: proc() {
  api := module.module_api()
  game, game_error := mem.alloc(api.game.size, api.game.align)
  view, view_error := mem.alloc(api.view.size, api.view.align)
  assert(game_error == nil && view_error == nil)
  frame := new(shared.Frame)
  settings := shared.settings_default()
  rules_times := make([]time.Duration, SAMPLES)
  frame_times := make([]time.Duration, SAMPLES)
  seed := u64(1)
  api.game_init(game, seed)
  api.view_init(view, game)
  for sample in 0 ..< SAMPLES {
    if api.game_status(game).bot_finished {
      seed += 1
      api.game_init(game, seed)
    }
    start := time.tick_now()
    for _ in 0 ..< TICKS_PER_SAMPLE {
      api.game_step(game, api.game_bot(game))
    }
    middle := time.tick_now()
    shared.frame_clear(frame, shared.picture_layout(shared.CANVAS_SMALLEST))
    api.view_update(view, game, {seconds = shared.TICK_SECONDS}, &settings, frame)
    rules_times[sample] = time.tick_diff(start, middle) / TICKS_PER_SAMPLE
    frame_times[sample] = time.tick_since(middle)
  }
  report("rules", rules_times)
  report("frame", frame_times)
}

@(private = "file")
report :: proc(name: string, times: []time.Duration) {
  slice.sort(times)
  middle := time.duration_microseconds(times[len(times) / 2])
  slow := time.duration_microseconds(times[len(times) * 99 / 100])
  fmt.printfln("%s %.3f %.3f", name, middle, slow)
}

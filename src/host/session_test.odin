package main

import "core:log"
import "core:os"
import "core:testing"

import "../shared"
import "engine:audio"
import "engine:platform"

@(private = "file")
STEPS :: 900
@(private = "file")
LAYOUT :: shared.Picture_Layout{shared.CANVAS_SMALLEST, shared.CANVAS_SMALLEST, 1}

@(private = "file")
app_create :: proc(t: ^testing.T, seed: u64) -> ^App {
  app := new(App)
  app.settings = shared.settings_default()
  testing.expect(t, module_init(&app.module, seed))
  testing.expect(t, audio.audio_init(&app.audio))
  testing.expect(t, audio.audio_set_sounds(&app.audio, app.module.api.assets.sounds))
  return app
}

@(private = "file")
app_destroy :: proc(app: ^App) {
  session_close(&app.session)
  replay_destroy(&app.replay)
  audio.audio_destroy(&app.audio)
  module_destroy(&app.module)
  free(app)
}

@(private = "file")
old_save :: proc(t: ^testing.T, app: ^App) -> Loaded_Save {
  m := &app.module
  before := m.api.game_status(m.game).hash
  for _ in 0 ..< 3 {
    m.api.game_step(m.game, {pressed = {.Primary}})
  }
  bytes := make([]u8, m.api.save.size, context.temp_allocator)
  m.api.game_save(m.game, bytes)
  m.api.game_init(m.game, m.seed)
  testing.expect(t, m.api.game_load(m.game, m.api.save.version, bytes))
  testing.expect(t, m.api.game_status(m.game).hash != before)
  return {m.api.save.version, bytes}
}

@(private = "file")
app_input :: proc(step: int) -> (input: platform.Window_Input) {
  directions := [?][2]f32{{1, 0}, {0.3, -0.7}, {}, {-1, 0}, {0, 1}}
  input.move = directions[step / 40 % len(directions)]
  if step % 45 == 0 {
    input.held = {.Primary}
    input.pressed = {.Primary}
  }
  input.interrupted = step % 300 == 150
  if step % 300 == 170 {
    input.pressed += {.Menu}
  }
  return input
}

@(private = "file")
play_step :: proc(app: ^App, step: int) {
  app.options.bot = step % 200 < 100
  app_update(app, app_input(step), {}, shared.TICK_SECONDS * f64(1 + step % 3) / 2, LAYOUT)
}

@(private = "file")
record_session :: proc(
  t: ^testing.T,
  directory: string,
  steps := STEPS,
) -> (
  path: string,
  tick, hash: u64,
) {
  app := app_create(t, 7)
  defer app_destroy(app)
  name, ok := session_open(&app.session, directory, &app.module, old_save(t, app))
  testing.expect(t, ok)
  for step in 0 ..< steps {
    play_step(app, step)
  }
  status := app.module.api.game_status(app.module.game)
  return join(directory, name), status.tick, status.hash
}

@(private = "file")
play_again :: proc(
  t: ^testing.T,
  path: string,
) -> (
  end: Replay_End,
  tick, hash: u64,
  checks: int,
) {
  replay: Replay
  if !testing.expect(t, replay_load(&replay, path)) {
    return
  }
  app := app_create(t, u64(replay.header.seed))
  defer app_destroy(app)
  app.replay = replay
  testing.expect(t, replay_begin(&app.replay, &app.module))
  for step in 0 ..< 4 * STEPS {
    input := app_input(step / 7)
    app_update(app, input, {}, shared.TICK_SECONDS * f64(1 + step % 4), LAYOUT)
    if app.replay.end != .None {
      break
    }
  }
  status := app.module.api.game_status(app.module.game)
  return app.replay.end, status.tick, status.hash, app.replay.checks
}

@(private = "file")
join :: proc(directory, name: string) -> string {
  path, error := os.join_path({directory, name}, context.temp_allocator)
  assert(error == nil)
  return path
}

@(private = "file")
fixture_directory :: proc(t: ^testing.T) -> string {
  directory, error := os.make_directory_temp("", "session", context.temp_allocator)
  testing.expect(t, error == nil)
  return directory
}

@(private = "file")
file_bytes :: proc(t: ^testing.T, path: string) -> []u8 {
  bytes, error := os.read_entire_file(path, context.temp_allocator)
  testing.expect(t, error == nil)
  return bytes
}

@(test)
a_session_with_bot_input_and_menu_plays_again :: proc(t: ^testing.T) {
  directory := fixture_directory(t)
  defer os.remove_all(directory)
  path, tick, hash := record_session(t, directory)
  testing.expect(t, tick > STEPS / 2)
  end, replay_tick, replay_hash, checks := play_again(t, path)
  testing.expect_value(t, end, Replay_End.Complete)
  testing.expect_value(t, replay_tick, tick)
  testing.expect_value(t, replay_hash, hash)
  testing.expect_value(t, checks, int(tick / SESSION_HASH_TICKS))
}

@(test)
a_session_that_is_cut_off_plays_up_to_the_cut :: proc(t: ^testing.T) {
  directory := fixture_directory(t)
  defer os.remove_all(directory)
  path, tick, _ := record_session(t, directory)
  bytes := file_bytes(t, path)
  cut := join(directory, "cut.dat")
  testing.expect(t, os.write_entire_file(cut, bytes[:len(bytes) * 2 / 3 + 5]) == nil)
  end, cut_tick, _, checks := play_again(t, cut)
  testing.expect_value(t, end, Replay_End.Cut)
  testing.expectf(t, cut_tick > 0 && cut_tick < tick, "%d of %d", cut_tick, tick)
  testing.expectf(t, checks > 0, "%d checks", checks)
}

@(test)
a_replay_reports_the_first_different_hash :: proc(t: ^testing.T) {
  directory := fixture_directory(t)
  defer os.remove_all(directory)
  path, _, _ := record_session(t, directory)
  replay: Replay
  testing.expect(t, replay_load(&replay, path))
  defer replay_destroy(&replay)
  changed: u64
  for &entry in replay.entries {
    if Session_Entry_Kind(entry.kind) == .Input && u32(entry.tick) > 200 {
      entry.move.x += 0.01
      changed = u64(entry.tick)
      break
    }
  }
  testing.expect(t, changed > 200)
  testing.expect(t, os.write_entire_file(path, replay.bytes) == nil)
  end, tick, _, checks := play_again(t, path)
  testing.expect_value(t, end, Replay_End.Different)
  testing.expect_value(t, tick, (changed / SESSION_HASH_TICKS + 1) * SESSION_HASH_TICKS)
  testing.expect_value(t, checks, int(changed / SESSION_HASH_TICKS))
}

@(test)
a_reload_ends_the_replay_at_its_tick :: proc(t: ^testing.T) {
  directory := fixture_directory(t)
  defer os.remove_all(directory)
  app := app_create(t, 7)
  defer app_destroy(app)
  name, ok := session_open(&app.session, directory, &app.module, {})
  testing.expect(t, ok)
  app.options.bot = true
  for _ in 0 ..< 100 {
    app_update(app, {}, {}, shared.TICK_SECONDS, LAYOUT)
  }
  session_close(&app.session, .Reload)
  app_update(app, {}, {}, shared.TICK_SECONDS, LAYOUT)
  end, tick, _, _ := play_again(t, join(directory, name))
  testing.expect_value(t, end, Replay_End.Reloaded)
  testing.expect_value(t, tick, 100)
}

@(test)
another_version_commit_or_layout_gives_a_warning :: proc(t: ^testing.T) {
  directory := fixture_directory(t)
  defer os.remove_all(directory)
  path, _, _ := record_session(t, directory, steps = 10)
  m: Module
  testing.expect(t, module_init(&m, 1))
  defer module_destroy(&m)
  replay: Replay
  testing.expect(t, replay_load(&replay, path))
  defer replay_destroy(&replay)
  good := replay.header
  testing.expect(t, replay_fits(&replay, &m))
  replay.header.version[0] += 1
  testing.expect(t, !replay_fits(&replay, &m))
  replay.header = good
  replay.header.commit[0] += 1
  testing.expect(t, !replay_fits(&replay, &m))
  replay.header = good
  replay.header.layout += 1
  testing.expect(t, !replay_fits(&replay, &m))
}

@(test)
a_damaged_start_is_refused :: proc(t: ^testing.T) {
  directory := fixture_directory(t)
  defer os.remove_all(directory)
  path, _, _ := record_session(t, directory, steps = 10)
  bytes := file_bytes(t, path)
  context.logger = log.nil_logger()
  replay: Replay
  for size in ([?]int{0, 10, size_of(Session_Header), size_of(Session_Header) + 5}) {
    testing.expect(t, os.write_entire_file(path, bytes[:size]) == nil)
    testing.expect(t, !replay_load(&replay, path))
  }
  bytes[offset_of(Session_Header, seed)] ~= 1
  testing.expect(t, os.write_entire_file(path, bytes) == nil)
  testing.expect(t, !replay_load(&replay, path))
}

@(test)
the_replay_files_have_a_limit_in_size_and_number :: proc(t: ^testing.T) {
  directory := fixture_directory(t)
  defer os.remove_all(directory)
  app := app_create(t, 7)
  defer app_destroy(app)
  last: string
  for _ in 0 ..< SESSIONS_KEPT + 3 {
    name, ok := session_open(&app.session, directory, &app.module, {})
    testing.expect(t, ok)
    session_close(&app.session)
    last = join(directory, name)
  }
  files, error := os.read_all_directory_by_path(directory, context.temp_allocator)
  testing.expect(t, error == nil)
  testing.expect_value(t, len(files), SESSIONS_KEPT)
  testing.expect(t, os.exists(last))

  name, ok := session_open(&app.session, directory, &app.module, {})
  testing.expect(t, ok)
  app.session.size = SESSION_SIZE_LIMIT - 5 * size_of(Session_Entry)
  for step in 0 ..< 10 {
    session_input(&app.session, {move = {f32(step), 0}})
  }
  testing.expect(t, app.session.file == nil)
  replay: Replay
  testing.expect(t, replay_load(&replay, join(directory, name)))
  defer replay_destroy(&replay)
  testing.expect_value(t, len(replay.entries), 5)
  testing.expect_value(t, Session_Entry_Kind(replay.entries[4].kind), Session_Entry_Kind.End)
}

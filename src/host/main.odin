package main

import "core:flags"
import "core:log"
import "core:math/rand"
import "core:os"
import "core:time"

import "../../build/game_info"
import "../passes"
import "../shared"
import "engine:audio"
import "engine:diagnostics"
import "engine:platform"
import "engine:renderer"

HIDDEN_WAIT :: 10 * time.Millisecond
FRAME_LIMIT_TIMEOUT :: 30 * time.Second
START_FAILURE :: "The game cannot start. Install the newest system and graphics updates, and try again."

Options :: struct {
  seed:    u64 `usage:"Start with this seed. 0 selects a random one."`,
  bot:     bool `usage:"Let the bot play."`,
  mute:    bool `usage:"Start without sound."`,
  frames:  int `usage:"Exit after this number of presented frames. 0 runs until quit."`,
  record:  string `usage:"Play without a window and write a picture or a video to this folder."`,
  from:    f64 `usage:"Start -record at this second of the game."`,
  seconds: f64 `usage:"The length of the video. 0 saves one picture."`,
  width:   int `usage:"The width of the picture. The default is 1280."`,
  height:  int `usage:"The height of the picture. The default is 720."`,
  paused:  bool `usage:"Start with the open menu."`,
  replay:  string `usage:"Play this replay file. It replaces -seed, -bot and the save."`,
  display: bool `usage:"Write the sizes and scales of the window and the displays to the log, and exit."`,
  data:    string `usage:"Keep settings, save and logs in this folder."`,
  crash:   diagnostics.Test_Crash `usage:"Crash after the start, write the report and exit with code 86."`,
  system:  bool `args:"name=crash-to-system" usage:"Let -crash go on to the system after the report, as a real crash does."`,
}

App :: struct {
  options:          Options,
  window:           platform.Window,
  renderer:         renderer.Renderer,
  passes:           passes.Passes,
  audio:            audio.Audio,
  module:           Module,
  clock:            Clock,
  display:          Display_Log,
  frame:            shared.Frame,
  settings:         shared.Settings,
  user_data:        User_Data,
  session:          Session,
  replay:           Replay,
  save_revision:    int,
  menu_opened:      bool,
  started:          time.Tick,
  last_frame:       time.Tick,
  presented_frames: int,
}

main :: proc() {
  context.logger = log.create_console_logger()
  defer log.destroy_console_logger(context.logger)
  app := new(App)
  defer free(app)
  flags.parse_or_exit(&app.options, os.args)
  if app.options.seed == 0 {
    app.options.seed = 1 + rand.uint64() % 99_999
  }

  if app.options.replay != "" {
    if !replay_load(&app.replay, app.options.replay) {
      os.exit(1)
    }
    app.options.seed = u64(app.replay.header.seed)
  }
  defer replay_destroy(&app.replay)

  if app.options.record != "" {
    if !record(app) {
      os.exit(1)
    }
    return
  }
  if !user_data_open(&app.user_data, app.options.data) {
    log.warn("The game does not keep settings, saves and logs")
  }
  defer user_data_close(&app.user_data)
  console := context.logger
  context.logger = start_log(app, console)
  defer stop_log(context.logger, console)
  context.assertion_failure_proc = diagnostics.crash_assertion
  user_data_describe_program()
  platform.log_dpi_awareness()

  desc := platform.Window_Desc {
    title   = game_info.WINDOW_TITLE,
    id      = game_info.BUNDLE_ID,
    version = game_info.VERSION,
    size    = shared.CANVAS_SMALLEST * 4,
    minimum = shared.CANVAS_SMALLEST,
  }
  callbacks := platform.Callbacks {
    user_data = app,
    start     = app_start,
    frame     = app_frame,
    stop      = app_stop,
  }
  if !platform.window_run(&app.window, desc, callbacks) {
    if app.options.frames == 0 {
      platform.show_failure(game_info.NAME, START_FAILURE)
    }
    os.exit(1)
  }
}

@(private = "file")
start_log :: proc(app: ^App, console: log.Logger) -> log.Logger {
  data := &app.user_data
  if data.directory == "" || !diagnostics.log_open(&data.log_file, data.directory) {
    return console
  }
  logger := log.create_multi_logger(console, diagnostics.log_logger(&data.log_file))
  context.logger = logger
  diagnostics.crash_rotate(data.directory)
  diagnostics.crash_install(data.directory)
  return logger
}

@(private = "file")
stop_log :: proc(logger, console: log.Logger) {
  if logger.data != console.data {
    log.destroy_multi_logger(logger)
  }
}

app_start :: proc(user_data: rawptr, window: ^platform.Window) -> bool {
  app := (^App)(user_data)
  app.started = time.tick_now()
  app.last_frame = app.started
  module_init(&app.module, app.options.seed) or_return
  renderer.renderer_init(&app.renderer, window.handle) or_return
  passes.passes_init(&app.passes, &app.renderer) or_return
  gpu, driver := renderer.renderer_describe(&app.renderer)
  add_fact("GPU", gpu)
  add_fact("Driver", driver)
  audio.audio_init(&app.audio) or_return
  if !audio.audio_open_output(&app.audio) {
    log.warn("The game runs without sound")
  }
  load_assets(app) or_return
  app.settings = user_data_load_settings(&app.user_data)
  start_game(app) or_return
  app_apply_settings(app, window)
  if app.settings.full_screen {
    platform.window_set_full_screen(window, true)
  }
  display_update(app, window)
  diagnostics.crash_test(app.options.crash, to_system = app.options.system)
  return true
}

start_game :: proc(app: ^App) -> bool {
  if replay_is_loaded(&app.replay) {
    app.user_data.save_locked = true
    return replay_begin(&app.replay, &app.module)
  }
  save := user_data_load_game(&app.user_data, &app.module)
  if app.user_data.directory != "" {
    if name, ok := session_open(&app.session, app.user_data.directory, &app.module, save); ok {
      add_fact("Replay", name)
    }
  }
  return true
}

app_stop :: proc(user_data: rawptr) {
  app := (^App)(user_data)
  session_close(&app.session)
  audio.audio_destroy(&app.audio)
  destroy_renderer(app)
  module_destroy(&app.module)
}

destroy_renderer :: proc(app: ^App) {
  renderer.renderer_wait(&app.renderer)
  passes.passes_destroy(&app.passes, &app.renderer)
  renderer.renderer_destroy(&app.renderer)
}

app_frame :: proc(user_data: rawptr, window: ^platform.Window) {
  app := (^App)(user_data)
  defer free_all(context.temp_allocator)
  reloaded, game_reset := module_poll(&app.module)
  if reloaded && !load_assets(app) {
    platform.window_quit(window, failed = true)
    return
  }
  if reloaded {
    session_close(&app.session, .Reload)
  }
  if game_reset {
    app.save_revision = 0
    user_data_load_game(&app.user_data, &app.module)
  }
  now := time.tick_now()
  seconds := time.duration_seconds(time.tick_diff(app.last_frame, now))
  app.last_frame = now

  input := platform.window_take_input(window)
  if clock_slept(&app.clock, time.now()) || options_open_menu(app) {
    input.interrupted = true
  }
  take_window_changes(app, window, &input)
  previous := app.settings
  layout := shared.picture_layout(platform.window_size(window))
  app_update(app, input, platform.window_prompts(window), seconds, layout)
  if app.settings != previous {
    app_apply_settings(app, window)
    if app.settings.full_screen != previous.full_screen {
      platform.window_set_full_screen(window, app.settings.full_screen)
    }
    user_data_store_settings(&app.user_data, &app.settings)
  }
  window.capture = app.frame.capture
  if app.frame.quit {
    platform.window_quit(window)
  }
  audio.audio_set_output_active(&app.audio, window.away == {})
  store_game(app)
  app_present(app, window)
  display_update(app, window)
  check_frame_limit(app, window)
  if app.replay.end != .None {
    platform.window_quit(window, failed = !replay_report(&app.replay))
  }
}

app_update :: proc(
  app: ^App,
  input: platform.Window_Input,
  prompts: [shared.Action]shared.Prompt,
  seconds: f64,
  layout: shared.Picture_Layout,
) {
  m := &app.module
  if !app.frame.paused && !input.interrupted {
    ticks := clock_advance(&app.clock, seconds, input.pressed)
    for _ in 0 ..< ticks {
      step_game(app, input.input) or_break
    }
  }
  view_input := shared.View_Input {
    seconds       = f32(min(seconds, MAX_FRAME_SECONDS)),
    tick_fraction = clock_tick_fraction(&app.clock),
    pressed       = input.pressed,
    device        = input.device,
    prompts       = prompts,
    captured      = input.captured != nil,
    interrupted   = input.interrupted,
  }
  shared.frame_clear(&app.frame, layout)
  m.api.view_update(m.view, m.game, view_input, &app.settings, &app.frame)
  audio.audio_set_paused(&app.audio, {.Effects, .Music} if app.frame.paused else {})
  audio.audio_update(&app.audio, app.frame.sounds[:], app.frame.loops[:])
}

@(private = "file")
step_game :: proc(app: ^App, input: shared.Input) -> bool {
  m := &app.module
  tick_input := input
  tick_input.pressed = clock_take_pressed(&app.clock)
  if replay_is_loaded(&app.replay) {
    tick_input = replay_input(&app.replay) or_return
  } else if app.options.bot {
    tick_input = m.api.game_bot(m.game)
  }
  session_input(&app.session, tick_input)
  m.api.game_step(m.game, tick_input)
  session_hash(&app.session, m)
  replay_hash(&app.replay, m)
  return true
}

app_apply_settings :: proc(app: ^App, window: ^platform.Window) {
  volumes: [shared.Volume]f32
  for steps, volume in app.settings.volumes {
    level := f32(steps) / shared.VOLUME_STEPS
    volumes[volume] = level * level
  }
  audio.audio_set_volume(
    &app.audio,
    0 if app.options.mute else volumes[.Master],
    {.Effects = volumes[.Effects], .Music = volumes[.Music], .Interface = volumes[.Interface]},
  )
  platform.window_set_bindings(window, &app.settings)
}

options_open_menu :: proc(app: ^App) -> bool {
  open := app.options.paused && !app.menu_opened
  app.menu_opened |= open
  return open
}

@(private = "file")
take_window_changes :: proc(app: ^App, window: ^platform.Window, input: ^platform.Window_Input) {
  before := app.settings
  if captured, ok := input.captured.?; ok {
    platform.bindings_assign(&app.settings, captured)
    platform.window_set_bindings(window, &app.settings)
  }
  if full_screen, ok := input.full_screen.?; ok {
    app.settings.full_screen = full_screen
  }
  if app.settings != before {
    user_data_store_settings(&app.user_data, &app.settings)
  }
}

@(private = "file")
store_game :: proc(app: ^App) {
  revision := app.module.api.game_status(app.module.game).save_revision
  if revision != app.save_revision {
    app.save_revision = revision
    user_data_store_game(&app.user_data, &app.module)
  }
}

load_assets :: proc(app: ^App) -> bool {
  assets := app.module.api.assets
  passes.passes_load(&app.passes, &app.renderer, assets.picture) or_return
  return audio.audio_set_sounds(&app.audio, assets.sounds)
}

@(private = "file")
app_present :: proc(app: ^App, window: ^platform.Window) {
  if !platform.window_is_visible(window) {
    time.sleep(HIDDEN_WAIT)
    return
  }
  target, result := renderer.window_begin(&app.renderer)
  switch result {
  case .Ready:
    drawn := passes.passes_draw(&app.passes, &app.renderer, &target, &app.frame.picture)
    if renderer.window_end(&target) && drawn {
      app.presented_frames += 1
    } else {
      platform.window_quit(window, failed = true)
    }
  case .Skipped:
    time.sleep(HIDDEN_WAIT)
  case .Failed:
    platform.window_quit(window, failed = true)
  }
}

@(private = "file")
check_frame_limit :: proc(app: ^App, window: ^platform.Window) {
  if app.options.frames <= 0 || window.quit_requested {
    return
  }
  if app.presented_frames >= app.options.frames {
    log.infof("Presented %d frames", app.presented_frames)
    platform.window_quit(window)
  } else if time.tick_since(app.started) > FRAME_LIMIT_TIMEOUT {
    log.errorf(
      "Presented only %d of %d frames. A locked or sleeping display presents none",
      app.presented_frames,
      app.options.frames,
    )
    platform.window_quit(window, failed = true)
  }
}

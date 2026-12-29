package main

import "core:fmt"
import "core:os"
import "core:reflect"
import "core:strings"
import "core:testing"
import "core:time"

import "../shared"
import "engine:storage"

@(test)
the_clock_makes_whole_ticks_and_keeps_the_rest :: proc(t: ^testing.T) {
  clock: Clock
  testing.expect_value(t, clock_advance(&clock, 0.5 / 60, {}), 0)
  testing.expect(t, abs(clock_tick_fraction(&clock) - 0.5) < 0.001)
  testing.expect_value(t, clock_advance(&clock, 1.5 / 60, {}), 2)
  testing.expect_value(t, clock_advance(&clock, 10, {}), 6)
}

@(test)
a_press_waits_for_the_next_tick :: proc(t: ^testing.T) {
  clock: Clock
  testing.expect_value(t, clock_advance(&clock, 0.1 / 60, {.Primary}), 0)
  testing.expect_value(t, clock_advance(&clock, 1.0 / 60, {}), 1)
  testing.expect_value(t, clock_take_pressed(&clock), shared.Actions{.Primary})
  testing.expect_value(t, clock_take_pressed(&clock), shared.Actions{})
}

@(private = "file")
fake_api :: proc(game_layout, view_layout: u64) -> shared.Api {
  return {
    game = {size_of(u64), align_of(u64), game_layout},
    view = {size_of(u64), align_of(u64), view_layout},
    game_init = proc(game: rawptr, seed: u64) {
      (^u64)(game)^ = seed
    },
    game_status = proc(game: rawptr) -> shared.Status {
      return {tick = (^u64)(game)^}
    },
    view_init = proc(view, game: rawptr) {
      (^u64)(view)^ = 100
    },
  }
}

@(private = "file")
expect_after_replace :: proc(t: ^testing.T, api: shared.Api, game, view: u64) {
  m: Module
  module_start(&m, fake_api(1, 1), 5)
  defer module_destroy(&m)
  (^u64)(m.game)^ = 77
  (^u64)(m.view)^ = 88
  module_replace(&m, api)
  testing.expect_value(t, (^u64)(m.game)^, game)
  testing.expect_value(t, (^u64)(m.view)^, view)
}

@(test)
a_reload_resets_only_the_state_with_a_new_layout :: proc(t: ^testing.T) {
  expect_after_replace(t, fake_api(1, 1), 77, 88)
  expect_after_replace(t, fake_api(1, 2), 77, 100)
  expect_after_replace(t, fake_api(2, 1), 5, 88)
}

@(test)
a_long_gap_of_the_wall_clock_is_a_sleep :: proc(t: ^testing.T) {
  clock: Clock
  start := time.unix(1_000_000, 0)
  testing.expect(t, !clock_slept(&clock, start))
  testing.expect(t, !clock_slept(&clock, time.time_add(start, time.Second)))
  testing.expect(t, clock_slept(&clock, time.time_add(start, time.Hour)))
  testing.expect(t, !clock_slept(&clock, time.time_add(start, time.Hour + time.Second)))
}

@(test)
settings_come_back_from_their_text :: proc(t: ^testing.T) {
  settings := shared.settings_default()
  settings.volumes[.Music] = 3
  settings.full_screen = true
  settings.language = .German
  settings.keys[.Primary] = 44
  settings.keys[.Left] = 10
  settings.buttons[.Menu] = 5
  testing.expect_value(t, settings_parse(settings_format(&settings)), settings)
}

@(test)
wrong_settings_get_the_default :: proc(t: ^testing.T) {
  text := `
volume.Music = 99
volume.Effects = many
language = Klingon
full_screen = true
key.Up = 100000
color = red
no value`
  settings := settings_parse(text)
  expected := shared.settings_default()
  expected.full_screen = true
  testing.expect_value(t, settings, expected)
  conflict := settings_parse("key.Up = 44\nkey.Down = 44\nvolume.Master = 1")
  testing.expect_value(t, conflict.keys, [shared.Action]int{})
  testing.expect_value(t, conflict.volumes[.Master], 1)
}

@(private = "file")
BOT_LIMIT_TICKS :: 300 * shared.TICKS_PER_SECOND

@(private = "file")
saved_bytes :: proc(m: ^Module) -> string {
  bytes := make([]u8, m.api.save.size, context.temp_allocator)
  m.api.game_save(m.game, bytes)
  return string(bytes)
}

@(test)
the_save_survives_a_restart :: proc(t: ^testing.T) {
  directory, error := os.make_directory_temp("", "host", context.temp_allocator)
  testing.expect(t, error == nil)
  defer os.remove_all(directory)
  data: User_Data
  testing.expect(t, user_data_open(&data, directory))
  defer user_data_close(&data)
  first: Module
  testing.expect(t, module_init(&first, 7))
  defer module_destroy(&first)
  for _ in 0 ..< BOT_LIMIT_TICKS {
    if first.api.game_status(first.game).bot_finished {
      break
    }
    first.api.game_step(first.game, first.api.game_bot(first.game))
  }
  user_data_store_game(&data, &first)
  second: Module
  testing.expect(t, module_init(&second, 8))
  defer module_destroy(&second)
  fresh := saved_bytes(&second)
  user_data_load_game(&data, &second)
  testing.expect_value(t, saved_bytes(&second), saved_bytes(&first))
  testing.expect(t, saved_bytes(&second) != fresh)
  testing.expect(t, strings.has_prefix(data.directory, directory))
}

@(private = "file")
SAVE_SAMPLES :: #config(SAVE_SAMPLES, #directory + "../game/saves")

@(private = "file")
save_samples_fault :: proc(m: ^Module, directory: string) -> string {
  files: []os.File_Info
  if os.exists(directory) {
    error: os.Error
    files, error = os.read_all_directory_by_path(directory, context.temp_allocator)
    if error != nil {
      return fmt.tprintf("Cannot read %s: %v", directory, error)
    }
  }
  format := m.api.save
  for version in 1 ..= format.version {
    prefix := fmt.tprintf("%d-", version)
    newest := version == format.version
    found := 0
    for file in files {
      if !strings.has_prefix(file.name, prefix) {
        continue
      }
      found += 1
      if newest && file.name != save_sample_name(format) {
        return fmt.tprintf(
          "The type Save changed after its sample %s. Increase SAVE_VERSION and add an upgrade step",
          file.name,
        )
      }
      data, sample_version, status := storage.save_load(
        file.fullpath,
        format.version,
        context.temp_allocator,
      )
      if status != .Loaded ||
         sample_version != version ||
         !m.api.game_load(m.game, version, data) {
        return fmt.tprintf("The sample %s does not load", file.name)
      }
    }
    if found > 1 || (found == 0 && !newest) {
      return fmt.tprintf(
        "Save version %d has %d samples, not 1. Make it with `rake save:sample` in a commit that has this version",
        version,
        found,
      )
    }
  }
  return ""
}

@(private = "file")
save_sample_name :: proc(format: shared.Save_Format) -> string {
  return fmt.tprintf("%d-%016x.save", format.version, format.layout)
}

@(test)
each_released_save_still_loads :: proc(t: ^testing.T) {
  m: Module
  testing.expect(t, module_init(&m, 1))
  defer module_destroy(&m)
  testing.expect_value(t, save_samples_fault(&m, SAVE_SAMPLES), "")
}

@(test)
the_check_of_the_save_samples_finds_each_fault :: proc(t: ^testing.T) {
  directory, error := os.make_directory_temp("", "saves", context.temp_allocator)
  testing.expect(t, error == nil)
  defer os.remove_all(directory)
  m: Module
  m.api.save = {
    version = 2,
    size    = 2,
    layout  = 0xab,
  }
  m.api.game_load = proc(game: rawptr, version: u32, data: []u8) -> bool {
    return len(data) == int(version)
  }
  store :: proc(directory, name: string, version: u32, data: []u8) -> string {
    path := fmt.tprintf("%s/%s", directory, name)
    storage.save_store(path, version, data)
    return path
  }
  expect_fault :: proc(t: ^testing.T, m: ^Module, directory, part: string) {
    fault := save_samples_fault(m, directory)
    testing.expectf(t, strings.contains(fault, part), "%q does not contain %q", fault, part)
  }
  expect_fault(t, &m, directory, "Save version 1 has 0 samples")
  first := store(directory, "1-01.save", 1, {1})
  testing.expect_value(t, save_samples_fault(&m, directory), "")
  newest := store(directory, "2-00000000000000ab.save", 2, {1, 2})
  testing.expect_value(t, save_samples_fault(&m, directory), "")
  m.api.save.layout = 0xcd
  expect_fault(t, &m, directory, "The type Save changed after its sample")
  m.api.save.layout = 0xab
  second := store(directory, "1-02.save", 1, {1})
  expect_fault(t, &m, directory, "Save version 1 has 2 samples")
  testing.expect(t, os.remove(second) == nil && os.remove(newest) == nil)
  testing.expect(t, os.remove(first) == nil)
  store(directory, "1-01.save", 1, {1, 2, 3})
  expect_fault(t, &m, directory, "does not load")
}

@(test)
each_setting_is_in_the_file :: proc(t: ^testing.T) {
  settings := shared.settings_default()
  text := strings.concatenate({"\n", settings_format(&settings)}, context.temp_allocator)
  for name in reflect.struct_field_names(shared.Settings) {
    line := fmt.tprintf("\n%s", strings.trim_suffix(name, "s"))
    testing.expectf(t, strings.contains(text, line), "Add %s in src/host/settings.odin", name)
  }
}

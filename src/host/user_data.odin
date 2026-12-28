package main

import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:sys/info"

import "../../build/game_info"
import "../shared"
import "engine:diagnostics"
import "engine:platform"
import "engine:storage"

@(private = "file")
SETTINGS_NAME :: "settings.txt"
@(private = "file")
SAVE_NAME :: "save.dat"

User_Data :: struct {
  directory:   string,
  log_file:    diagnostics.Log_File,
  save_locked: bool,
}

user_data_open :: proc(data: ^User_Data, chosen: string) -> bool {
  if chosen != "" {
    if error := os.make_directory_all(chosen); error != nil && !os.is_directory(chosen) {
      log.errorf("Cannot create the folder for user data: %v", error)
      return false
    }
    data.directory = strings.clone(strings.trim_right(chosen, "/\\"))
  } else {
    directory := platform.user_directory(game_info.ID, context.temp_allocator) or_return
    data.directory = strings.clone(strings.trim_right(directory, "/\\"))
  }
  return true
}

user_data_close :: proc(data: ^User_Data) {
  diagnostics.log_close(&data.log_file)
  delete(data.directory)
  data^ = {}
}

user_data_describe_program :: proc() {
  add_fact("Game", fmt.tprintf("%s %s", game_info.NAME, game_info.VERSION))
  add_fact("Commit", game_info.COMMIT)
  system := fmt.tprintf("%v %v", ODIN_OS, ODIN_ARCH)
  if version, ok := info.os_version(context.temp_allocator); ok {
    system = fmt.tprintf("%s, %s", system, version.full)
  }
  add_fact("System", system)
}

add_fact :: proc(name, value: string) {
  log.infof("%s: %s", name, value)
  diagnostics.crash_set_fact(name, value)
}

user_data_load_settings :: proc(data: ^User_Data) -> shared.Settings {
  path := user_path(data, SETTINGS_NAME)
  if data.directory == "" || !os.exists(path) {
    return shared.settings_default()
  }
  text, error := os.read_entire_file(path, context.temp_allocator)
  if error != nil {
    log.warnf("Cannot read the settings: %v", error)
    return shared.settings_default()
  }
  return settings_parse(string(text))
}

user_data_store_settings :: proc(data: ^User_Data, settings: ^shared.Settings) {
  if data.directory != "" {
    storage.file_replace(user_path(data, SETTINGS_NAME), transmute([]u8)settings_format(settings))
  }
}

user_data_load_game :: proc(data: ^User_Data, m: ^Module) -> (loaded: Loaded_Save) {
  if data.directory == "" {
    return {}
  }
  format := m.api.save
  bytes, version, status := storage.save_load(
    user_path(data, SAVE_NAME),
    format.version,
    context.temp_allocator,
  )
  switch status {
  case .Missing:
  case .Loaded, .Loaded_Backup:
    if m.api.game_load(m.game, version, bytes) {
      loaded = {version, bytes}
    } else {
      log.errorf("The game cannot use its save of version %d. It stays as it is", version)
      data.save_locked = true
    }
  case .Damaged:
    log.error("The save and its backup are damaged. The game starts without them")
  case .Newer:
    log.warnf("The save has the newer version %d. The game does not save", version)
    data.save_locked = true
  }
  return loaded
}

user_data_store_game :: proc(data: ^User_Data, m: ^Module) {
  if data.directory == "" || data.save_locked {
    return
  }
  format := m.api.save
  bytes := make([]u8, format.size, context.temp_allocator)
  m.api.game_save(m.game, bytes)
  storage.save_store(user_path(data, SAVE_NAME), format.version, bytes)
}

@(private = "file")
user_path :: proc(data: ^User_Data, name: string) -> string {
  return fmt.tprintf("%s/%s", data.directory, name)
}

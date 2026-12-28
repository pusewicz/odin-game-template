package main

import "core:fmt"
import "core:log"
import "core:reflect"
import "core:strconv"
import "core:strings"

import "../shared"
import "engine:platform"

@(private = "file")
Value :: union {
  ^int,
  ^bool,
  ^shared.Language,
}

@(private = "file")
Entry :: struct {
  name:  string,
  value: Value,
  limit: int,
}

settings_format :: proc(settings: ^shared.Settings) -> string {
  text := strings.builder_make(context.temp_allocator)
  for entry in settings_entries(settings) {
    fmt.sbprintf(&text, "%s = ", entry.name)
    switch value in entry.value {
    case ^int:
      fmt.sbprintln(&text, value^)
    case ^bool:
      fmt.sbprintln(&text, value^)
    case ^shared.Language:
      fmt.sbprintln(&text, value^)
    }
  }
  return strings.to_string(text)
}

settings_parse :: proc(text: string) -> shared.Settings {
  settings := shared.settings_default()
  entries := settings_entries(&settings)
  rest := text
  for line in strings.split_lines_iterator(&rest) {
    if strings.trim_space(line) == "" {
      continue
    }
    name, _, value := strings.partition(line, "=")
    if !parse_entry(entries, strings.trim_space(name), strings.trim_space(value)) {
      log.warnf("The setting is unknown or wrong, and the default is used: %q", line)
    }
  }
  if platform.bindings_have_conflict(&settings, .Keyboard) {
    log.warn("Two actions have the same key. All keys have their defaults again")
    settings.keys = {}
  }
  if platform.bindings_have_conflict(&settings, .Gamepad) {
    log.warn("Two actions have the same button. All buttons have their defaults again")
    settings.buttons = {}
  }
  return settings
}

@(private = "file")
settings_entries :: proc(settings: ^shared.Settings) -> []Entry {
  entries := make([dynamic]Entry, context.temp_allocator)
  for &value, volume in settings.volumes {
    append(&entries, Entry{fmt.tprintf("volume.%v", volume), &value, shared.VOLUME_STEPS})
  }
  append(&entries, Entry{name = "full_screen", value = &settings.full_screen})
  append(&entries, Entry{name = "language", value = &settings.language})
  for &value, action in settings.keys {
    append(&entries, Entry{fmt.tprintf("key.%v", action), &value, platform.KEY_LIMIT})
  }
  for &value, action in settings.buttons {
    append(&entries, Entry{fmt.tprintf("button.%v", action), &value, platform.BUTTON_LIMIT})
  }
  return entries[:]
}

@(private = "file")
parse_entry :: proc(entries: []Entry, name, text: string) -> bool {
  for entry in entries {
    if entry.name != name {
      continue
    }
    switch value in entry.value {
    case ^int:
      number := strconv.parse_int(text, 10) or_return
      if number < 0 || number > entry.limit {
        return false
      }
      value^ = number
    case ^bool:
      value^ = strconv.parse_bool(text) or_return
    case ^shared.Language:
      value^ = reflect.enum_from_name(shared.Language, text) or_return
    }
    return true
  }
  return false
}

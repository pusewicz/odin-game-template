package shared

VOLUME_STEPS :: 10

Volume :: enum u8 {
  Master,
  Effects,
  Music,
  Interface,
}

Language :: enum u8 {
  English,
  German,
}

Settings :: struct {
  volumes:     [Volume]int,
  full_screen: bool,
  language:    Language,
  keys:        [Action]int,
  buttons:     [Action]int,
}

settings_default :: proc() -> Settings {
  return {volumes = {.Master = 8, .Effects = 10, .Music = 8, .Interface = 8}}
}

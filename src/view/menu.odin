package view

import "core:math/linalg"

import "../shared"

@(private = "file")
ROW_HEIGHT :: 15
@(private = "file")
MENU_WIDTH :: 210

Page :: enum {
  Closed,
  Main,
  Settings,
  Controls,
}

Menu :: struct {
  page:    Page,
  item:    int,
  waiting: bool,
}

@(private = "file")
Item :: enum {
  Continue,
  Settings,
  Controls,
  Quit,
  Master,
  Effects,
  Music,
  Interface,
  Full_Screen,
  Language,
  Up,
  Down,
  Left,
  Right,
  Primary,
  Menu,
  Reset_Controls,
  Back,
}

#assert(int(Item.Full_Screen) - int(Item.Master) == len(shared.Volume))
#assert(int(Item.Reset_Controls) - int(Item.Up) == len(shared.Action))

@(private = "file", rodata)
PAGE_TITLES := [Page]Text {
  .Closed   = .Paused,
  .Main     = .Paused,
  .Settings = .Settings,
  .Controls = .Controls,
}

@(private = "file", rodata)
ITEM_TEXTS := [Item]Text {
  .Continue       = .Continue,
  .Settings       = .Settings,
  .Controls       = .Controls,
  .Quit           = .Quit,
  .Master         = .Volume_Master,
  .Effects        = .Volume_Effects,
  .Music          = .Volume_Music,
  .Interface      = .Volume_Interface,
  .Full_Screen    = .Full_Screen,
  .Language       = .Language,
  .Up             = .Action_Up,
  .Down           = .Action_Down,
  .Left           = .Action_Left,
  .Right          = .Action_Right,
  .Primary        = .Action_Primary,
  .Menu           = .Action_Menu,
  .Reset_Controls = .Reset_Controls,
  .Back           = .Back,
}

@(private = "file")
page_items :: proc(page: Page) -> (first, last: Item) {
  switch page {
  case .Closed, .Main:
    return .Continue, .Quit
  case .Settings:
    return .Master, .Language
  case .Controls:
    return .Up, .Reset_Controls
  }
  return
}

@(private = "file")
item_count :: proc(page: Page) -> int {
  first, last := page_items(page)
  count := int(last) - int(first) + 1
  return count if page == .Main else count + 1
}

@(private = "file")
item_at :: proc(page: Page, index: int) -> Item {
  first, last := page_items(page)
  item := Item(int(first) + index)
  return item if item <= last else .Back
}

menu_update :: proc(
  menu: ^Menu,
  input: shared.View_Input,
  settings: ^shared.Settings,
  frame: ^shared.Frame,
) {
  before := menu^
  previous_settings := settings^
  if menu.waiting {
    menu.waiting = !input.captured
  } else if menu.page == .Closed {
    if input.interrupted || .Menu in input.pressed {
      menu.page = .Main
      menu.item = 0
    }
  } else if .Menu in input.pressed {
    go_back(menu)
  } else {
    count := item_count(menu.page)
    if .Up in input.pressed {
      menu.item = (menu.item + count - 1) % count
    }
    if .Down in input.pressed {
      menu.item = (menu.item + 1) % count
    }
    step := int(.Right in input.pressed) - int(.Left in input.pressed)
    confirmed := .Primary in input.pressed
    if step != 0 || confirmed {
      use_item(menu, step, confirmed, settings, frame)
    }
  }
  frame.paused = menu.page != .Closed
  if menu.waiting {
    first, _ := page_items(.Controls)
    frame.capture = shared.Action(int(item_at(.Controls, menu.item)) - int(first))
  }
  if !input.interrupted && (menu^ != before || settings^ != previous_settings) {
    shared.frame_sound(frame, int(Sound.Beep), group = .Interface, gain = 0.3)
  }
}

@(private = "file")
go_back :: proc(menu: ^Menu) {
  switch menu.page {
  case .Closed, .Main:
    menu^ = {}
  case .Settings:
    menu^ = {
      page = .Main,
      item = int(Item.Settings),
    }
  case .Controls:
    menu^ = {
      page = .Main,
      item = int(Item.Controls),
    }
  }
}

@(private = "file")
use_item :: proc(
  menu: ^Menu,
  step: int,
  confirmed: bool,
  settings: ^shared.Settings,
  frame: ^shared.Frame,
) {
  item := item_at(menu.page, menu.item)
  switch item {
  case .Continue, .Back:
    if confirmed {
      go_back(menu)
    }
  case .Settings:
    if confirmed {
      menu^ = {
        page = .Settings,
      }
    }
  case .Controls:
    if confirmed {
      menu^ = {
        page = .Controls,
      }
    }
  case .Quit:
    frame.quit = confirmed
  case .Master, .Effects, .Music, .Interface:
    volume := &settings.volumes[shared.Volume(int(item) - int(Item.Master))]
    volume^ = clamp(volume^ + step, 0, shared.VOLUME_STEPS)
  case .Full_Screen:
    settings.full_screen = !settings.full_screen
  case .Language:
    count := len(shared.Language)
    next := int(settings.language) + (step if step != 0 else 1) + count
    settings.language = shared.Language(next % count)
  case .Up, .Down, .Left, .Right, .Primary, .Menu:
    menu.waiting = confirmed
  case .Reset_Controls:
    if confirmed {
      settings.keys = {}
      settings.buttons = {}
    }
  }
}

menu_draw :: proc(
  menu: ^Menu,
  input: ^shared.View_Input,
  settings: ^shared.Settings,
  frame: ^shared.Frame,
) {
  if menu.page == .Closed {
    return
  }
  canvas := shared.picture_canvas(&frame.picture)
  count := item_count(menu.page)
  size := [2]f32{MENU_WIDTH, f32(count) * ROW_HEIGHT + 22}
  corner := linalg.floor((canvas - size) / 2)
  draw_box(frame, {}, canvas, {0, 0, 0, 0.5})
  draw_box(frame, corner - 1, size + 2, ACCENT)
  draw_box(frame, corner, size, DARK)
  texts := &TEXTS[settings.language]
  draw_centered(frame, texts[PAGE_TITLES[menu.page]], corner.y + 2, ACCENT)
  for index in 0 ..< count {
    top := corner.y + 19 + f32(index) * ROW_HEIGHT
    item := item_at(menu.page, index)
    selected := index == menu.item
    if selected {
      draw_box(frame, {corner.x + 4, top - 1}, {size.x - 8, ROW_HEIGHT}, {1, 1, 1, 0.12})
    }
    color := ACCENT if selected else LIGHT
    draw_text(frame, texts[ITEM_TEXTS[item]], {corner.x + 10, top}, color)
    right := [2]f32{corner.x + size.x - 10, top}
    draw_value(item, selected && menu.waiting, right, color, input, settings, frame)
  }
}

@(private = "file")
draw_value :: proc(
  item: Item,
  waiting: bool,
  right: [2]f32,
  color: shared.Color,
  input: ^shared.View_Input,
  settings: ^shared.Settings,
  frame: ^shared.Frame,
) {
  texts := &TEXTS[settings.language]
  #partial switch item {
  case .Master, .Effects, .Music, .Interface:
    volume := settings.volumes[shared.Volume(int(item) - int(Item.Master))]
    for step in 0 ..< shared.VOLUME_STEPS {
      left := right.x - f32(shared.VOLUME_STEPS - step) * 6
      shade := color if step < volume else shared.Color{1, 1, 1, 0.2}
      draw_box(frame, {left, right.y + 3}, {4, 7}, shade)
    }
  case .Full_Screen:
    draw_right(frame, texts[.On if settings.full_screen else .Off], right, color)
  case .Language:
    draw_right(frame, texts[.Language_Name], right, color)
  case .Up, .Down, .Left, .Right, .Primary, .Menu:
    if waiting {
      draw_right(frame, texts[.Press_New], right, color)
    } else {
      prompt := &input.prompts[shared.Action(int(item) - int(Item.Up))]
      draw_prompt(frame, prompt, {right.x - prompt_width(prompt), right.y - 1})
    }
  }
}

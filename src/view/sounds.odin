package view

// GAME: replace the beep with your sounds.
Sound :: enum {
  Beep,
}

@(rodata)
SOUNDS := [Sound][]u8 {
  .Beep = #load("../../assets/sounds/beep.wav"),
}

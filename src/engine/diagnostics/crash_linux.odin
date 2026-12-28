package diagnostics

import "core:c"

foreign import system "system:c"

@(default_calling_convention = "c")
foreign system {
  @(private = "file")
  backtrace :: proc(frames: [^]uintptr, count: c.int) -> c.int ---
}

@(private)
capture_stack :: proc(frames: []uintptr, fault: rawptr) -> int {
  return int(backtrace(raw_data(frames), c.int(len(frames))))
}

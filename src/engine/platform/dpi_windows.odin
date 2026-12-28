package platform

import win32 "core:sys/windows"

@(private = "file")
Get_Context :: #type proc "system" () -> win32.DPI_AWARENESS_CONTEXT
@(private = "file")
Contexts_Equal :: #type proc "system" (a, b: win32.DPI_AWARENESS_CONTEXT) -> win32.BOOL

@(private)
dpi_awareness :: proc() -> string {
  library := win32.GetModuleHandleW(win32.L("user32.dll"))
  get := Get_Context(win32.GetProcAddress(library, "GetThreadDpiAwarenessContext"))
  equal := Contexts_Equal(win32.GetProcAddress(library, "AreDpiAwarenessContextsEqual"))
  if get == nil || equal == nil {
    return "not known, the system is too old"
  }
  current := get()
  switch {
  case bool(equal(current, win32.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)):
    return "per monitor, version 2"
  case bool(equal(current, win32.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE)):
    return "per monitor"
  case bool(equal(current, win32.DPI_AWARENESS_CONTEXT_SYSTEM_AWARE)):
    return "system"
  }
  return "none"
}

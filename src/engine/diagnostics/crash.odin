package diagnostics

import "base:runtime"
import "core:fmt"
import "core:strings"
import "core:sync"

Test_Crash :: enum {
  None,
  Assertion,
  Bounds,
  Memory,
  Stack,
}

TEST_EXIT_CODE :: 86

@(private = "file")
STACK_DEPTH :: 48
@(private = "file")
REPORT_SIZE :: 16 * 1024

@(private = "file")
MAX_FACTS :: 16

@(private = "file")
Crash_Fact :: struct {
  name:  string,
  value: [dynamic; 240]u8,
}

@(private = "file")
Crash_State :: struct {
  path:              [4096]u8,
  facts:             [dynamic; MAX_FACTS]Crash_Fact,
  buffer:            [REPORT_SIZE]u8,
  written:           bool,
  exit_after_report: bool,
}

@(private)
crash_state: Crash_State

crash_install :: proc(directory: string) {
  path := file_path(directory, CRASH_NAME)
  assert(len(path) < len(crash_state.path), "The path of the crash report is too long")
  copy(crash_state.path[:], path)
  frames: [4]uintptr
  capture_stack(frames[:], nil)
  install_handlers()
}

crash_set_fact :: proc(name, value: string) {
  fact: ^Crash_Fact
  for &candidate in crash_state.facts {
    if candidate.name == name {
      fact = &candidate
    }
  }
  if fact == nil {
    assert(append(&crash_state.facts, Crash_Fact{name = name}) == 1, "MAX_FACTS is too small")
    fact = &crash_state.facts[len(crash_state.facts) - 1]
  }
  clear(&fact.value)
  append(&fact.value, value[:min(len(value), cap(fact.value))])
}

crash_assertion :: proc(prefix, message: string, location: runtime.Source_Code_Location) -> ! {
  buffer: [1024]u8
  text := fmt.bprintf(
    buffer[:],
    "%s: %s (%s:%d)",
    prefix,
    message,
    base_name(location.file_path),
    location.line,
  )
  crash_write(text)
  runtime.default_assertion_failure_proc(prefix, message, location)
}

crash_test :: proc(kind: Test_Crash, to_system: bool) {
  crash_state.exit_after_report = kind != .None && !to_system
  values := [?]int{1, 2, 3}
  switch kind {
  case .None:
  case .Assertion:
    panic("This is a test crash")
  case .Bounds:
    index := len(values) + len(crash_state.facts)
    values[index] = 0
  case .Memory:
    (^int)(uintptr(len(crash_state.facts)))^ = 1
  case .Stack:
    use_stack(0)
  }
}

@(private = "file")
use_stack :: #force_no_inline proc(depth: int) -> int {
  memory: [4096]int
  memory[depth % len(memory)] = depth
  return use_stack(depth + 1) + memory[(depth * 7) % len(memory)]
}

@(private)
crash_write :: proc(message: string, fault: rawptr = nil) {
  if crash_state.path[0] == 0 || sync.atomic_exchange(&crash_state.written, true) {
    return
  }
  frames: [STACK_DEPTH]uintptr
  count := capture_stack(frames[:], fault)
  report := strings.builder_from_bytes(crash_state.buffer[:])
  fmt.sbprintfln(&report, "%s\n", message)
  for &fact in crash_state.facts {
    fmt.sbprintfln(&report, "%s: %s", fact.name, string(fact.value[:]))
  }
  fmt.sbprintln(&report)
  for frame, depth in frames[:count] {
    address := frame if depth == 0 else frame - 1
    module, base, procedure := address_owner(address)
    fmt.sbprintfln(&report, "%s+0x%x %s", base_name(module), address - base, procedure)
  }
  write_report(cstring(raw_data(&crash_state.path)), report.buf[:])
  if crash_state.exit_after_report {
    exit_now(TEST_EXIT_CODE)
  }
}

@(private = "file")
base_name :: proc(path: string) -> string {
  return path[strings.last_index_any(path, "/\\") + 1:]
}

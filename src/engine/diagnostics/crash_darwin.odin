package diagnostics

import "core:c"

foreign import system "system:c"

@(default_calling_convention = "c")
foreign system {
  @(private = "file")
  unw_getcontext :: proc(registers: ^Unwind_Context) -> c.int ---
  @(private = "file")
  unw_init_local :: proc(cursor: ^Unwind_Cursor, registers: ^Unwind_Context) -> c.int ---
  @(private = "file")
  unw_step :: proc(cursor: ^Unwind_Cursor) -> c.int ---
  @(private = "file")
  unw_get_reg :: proc(cursor: ^Unwind_Cursor, register: c.int, value: ^uintptr) -> c.int ---
}

@(private = "file")
INSTRUCTION_REGISTER :: -1

@(private = "file")
Registers :: struct {
  general:     [29]u64,
  frame:       u64,
  link:        u64,
  stack:       u64,
  instruction: u64,
}

@(private = "file")
Unwind_Context :: struct #align (16) {
  using registers: Registers,
  rest:            [128]u64,
}

@(private = "file")
Unwind_Cursor :: struct #align (16) {
  data: [256]u64,
}

@(private = "file")
Machine_Context :: struct {
  exception: [2]u64,
  registers: Registers,
}

@(private = "file")
User_Context :: struct {
  on_stack:     c.int,
  signal_mask:  u32,
  stack:        [3]uintptr,
  link:         rawptr,
  machine_size: c.size_t,
  machine:      ^Machine_Context,
}

#assert(ODIN_ARCH == .arm64)
#assert(offset_of(User_Context, machine) == 48)
#assert(offset_of(Machine_Context, registers) == 16)

@(private)
capture_stack :: proc(frames: []uintptr, fault: rawptr) -> (count: int) {
  registers: Unwind_Context
  cursor: Unwind_Cursor
  if fault == nil {
    unw_getcontext(&registers)
  } else {
    registers.registers = (^User_Context)(fault).machine.registers
  }
  if unw_init_local(&cursor, &registers) != 0 {
    return 0
  }
  for count < len(frames) {
    if unw_get_reg(&cursor, INSTRUCTION_REGISTER, &frames[count]) != 0 {
      break
    }
    count += 1
    if unw_step(&cursor) <= 0 {
      break
    }
  }
  return count
}

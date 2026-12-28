#+build darwin, linux
package diagnostics

import "base:runtime"
import "core:c"
import "core:c/libc"
import "core:fmt"
import "core:sys/posix"

foreign import system "system:c"

@(private = "file")
Address_Info :: struct {
  file:           cstring,
  base:           uintptr,
  symbol:         cstring,
  symbol_address: uintptr,
}

@(default_calling_convention = "c")
foreign system {
  @(private = "file")
  dladdr :: proc(address: rawptr, info: ^Address_Info) -> c.int ---
}

@(private = "file")
SIGNAL_STACK_SIZE :: 256 * 1024

@(private = "file")
signal_stack: [SIGNAL_STACK_SIZE]u8

@(private)
install_handlers :: proc() {
  stack := posix.stack_t {
    ss_sp   = &signal_stack,
    ss_size = SIGNAL_STACK_SIZE,
  }
  posix.sigaltstack(&stack, nil)
  action := posix.sigaction_t {
    sa_sigaction = handle_signal,
    sa_flags     = {.SIGINFO, .ONSTACK},
  }
  for signal in ([?]posix.Signal{.SIGSEGV, .SIGBUS, .SIGILL, .SIGFPE, .SIGABRT, .SIGTRAP}) {
    posix.sigaction(signal, &action, nil)
  }
}

@(private)
address_owner :: proc(address: uintptr) -> (module: string, base: uintptr, procedure: string) {
  info: Address_Info
  if dladdr(rawptr(address), &info) == 0 {
    return "unknown", 0, ""
  }
  return string(info.file), info.base, string(info.symbol)
}

@(private)
write_report :: proc(path: cstring, text: []u8) {
  file := posix.open(path, {.WRONLY, .CREAT, .TRUNC}, {.IRUSR, .IWUSR})
  if file < 0 {
    return
  }
  posix.write(file, raw_data(text), len(text))
  posix.close(file)
}

@(private)
exit_now :: proc(code: int) {
  libc._Exit(c.int(code))
}

@(private = "file")
handle_signal :: proc "c" (signal: posix.Signal, info: ^posix.siginfo_t, user_context: rawptr) {
  posix.signal(signal, auto_cast posix.SIG_DFL)
  context = runtime.default_context()
  buffer: [128]u8
  crash_write(
    fmt.bprintf(buffer[:], "Signal %v at address 0x%x", signal, uintptr(info.si_addr)),
    user_context,
  )
}

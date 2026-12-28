package diagnostics

import "base:runtime"
import "core:fmt"
import "core:strings"
import win32 "core:sys/windows"

foreign import kernel32 "system:Kernel32.lib"

@(default_calling_convention = "system")
foreign kernel32 {
  @(private = "file")
  SetThreadStackGuarantee :: proc(size: ^win32.ULONG) -> win32.BOOL ---
}

@(private = "file")
RESERVED_STACK_SIZE :: 128 * 1024

@(private = "file")
module_name: [1024]u8

@(private)
install_handlers :: proc() {
  size: win32.ULONG = RESERVED_STACK_SIZE
  SetThreadStackGuarantee(&size)
  win32.SetUnhandledExceptionFilter(handle_exception)
}

@(private)
capture_stack :: proc(frames: []uintptr, fault: rawptr) -> int {
  count := win32.RtlCaptureStackBackTrace(
    0,
    win32.DWORD(len(frames)),
    cast([^]rawptr)raw_data(frames),
    nil,
  )
  return int(count)
}

@(private)
address_owner :: proc(address: uintptr) -> (module: string, base: uintptr, procedure: string) {
  memory: win32.MEMORY_BASIC_INFORMATION
  if win32.VirtualQuery(rawptr(address), &memory, size_of(memory)) == 0 {
    return "unknown", 0, ""
  }
  handle := win32.HMODULE(memory.AllocationBase)
  name: [512]win32.WCHAR
  length := win32.GetModuleFileNameW(handle, raw_data(name[:]), len(name))
  text := win32.utf16_to_utf8_buf(module_name[:], name[:length])
  return text, uintptr(memory.AllocationBase), ""
}

@(private)
write_report :: proc(path: cstring, text: []u8) {
  wide: [4096]win32.WCHAR
  win32.MultiByteToWideChar(win32.CP_UTF8, 0, cast([^]u8)path, -1, raw_data(&wide), len(wide))
  file := win32.CreateFileW(
    cstring16(raw_data(&wide)),
    win32.GENERIC_WRITE,
    0,
    nil,
    win32.CREATE_ALWAYS,
    win32.FILE_ATTRIBUTE_NORMAL,
    nil,
  )
  if file == win32.INVALID_HANDLE_VALUE {
    return
  }
  written: win32.DWORD
  win32.WriteFile(file, raw_data(text), win32.DWORD(len(text)), &written, nil)
  win32.CloseHandle(file)
}

@(private)
exit_now :: proc(code: int) {
  win32.TerminateProcess(win32.GetCurrentProcess(), win32.UINT(code))
}

@(private = "file")
handle_exception :: proc "system" (exception: ^win32.EXCEPTION_POINTERS) -> win32.LONG {
  context = runtime.default_context()
  record := exception.ExceptionRecord
  buffer: [128]u8
  text := strings.builder_from_bytes(buffer[:])
  fmt.sbprintf(
    &text,
    "Exception 0x%x at address 0x%x",
    record.ExceptionCode,
    uintptr(record.ExceptionAddress),
  )
  crash_write(strings.to_string(text))
  return win32.EXCEPTION_CONTINUE_SEARCH
}

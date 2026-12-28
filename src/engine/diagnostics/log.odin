package diagnostics

import "base:runtime"
import "core:fmt"
import "core:log"
import "core:os"
import "core:time"

LOG_SIZE_LIMIT :: 1024 * 1024
KEPT_FILES :: 3
LOG_NAME :: "log"
CRASH_NAME :: "crash"

Log_File :: struct {
  file: ^os.File,
  size: int,
}

log_open :: proc(log_file: ^Log_File, directory: string) -> bool {
  rotate(directory, LOG_NAME)
  file, error := os.create(file_path(directory, LOG_NAME))
  if error != nil {
    log.warnf("Cannot create the log file: %v", error)
    return false
  }
  log_file.file = file
  return true
}

log_close :: proc(log_file: ^Log_File) {
  if log_file.file != nil {
    os.close(log_file.file)
  }
  log_file^ = {}
}

log_logger :: proc(log_file: ^Log_File) -> log.Logger {
  return {procedure = log_write, data = log_file, lowest_level = .Info}
}

crash_rotate :: proc(directory: string) {
  if os.exists(file_path(directory, CRASH_NAME)) {
    rotate(directory, CRASH_NAME)
    log.warnf("The last run crashed. The report is %s.1.txt in the folder of this log", CRASH_NAME)
  }
}

@(private)
file_path :: proc(directory, name: string, number := 0) -> string {
  if number == 0 {
    return fmt.tprintf("%s/%s.txt", directory, name)
  }
  return fmt.tprintf("%s/%s.%d.txt", directory, name, number)
}

@(private)
rotate :: proc(directory, name: string) {
  for number := KEPT_FILES - 1; number >= 0; number -= 1 {
    source := file_path(directory, name, number)
    if !os.exists(source) {
      continue
    }
    if error := os.rename(source, file_path(directory, name, number + 1)); error != nil {
      log.warnf("Cannot rename an old file: %v", error)
    }
  }
}

@(private = "file")
log_write :: proc(
  data: rawptr,
  level: runtime.Logger_Level,
  text: string,
  options: runtime.Logger_Options,
  location := #caller_location,
) {
  log_file := (^Log_File)(data)
  if log_file.size >= LOG_SIZE_LIMIT {
    return
  }
  hour, minute, second := time.clock(time.now())
  buffer: [2048]u8
  line := fmt.bprintfln(buffer[:], "%02d:%02d:%02d %v %s", hour, minute, second, level, text)
  log_file.size += len(line)
  if log_file.size >= LOG_SIZE_LIMIT {
    line = "The log is full\n"
  }
  os.write_string(log_file.file, line)
}

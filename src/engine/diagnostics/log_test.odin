package diagnostics

import "core:log"
import "core:os"
import "core:strings"
import "core:testing"

@(test)
the_log_has_a_limit_and_keeps_a_few_old_files :: proc(t: ^testing.T) {
  directory, error := os.make_directory_temp("", "log", context.temp_allocator)
  testing.expect(t, error == nil)
  defer os.remove_all(directory)
  for run in 0 ..< KEPT_FILES + 3 {
    file: Log_File
    testing.expect(t, log_open(&file, directory))
    context.logger = log_logger(&file)
    log.infof("Run %d", run)
    log_close(&file)
  }
  oldest, read_error := os.read_entire_file(
    file_path(directory, LOG_NAME, KEPT_FILES),
    context.temp_allocator,
  )
  testing.expect(t, read_error == nil)
  testing.expect(t, strings.has_suffix(string(oldest), "Run 2\n"))
  testing.expect(t, !os.exists(file_path(directory, LOG_NAME, KEPT_FILES + 1)))

  file: Log_File
  testing.expect(t, log_open(&file, directory))
  line := strings.repeat("x", 1000, context.temp_allocator)
  {
    context.logger = log_logger(&file)
    for _ in 0 ..< 2 * LOG_SIZE_LIMIT / len(line) {
      log.info(line)
    }
  }
  log_close(&file)
  full, full_error := os.read_entire_file(file_path(directory, LOG_NAME), context.temp_allocator)
  testing.expect(t, full_error == nil)
  testing.expect(t, len(full) > LOG_SIZE_LIMIT / 2 && len(full) <= LOG_SIZE_LIMIT + 100)
}

@(test)
only_a_test_crash_ends_without_the_system :: proc(t: ^testing.T) {
  crash_test(.None, to_system = false)
  testing.expect(t, !crash_state.exit_after_report)
}

@(test)
a_fact_replaces_the_one_with_the_same_name :: proc(t: ^testing.T) {
  crash_set_fact("One", "first")
  crash_set_fact("Two", "second")
  crash_set_fact("One", "third")
  testing.expect_value(t, len(crash_state.facts), 2)
  testing.expect_value(t, string(crash_state.facts[0].value[:]), "third")
}

package storage

import "core:os"
import "core:testing"

@(private = "file")
fixture_path :: proc(t: ^testing.T, name: string) -> string {
  directory, error := os.make_directory_temp("", "storage", context.temp_allocator)
  testing.expect(t, error == nil)
  path, join_error := os.join_path({directory, name}, context.temp_allocator)
  testing.expect(t, join_error == nil)
  return path
}

@(private = "file")
fixture_remove :: proc(path: string) {
  directory, _ := os.split_path(path)
  os.remove_all(directory)
}

@(private = "file")
expect_load :: proc(t: ^testing.T, path: string, status: Status, first: u8 = 0) {
  data, _, found := save_load(path, 2, context.temp_allocator)
  testing.expect_value(t, found, status)
  if status == .Loaded || status == .Loaded_Backup {
    testing.expect_value(t, data[0], first)
  } else {
    testing.expect_value(t, len(data), 0)
  }
}

@(private = "file")
damage :: proc(t: ^testing.T, path: string) {
  bytes, error := os.read_entire_file(path, context.temp_allocator)
  testing.expect(t, error == nil)
  bytes[len(bytes) - 1] ~= 1
  testing.expect(t, os.write_entire_file(path, bytes) == nil)
}

@(test)
a_save_comes_back_with_its_version :: proc(t: ^testing.T) {
  path := fixture_path(t, "save")
  defer fixture_remove(path)
  expect_load(t, path, .Missing)
  testing.expect(t, save_store(path, 1, {5, 6}))
  data, version, status := save_load(path, 2, context.temp_allocator)
  testing.expect_value(t, status, Status.Loaded)
  testing.expect_value(t, version, 1)
  testing.expect_value(t, len(data), 2)
  testing.expect(t, !os.exists(backup_path(path)))
}

@(test)
a_damaged_save_uses_the_backup_and_never_replaces_it :: proc(t: ^testing.T) {
  path := fixture_path(t, "save")
  defer fixture_remove(path)
  testing.expect(t, save_store(path, 2, {1}))
  testing.expect(t, save_store(path, 2, {2}))
  expect_load(t, path, .Loaded, 2)
  damage(t, path)
  expect_load(t, path, .Loaded_Backup, 1)
  testing.expect(t, save_store(path, 2, {3}))
  expect_load(t, path, .Loaded, 3)
  damage(t, path)
  expect_load(t, path, .Loaded_Backup, 1)
  testing.expect(t, os.remove(path) == nil)
  expect_load(t, path, .Loaded_Backup, 1)
  damage(t, backup_path(path))
  expect_load(t, path, .Damaged)
}

@(private = "file")
expect_unchanged_by_older_store :: proc(t: ^testing.T, path: string) {
  main_before, _ := os.read_entire_file(path, context.temp_allocator)
  backup_before, _ := os.read_entire_file(backup_path(path), context.temp_allocator)
  expect_load(t, path, .Newer)
  testing.expect(t, !save_store(path, 2, {1}))
  main_after, _ := os.read_entire_file(path, context.temp_allocator)
  backup_after, _ := os.read_entire_file(backup_path(path), context.temp_allocator)
  testing.expect_value(t, string(main_after), string(main_before))
  testing.expect_value(t, string(backup_after), string(backup_before))
}

@(test)
a_newer_backup_stays_when_the_main_file_is_damaged_or_missing :: proc(t: ^testing.T) {
  path := fixture_path(t, "save")
  defer fixture_remove(path)
  testing.expect(t, save_store(path, 3, {8}))
  testing.expect(t, save_store(path, 3, {9}))
  damage(t, path)
  expect_unchanged_by_older_store(t, path)
  testing.expect(t, os.remove(path) == nil)
  expect_unchanged_by_older_store(t, path)
  testing.expect(t, !os.exists(path))
}

@(test)
an_older_main_file_is_replaced_and_its_newer_backup_stays :: proc(t: ^testing.T) {
  path := fixture_path(t, "save")
  defer fixture_remove(path)
  testing.expect(t, save_store(path, 2, {4}))
  testing.expect(t, save_store(backup_path(path), 3, {8}))
  before, _ := os.read_entire_file(backup_path(path), context.temp_allocator)
  testing.expect(t, save_store(path, 2, {5}))
  expect_load(t, path, .Loaded, 5)
  after, _ := os.read_entire_file(backup_path(path), context.temp_allocator)
  testing.expect_value(t, string(after), string(before))
}

@(test)
a_newer_save_stays_as_it_is :: proc(t: ^testing.T) {
  path := fixture_path(t, "save")
  defer fixture_remove(path)
  testing.expect(t, save_store(path, 3, {9}))
  before, _ := os.read_entire_file(path, context.temp_allocator)
  expect_load(t, path, .Newer)
  testing.expect(t, !save_store(path, 2, {1}))
  after, _ := os.read_entire_file(path, context.temp_allocator)
  testing.expect_value(t, string(after), string(before))
}

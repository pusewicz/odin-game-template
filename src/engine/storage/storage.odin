package storage

import "core:hash"
import "core:log"
import "core:mem"
import "core:os"
import "core:strings"

MAGIC :: [4]u8{'S', 'A', 'V', 'E'}
SIZE_LIMIT :: 16 * 1024 * 1024

Status :: enum {
  Missing,
  Loaded,
  Loaded_Backup,
  Damaged,
  Newer,
}

@(private)
Header :: struct #packed {
  magic:    [4]u8,
  version:  u32le,
  size:     u32le,
  checksum: u32le,
}

save_format :: proc(version: u32, data: []u8, allocator := context.allocator) -> []u8 {
  bytes := make([]u8, size_of(Header) + len(data), allocator)
  header := Header {
    magic    = MAGIC,
    version  = u32le(version),
    size     = u32le(len(data)),
    checksum = u32le(checksum(version, data)),
  }
  copy(bytes, mem.ptr_to_bytes(&header))
  copy(bytes[size_of(Header):], data)
  return bytes
}

save_parse :: proc(bytes: []u8) -> (data: []u8, version: u32, ok: bool) {
  if len(bytes) < size_of(Header) {
    return nil, 0, false
  }
  header: Header
  copy(mem.ptr_to_bytes(&header), bytes)
  payload := bytes[size_of(Header):]
  if header.magic != MAGIC ||
     int(header.size) != len(payload) ||
     len(payload) > SIZE_LIMIT ||
     u32(header.checksum) != checksum(u32(header.version), payload) {
    return nil, 0, false
  }
  return payload, u32(header.version), true
}

save_store :: proc(path: string, version: u32, data: []u8) -> bool {
  _, main_version, main := read_save(path, context.temp_allocator)
  _, backup_version, backup := read_save(backup_path(path), context.temp_allocator)
  backup_is_newer := backup == .Loaded && backup_version > version
  if main == .Loaded ? main_version > version : backup_is_newer {
    log.warn("The save or its backup has a newer version. Both stay as they are")
    return false
  }
  bytes := save_format(version, data, context.temp_allocator)
  return file_replace(path, bytes, keep_backup = main == .Loaded && !backup_is_newer)
}

save_load :: proc(
  path: string,
  newest_version: u32,
  allocator := context.allocator,
) -> (
  data: []u8,
  version: u32,
  status: Status,
) {
  data, version, status = read_save(path, allocator)
  if status != .Loaded {
    backup_status: Status
    main_status := status
    data, version, backup_status = read_save(backup_path(path), allocator)
    if backup_status != .Loaded {
      return nil, 0, main_status if main_status != .Missing else backup_status
    }
    log.warnf("The save is %v. The game uses the backup", main_status)
    status = .Loaded_Backup
  }
  if version > newest_version {
    delete(data, allocator)
    return nil, version, .Newer
  }
  return data, version, status
}

file_replace :: proc(path: string, data: []u8, keep_backup := false) -> bool {
  staged := strings.concatenate({path, ".new"}, context.temp_allocator)
  if error := write_and_flush(staged, data); error != nil {
    log.errorf("Cannot write a file: %v", error)
    os.remove(staged)
    return false
  }
  if keep_backup {
    if error := os.rename(path, backup_path(path)); error != nil {
      log.errorf("Cannot keep the backup: %v", error)
      return false
    }
  }
  if error := os.rename(staged, path); error != nil {
    log.errorf("Cannot replace a file: %v", error)
    return false
  }
  return true
}

@(private)
backup_path :: proc(path: string) -> string {
  return strings.concatenate({path, ".backup"}, context.temp_allocator)
}

@(private = "file")
write_and_flush :: proc(path: string, data: []u8) -> os.Error {
  file := os.create(path) or_return
  _, write_error := os.write(file, data)
  flush_error := os.sync(file)
  close_error := os.close(file)
  if write_error != nil {
    return write_error
  }
  return flush_error if flush_error != nil else close_error
}

@(private = "file")
read_save :: proc(
  path: string,
  allocator := context.allocator,
) -> (
  data: []u8,
  version: u32,
  status: Status,
) {
  if !os.exists(path) {
    return nil, 0, .Missing
  }
  bytes, error := os.read_entire_file(path, context.temp_allocator)
  if error != nil {
    return nil, 0, .Damaged
  }
  payload, saved_version, ok := save_parse(bytes)
  if !ok {
    return nil, 0, .Damaged
  }
  copied := make([]u8, len(payload), allocator)
  copy(copied, payload)
  return copied, saved_version, .Loaded
}

@(private = "file")
checksum :: proc(version: u32, data: []u8) -> u32 {
  version := u32le(version)
  return hash.crc32(data, hash.crc32(mem.ptr_to_bytes(&version)))
}

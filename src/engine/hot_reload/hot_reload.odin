package hot_reload

import "core:dynlib"
import "core:fmt"
import "core:log"
import "core:os"
import "core:time"

Loader :: struct {
  directory:   string,
  source_path: string,
  last_write:  time.Time,
  loaded:      [dynamic]Loaded_Library,
}

@(private)
Loaded_Library :: struct {
  handle: dynlib.Library,
  path:   string,
}

loader_init :: proc(loader: ^Loader, name: string) -> bool {
  directory, directory_error := os.get_executable_directory(context.allocator)
  if directory_error != nil {
    log.errorf("Cannot find the executable directory: %v", directory_error)
    return false
  }
  loader.directory = directory
  loader.source_path = fmt.aprintf("%s/%s.%s", directory, name, dynlib.LIBRARY_FILE_EXTENSION)
  return true
}

loader_destroy :: proc(loader: ^Loader) {
  for library in loader.loaded {
    dynlib.unload_library(library.handle)
    os.remove(library.path)
    delete(library.path)
  }
  delete(loader.loaded)
  delete(loader.source_path)
  delete(loader.directory)
  loader^ = {}
}

loader_poll :: proc(loader: ^Loader) -> (library: dynlib.Library, changed: bool) {
  last_write, stat_error := os.modification_time_by_path(loader.source_path)
  if stat_error != nil || last_write == loader.last_write {
    return nil, false
  }
  loader.last_write = last_write

  path := fmt.aprintf(
    "%s/hot_%d_%d.%s",
    loader.directory,
    os.get_pid(),
    len(loader.loaded),
    dynlib.LIBRARY_FILE_EXTENSION,
  )
  if copy_error := os.copy_file(path, loader.source_path); copy_error != nil {
    log.errorf("Cannot copy %s: %v", loader.source_path, copy_error)
    delete(path)
    return nil, false
  }
  handle, loaded := dynlib.load_library(path)
  if !loaded {
    log.errorf("Cannot load %s: %s", path, dynlib.last_error())
    os.remove(path)
    delete(path)
    return nil, false
  }
  append(&loader.loaded, Loaded_Library{handle, path})
  return handle, true
}

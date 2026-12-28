package shared

import "core:slice"

Save_Step :: struct {
  size:    int,
  upgrade: proc(data: rawptr),
}

save_upgrade :: proc(steps: []Save_Step, version: u32, data: []u8, buffer: []u64) -> bool {
  if version < 1 || int(version) > len(steps) || len(data) != steps[version - 1].size {
    return false
  }
  for step in steps {
    assert(step.size <= slice.size(buffer), "The buffer is too small for a save")
  }
  copy(slice.to_bytes(buffer), data)
  for step in steps[version - 1:len(steps) - 1] {
    step.upgrade(raw_data(buffer))
  }
  return true
}

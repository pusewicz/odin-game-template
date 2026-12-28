package game

Random :: struct {
  state: u64,
}

random_next :: proc(random: ^Random) -> u64 {
  random.state += 0x9e3779b97f4a7c15
  value := random.state
  value = (value ~ (value >> 30)) * 0xbf58476d1ce4e5b9
  value = (value ~ (value >> 27)) * 0x94d049bb133111eb
  return value ~ (value >> 31)
}

random_index :: proc(random: ^Random, count: int) -> int {
  return int(random_next(random) % u64(count))
}

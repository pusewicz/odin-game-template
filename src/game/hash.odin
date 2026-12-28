package game

@(private = "file")
HASH_SEED :: 0xcbf29ce484222325
@(private = "file")
HASH_PRIME :: 0x100000001b3

// GAME: add each value of your state that the rules change.
state_hash :: proc(state: ^State) -> u64 {
  hash := u64(HASH_SEED)
  add(&hash, state.random.state)
  add(&hash, state.tick)
  add(&hash, u64(transmute(u32)state.square.position.x))
  add(&hash, u64(transmute(u32)state.square.position.y))
  add(&hash, u64(state.beeps))
  add(&hash, u64(state.save.count))
  return hash
}

@(private = "file")
add :: proc(hash: ^u64, value: u64) {
  hash^ = (hash^ ~ value) * HASH_PRIME
}

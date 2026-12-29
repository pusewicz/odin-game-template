package main

import "core:fmt"
import "core:sync"
import "core:thread"

start: sync.Barrier
counter: int

main :: proc() {
  sync.barrier_init(&start, 2)
  first := thread.create_and_start(count)
  second := thread.create_and_start(count)
  thread.join_multiple(first, second)
  fmt.println(counter)
}

count :: proc() {
  sync.barrier_wait(&start)
  for _ in 0 ..< 100_000 {
    counter += 1
  }
}

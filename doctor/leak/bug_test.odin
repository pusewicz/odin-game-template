package main

import "core:testing"

@(test)
a_test_that_leaks :: proc(t: ^testing.T) {
  number := new(int)
  number^ = 1
}

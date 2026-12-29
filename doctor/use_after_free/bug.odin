package main

import "core:fmt"

main :: proc() {
  number := new(int)
  free(number)
  fmt.println(number^)
}

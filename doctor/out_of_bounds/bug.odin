package main

import "core:fmt"

main :: proc() {
  numbers := make([]int, 4)
  fmt.println(raw_data(numbers)[len(numbers)])
}

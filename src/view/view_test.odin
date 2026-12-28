#+build !freestanding
package view

import "core:testing"

import "../game"

@(test)
one_press_makes_one_beep :: proc(t: ^testing.T) {
  fixture := fixture_create()
  defer free(fixture)
  fixture_update(fixture)
  testing.expect_value(t, len(fixture.frame.sounds), 0)
  game.state_step(&fixture.rules, {pressed = {.Primary}})
  fixture_update(fixture)
  testing.expect_value(t, len(fixture.frame.sounds), 1)
  testing.expect_value(t, fixture.frame.sounds[0].sound, int(Sound.Beep))
  fixture_update(fixture)
  testing.expect_value(t, len(fixture.frame.sounds), 0)
}

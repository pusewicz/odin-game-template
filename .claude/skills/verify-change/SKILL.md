---
name: verify-change
description: Proves that a change in this game works and breaks nothing else. Use after each change of rules, view, sound, shaders, engine or assets, before you say that it is done.
---

# Verify a change

1. Before the change, save the old result: `rake shot SEED=7 AT=4 OUT=build/before`. Choose a seed and a time that show the change. It saves
   `picture.png`, and `sound.wav` from the start to that time.
2. Make the change. Run the same command with `OUT=build/after`.
3. Compare: `cmp build/before/picture.png build/after/picture.png`, and the same for `sound.wav`. The same seed and time give the same bytes, so each
   difference comes from the change.
4. Open `build/after/picture.png` and look at it. Equal bytes do not show that the change is visible, and different bytes do not
   show that it is correct.
5. Look at the diff for comments that you added, and remove them. Only `GAME:` and `TODO-UPDATE-COMMENT:` may stay.
6. Run `rake`, and `rake check` before a release or after a change of the engine. Then run `rake playtest SEEDS=500`: the bot must finish each game with a valid state.
7. Run `rake reference:check`. It compares the scenes of `game.rb` with `references`. On a difference, it names the scene, and saves the new picture and
   `difference.png` in `build/references/<scene>`. Different pixels are pink.
8. For the engine, shaders or the window, also run `rake smoke`, and `rake smoke:linux` and `rake smoke:windows` if Docker runs.

## If a reference is different

- You expected no difference: find the cause. Do not update the references.
- You expected it: look at the new picture and the difference picture, and tell the owner what changed and why. Run
  `rake reference:update` only when the owner agrees, and tell them that the references belong in the same commit.
- A changed `state` line means that the rules changed. A change of the view alone must not do this.

## What this does not prove

The bot does not use the menu, a real gamepad, the window or the sound device. Say so if the change is there.
Sound can be compared, but only a person can say that it sounds good.
The references are equal on macOS with Metal, and on Linux and Windows with a software Vulkan driver. With an earlier example, picture and sound were also equal on Windows 11 with an NVIDIA GPU. Other GPUs were not tested. A pixel may differ by 2 of 255
steps for this reason.

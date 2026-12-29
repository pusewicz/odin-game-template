---
name: release
description: Makes a release of this game for macOS, Windows, Linux and Steam. Use when the owner asks for a release, a new version, packages, signing or an upload.
---

# Release

Commit, sign, notarize or upload only when the owner asks for that step in this conversation. Never ask for a password or a key: the owner logs in.

## Prepare

1. Set `version` in `game.rb`. The owner chooses the number.
2. Run `rake save:sample`, and then `rake save:check`. A new sample belongs in the commit. Do not change a released sample.
3. Run `rake check`, `rake fuzz`, `rake playtest SEEDS=500`, `rake speed`, `rake smoke` and `rake smoke:crash`.
4. Run `rake smoke:linux`, `rake smoke:windows`, `rake windows:programs` and `rake windows:test`. Start the CI by hand, because only its Windows computers test all
   crash reports. This costs Actions minutes in a private repository, so ask the owner first.
5. Ask the owner for a commit before you build, because each log and crash report names the commit. The tree must be clean, or the name ends in `-dirty`.

## Build

- `rake package:windows`, `rake package:linux`: packages in `build/packages`.
- `rake package:macos`: a local signature, only for tests. macOS blocks it after a download.
- `rake app:release`: signs, notarizes, staples and packs the macOS app. It stops if `SIGN_IDENTITY` or `NOTARY_PROFILE` is not set.
- Keep the folder `build` of the release. `rake crash REPORT=...` needs its binaries.

## Steam

There is no Rake task for the upload. The owner needs an app id, one depot for each system and a build script for `steamcmd`.

- In Steamworks, select "Steam Linux Runtime 4.0" under Installation, Linux Runtime.
- Unpack the packages in one folder for each depot. Upload first to a branch with a password, not to `default`.

## Tests by a person on real devices

- Start the downloaded package on macOS, Windows and Linux. Not from the folder where it was built.
- Sound, full screen, two displays, and the change of the display scale.
- One Xbox, one PlayStation and one Nintendo gamepad: prompts, new buttons in the menu, removal during a game.
- Sleep and wake, lost focus, minimized window: the game pauses and has no large step.
- A save and settings from the last released version.
- Play one game to the end in each language.

## Nobody has tested

- Signing with a real Developer ID, notarization and stapling.
- An upload to Steam.
- The Linux version on a real GPU and a real desktop. A software driver ran it.

When a step has been done with success, remove it from this list.

Later, if a device is available: a Steam Deck.

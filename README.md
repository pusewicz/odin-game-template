# Odin Game Template

A small base for one game in Odin on SDL3. It has a window, pixel art, sound, a menu, settings, saves, two languages, hot
reload, crash reports, a bot, tests and packages for macOS, Windows and Linux. The example is a square that moves in an empty room and beeps.

## Tools

- Odin `dev-2026-12a`, `odinfmt`, `mold`, Ruby with Rake, CMake, Ninja and a C compiler.
- `.ruby-version` names Ruby 4.1. The Rake files also run on Ruby 3.3 and later. `bundle install` installs RuboCop for `rake check`; other tasks do not need it.
- `ffmpeg` for `rake record`. Docker for the Linux and Windows builds.
- On Ubuntu 26.04, `sudo packaging/ubuntu/setup.sh` installs the compiler, `mold`, Ruby and the development packages of SDL.
- `rake odin:install` installs the pinned Odin and `odinfmt` in `.tools`, and `rake odin:path` prints the folders for `PATH`.
- `mold` is the linker: `brew install mold`. Its macOS support is a beta version. `LINKER=default rake ...` uses the system linker,
  and `rake lint` also builds with it.

## Start a new game

1. Clone this repository, and keep it as the remote `template`:

   ```
   git clone -o template https://github.com/pusewicz/odin-game-template.git my-game
   cd my-game
   git remote add origin <address of the new, empty repository>
   ```

2. Install the pinned SDL, miniaudio and shader compiler in `.tools`: `rake setup`. It also sets `core.hooksPath` of this repository to
   `.githooks`. Before each commit, the hook checks format and layers of the staged files.
3. Answer the questions below, and write a new `README.md`.
4. Run `rake game:check` until it finds nothing. In Claude Code, a hook runs it at the start of each session, and Claude offers to do the missing steps.
5. Run `rake game:todo`. It lists each part to replace, with file and line. Remove the `GAME:` comment when a part is done.
6. Leave `rake run` open while you work: rules, picture and assets change at once. At the end, run `rake reference:update`, and look at the pictures in `references`.
7. Run `rake check`, commit, and push: `git push -u origin main`

Do not use the GitHub button "Use this template". It drops the common history, and then updates cannot merge.

### Questions before you start

- Which systems, and which oldest GPU?
- How long is one run, and why does a player start a second one?
- What must be deterministic, and on one computer or on all?
- What is the one special thing?
- What can be cut?

## Play

| | Keyboard | Gamepad |
|---|---|---|
| Move | WASD or arrow keys | left stick or D-pad |
| Beep, select in the menu | Space or Enter | bottom button |
| Menu | Escape | Start |

The menu changes the volumes, full screen, the language, and the keys and buttons.

## Structure

| Folder | Content |
|---|---|
| `game.rb` | name, window title, bundle id, version, reference scenes and speed limits |
| `src/game` | rules, state, save, bot and random numbers. A fixed step of 1/60 s and a seed. The same input gives the same game |
| `src/view` | turns the state into sprites, sounds and loops. It also has the menu and the texts |
| `src/passes` | the drawing passes of the game and their shaders. The example has one pass for sprites |
| `src/shared/picture.odin` | the picture size, and the data that the view gives to the passes |
| `assets` | atlas with the font, sound and icon. `rake assets:draw` makes them with `assets/draw.rb`. If you draw them by hand, delete `draw.rb` and `truetype.rb`, because the script writes over them |
| `references` | pictures and hashes of the bot games. `rake reference:check` compares them |
| `src/shared` | the types between all parts: input, settings, frame, module API |
| `src/module` | exports game and view as one library for hot reload |
| `src/host` | the main program. It owns the memory, the settings file and the save file, and connects everything |
| `src/engine` | `platform`, `renderer`, `audio`, `storage`, `diagnostics`, `hot_reload`, `recorder` |
| `doctor` | planted bugs that prove that the sanitizers and the leak check work |
| `tools`, `packaging`, `rakelib` | small tools for checks, package files, Rake tasks |
| `.claude`, `.githooks`, `.github` | skills, a setup hook and a format hook for Claude Code, the commit hook, and the CI |

A usual game changes only `game.rb`, `README.md`, `references`, `assets`, `src/game`, `src/view`, `src/passes` and `src/shared/picture.odin`. `rake -T` lists all tasks.

## Checks

- `rake`: lint, tests and a debug build. `rake check` is the full gate: also RuboCop, the address and thread sanitizers, and the references.
- `rake fuzz ROUNDS=1000000 SEED=1`: change bytes in saves and replays, with the address sanitizer. The tests do the same with fewer rounds.
- CI (`.github/workflows/ci.yml`): a push to `main` and a pull request start one job, `rake check` on Ubuntu. A tag `v*`, or a start by hand, runs all
  seven: Ubuntu on x86-64 and ARM, macOS, the Steam Linux Runtime, the Windows cross-build, and its tests, picture and crash reports on Windows Server 2022 and 2025.
- In a private repository, GitHub Actions costs money. A minute on macOS costs about ten times as much as on Linux.

## Files of the player

The folder is `~/Library/Application Support/<id>` on macOS, `~/.local/share/<id>` on Linux and `%APPDATA%\<id>` on Windows.

- `settings.txt`: a wrong value gets its default.
- `save.dat`: `save.dat.backup` is the last good file before it.
- `log.txt` and three older logs.
- `crash.txt`: the last crash. The next start renames it to `crash.1.txt`. `rake crash REPORT=crash.txt` adds the names of the procedures.
  Keep the folder `build` of each release for this.

- `replay-*.dat`: the last five sessions, with the seed, the save and the actions, but no typed text. `crash.txt` names its file.
  `rake replay FILE=<file>` plays one again.

Nothing goes over the network.

## Release

- macOS: `rake app` makes a local signature. macOS blocks such a download. `rake app:release` signs, notarizes and packs the app. Set
  `SIGN_IDENTITY` to your Developer ID certificate, and `NOTARY_PROFILE` to a profile of `xcrun notarytool store-credentials`.
- Windows: `rake package:windows`. Without a code certificate, Windows shows a warning for a download.
- Linux: `rake package:linux` builds in the Steam Runtime 4 SDK, and the binary needs glibc 2.38 or later. In Steamworks, select
  "Steam Linux Runtime 4.0" under Installation, Linux Runtime. The default for native games is an older runtime. The runtime
  does not help a download outside Steam.

## Update from the template

```
rake template:check
rake template:update
```

`template:update` needs a clean tree. It fetches the template, merges `template/main` and runs the tests. It always keeps your
version of `game.rb`, `README.md`, `references`, `assets`, `src/game`, `src/view`, `src/passes` and `src/shared/picture.odin`. If you and the template changed the same other file, it
stops and lists the file. If the tests fail after the merge, the types in `src/shared` or the renderer base changed: adapt your game.

If you use only `git merge template/main`, Git also merges changes of the example into your game.

## Limits

- There is no browser version. SDL 3.4 has no WebGPU driver. The host and the engine are separate from the game, so that
  a browser version can come with SDL 3.6.
- There is no console version. `src/shared`, `src/game` and `src/view` compile for bare ARM64 without a system, so that
  another host can use them.
- Windows and Linux need a Vulkan 1.1 driver. There are no Direct3D shaders.

## License

The template has the zlib license, in `LICENSE`. You can use it for commercial and closed games, and a released game does not
need to name it. Keep `LICENSE` in the source of your game: it covers the parts that come from the template, not your own work.

The font `assets/fonts/monogram-extended.ttf` is [monogram](https://datagoblin.itch.io/monogram) 1.1.0 by datagoblin (Vinicius Menezio). It is
CC0: you can use it for all purposes, and you need not name it.

The repository does not contain SDL (zlib), miniaudio (public domain or MIT-0) or Slang. `rake setup` downloads them.

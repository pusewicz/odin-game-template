# Odin Game Template

A base for one game in Odin on SDL3. `README.md` tells how to start a game and how to update from the template.

## Rules

- A game can change each file: the engine, the host, the build, the checks, the packages, the CI and this file. Do not refuse or avoid a change because of its folder.
- The rules below describe the design of now. If the owner wants a different design, change the code, its check and the rule here together.
- Do all work through Rake. `rake -T` lists the tasks. Add a task when a command is necessary more than once.
- Do not write comments in code. The owner writes them by hand: do not remove or change those. If a change makes one wrong, put `// TODO-UPDATE-COMMENT: <reason>` and `// ---` above it.
- `GAME:` marks a part that a new game replaces. `rake game:todo` lists them. The person removes a mark when the part is done.
- Use two spaces in all files, never tabs. Write imperative, procedural Odin.
- Use SDL3 and miniaudio only. Do not add SDL_mixer, SDL_ttf or SDL_image.
- `build/` and `.tools/` are generated, so an edit there is lost. Change the source or the task that makes the file.
- `rake template:update` keeps the version of the game for the paths in `GAME_OWNED_PATHS` in `rakelib/template.rake`. It merges all other files, and a file that
  both changed can conflict. This is no reason against a change. If the game replaces a file fully, add its path to that list.
- Change the state of an actor in one procedure, which also clears the timers of the old state.
- Each fact has one owner. If two numbers must fit, calculate one from the other, or test it.
- Saved enum values have fixed numbers, and saved fields have fixed sizes.
- When the owner asks for commits, make one for each working step.

## Commands

- `rake setup`: install the pinned SDL, miniaudio and `slangc`. Do this first.
- `rake`: lint, test and build. `rake check`: the full gate, also with RuboCop, the sanitizers and the references.
- `rake lint:ruby` and `rake fmt:ruby`: RuboCop for the Rake files. They need `bundle install`. The rules are for Ruby 4.1, but the Rake files must also run on
  Ruby 3.3, which the Steam container and Ubuntu 26.04 have.
- `rake doctor`: prove that the sanitizers and the leak check find planted bugs on this computer.
- `rake test:asan` and `rake test:tsan`: the tests with the address and the thread sanitizer. `rake fuzz ROUNDS=1000000 SEED=1`: damage saves and replays.
- `rake windows:programs windows:test`: the tests for Windows. `rake windows:smoke`: frames and all four crashes, only on Windows.
- `rake game:check`: find missing setup steps of a new game.
- `rake run`: hot reload. `rake run:release`: full speed.
- `rake shot SEED=7 AT=4`: save a picture without a window. The same seed and time give the same bytes.
- `rake record SEED=7 SECONDS=10`: save a video with sound. Without ffmpeg it fails, but `sound.wav` is complete. A shot also saves `sound.wav`, and needs no ffmpeg.
- `rake playtest SEEDS=500`: the bot must finish each seed, and `state_is_valid` must accept each state. It prints a hash of the last states.
- `rake reference:check`: compare pictures, sound and states with `references`. Only a person decides about `reference:update`.
- `rake speed`: measure the rules and the building of the frame. It warns above the limits in `game.rb`.
- `rake smoke`: present frames with Metal validation. It needs an unlocked display. `smoke:linux` and `smoke:windows` use Docker.
- `rake smoke:crash`: crash in four ways and check the reports. `-crash` ends with code 86 after the report. `-crash-to-system` gives the crash to the system,
  as a real crash does, and macOS opens a window. No task uses it.
- `rake replay FILE=...`: play a session of a player again. `replay:record` does it without a window.
- `rake app`, `rake package:macos`, `package:windows`, `package:linux`: make the packages. `app:release` notarizes.
- `rake odin:install`: the pinned Odin and `odinfmt`, for CI and new computers.
- The binary takes `-help`. `-data:<folder>` uses other files for settings, save and logs. `-paused` starts in the menu.

## Skills

- `verify-change`: prove a change. `add-content`: add a sprite, sound, action, text, shader or setting. `release`: make a release.

## Layers

- `src/shared` imports no project package. `src/game` imports `shared`. `src/view` imports `game` and `shared`.
- They must not import the engine, `vendor:` or system packages. `rake lint:layers` checks this with the compiler: no `engine`
  collection, an empty `vendor` collection, `-sandbox-root`, and a list of permitted `core:` packages in `rakelib/lint.rake`.
- The check uses the target `freestanding_arm64`. Put `#+build !freestanding` in test files of these packages.
- Time, seeds, memory and the temp allocator come from the host. Do not use the default allocator in these packages.
- Do not put changing globals in `shared`, `game` or `view`. The host and the library each have a copy. Use `@(rodata)` or a state.
- The host knows only `shared.Api`. It never reads the game state.
- For references to things that can go away, use `core:container/handle_map`. Its handles have a generation. The layers permit it.
- Random numbers of the rules come from `game.Random`, never from `core:math/rand`.
- `ODIN_MATH_PURE` is on in all builds. Without it, `sin` and `pow` come from the system, and the states can be different.
  Use `f32` for `sin`, `cos` and `tan` in the rules: the `f64` versions differ between ARM and x86 also with this define.
- Only `src/engine/audio` knows miniaudio. Game and view send requests with the types of `src/shared`.

## Hot reload

- Debug builds load `build/<platform>/debug/module`. Release builds import `src/module` directly.
- The states of game and view are separate memory blocks of the host. A changed layout resets only its own state. The log
  tells which state was kept.
- A change in `src/shared` can change the API. Then the host refuses the library: build and start again.
- Old libraries stay loaded, because a state can point to their constants.
- The view embeds the files in `assets`, so they reload too.
- The view finds events when it compares the rules with its last copy. Zero or many ticks in a frame are correct.

## Renderer

- `src/engine/renderer` is the base: device, window, frame, capture, textures, buffers and pipelines. It imports no project package.
- `src/passes` belongs to the game: `passes_draw` is the list of passes. The host calls it, the view only fills `Picture`.
- `picture_layout` in `src/shared/picture.odin` gives the size of the picture. The rules use `CANVAS_SMALLEST`, never the size of the window.
- `layout_test.odin` checks scenes, menu pages and a bot game in all languages: no text over a text, all in the picture and in the atlas.

## Font

- The font is `assets/fonts/monogram-extended.ttf`. `rake assets:draw` draws its letters in `assets/atlas.png` with `assets/truetype.rb`. The game reads only the atlas.
- The TTF has no ○, □ and △ for the PlayStation buttons, and its × is small. `SHAPES` in `assets/draw.rb` draws these four.

## HiDPI

- SDL window sizes are pixels on Windows and X11, and points on macOS and Wayland. `src/engine/platform/display.odin` converts them. Do not give SDL a size without it.
- The picture, the swapchain and the layout use real pixels, and read the size in each frame. Do not store it.
- SDL gives a mouse position in window units. `shared.window_to_canvas` changes it to the canvas.
- `-display` writes sizes and scales to the log, and exits. A crash report has the last values.
- Windows reads the DPI awareness from `packaging/windows/game.manifest`, before SDL sets the same one. `build:windows` checks it in the exe.

## Replay

- A session writes `replay-*.dat` in the folder of the player: seed, loaded save, inputs and a state hash each second. The last five stay.
- All that the rules use must come from the seed, the save and `Input`. If the rules need more at the start, add it to `Session_Header` and increase `SESSION_FORMAT`.
- After a hot reload the file ends. Make a commit before a test session: a replay without a commit, or from a changed tree, cannot name its rules.

## Private paths

- `rake package:*`, `rake app` and `app:release` stop if a binary or package has the home folder, the project folder or the user name of this computer.
  A user name with less than 5 characters counts only in a folder path of a user.

## Save and settings

- Before the first release, change `Save` in `src/game/save.odin` as you like. Before each release, `rake save:sample` keeps a sample in `src/game/saves`.
- To change `Save` after a release: copy the old type to `Save_<n>`, increase `SAVE_VERSION`, and add its size and an upgrade procedure to `SAVE_STEPS`.
  Keep all old steps. `src/shared/shared_test.odin` has an example with three versions.
- A test loads all samples. It fails if `Save` changed after its sample, or if an old version has no sample.
- The host writes when `Status.save_revision` changes. The old good file becomes the backup. A save from a newer version is never replaced.
- The view changes the settings, and the host applies and stores them.

## Pause

- Lost focus, a minimized window, a removed gamepad and a sleep of the computer set `View_Input.interrupted`. The view opens the menu.
- While `Frame.paused` is true, the game gets no ticks, and effects and music stop. The interface group continues.

## Audio

- SDL is the device. miniaudio has no device and no threads: the SDL callback and the recorder both call `audio_render`.
- The audio callback holds the lock of the SDL stream. Use the `audio_*` procedures, not miniaudio, in the host.
- Do not allocate in the callback. A test counts the allocations.
- miniaudio also has a node graph for effects. Its repository has a reverb node in `extras/nodes/ma_reverb_node`. The template
  does not use them. Add a node only in `src/engine/audio`.
- `MA_NO_DEVICE_IO` and similar options change the structures. The Odin bindings then read wrong fields. The game compares them at the start.

## Crash reports

- `rake crash` shows the nearest symbol before the address. A name can be wrong for a procedure without a symbol.
- One hook writes the report for assertions and bounds errors, and a signal handler for the rest.
- `core:debug/trace` is not used: on macOS it links a private framework, and it stops in a signal handler.
- Release binaries on Linux and Windows have no names. The report has offsets, and `rake crash` finds the names.
- `rake smoke:windows` tests only assertions and bounds. Wine on Rosetta stops at a real memory fault. `rake windows:smoke` tests all
  four crashes, and needs a real Windows. All four were tested by hand on Windows 11.
  Also about 1 of 8 starts stops with "rosetta error" when SDL starts its gamepad system. A program with only SDL does the same, and never without
  gamepads. The task then tries again, at most three times.
- Only the main thread has a stack for the signal handler. An overflow on another thread gives no report.
- Do not put a path or the name of the player in a report or a log.

## Traps

- Give `engine_link_arguments` to each target that uses the engine. Without them, Odin links the Homebrew SDL without a message.
- Odin always links macOS programs with `-L/opt/homebrew/lib -lSDL3`, before our flags. If Homebrew has SDL, the linker prints a warning about
  its `libSDL3.0.dylib`. `-force_load` and `-dead_strip_dylibs` keep it out of the binary. Each build of the game checks this with `otool -L`.
- `rakelib/odin.rake` pins the Odin release for the CI and the Steam container. The Odin of this computer must be the same release. Homebrew has `dev-2026-12a` but prints `dev-2026-12`. The real
  `dev-2026-12` stops with "ODIN_MATH_PURE is unused".
- Test with a debug build. Only the debug device of SDL_GPU finds wrong texture and buffer usage.
- Slang makes SPIR-V 1.3 at least. This needs Vulkan 1.1, and SDL asks for 1.0 if `create_device` does not set it.
- `rake build:linux` uses the Steam Runtime 4 SDK, pinned by digest in `packaging/linux/Dockerfile`. On ARM computers it is emulated and slow.
- Do not read a C variable with `foreign _`. On Windows, Odin reads it as a DLL import, and a static link leaves it empty. Use a C function.
- A test that uses SDL needs `defer sdl.CleanupTLS()` as its first line. SDL keeps data for each thread, and the leak check of the address sanitizer on Linux finds it.
- An administrator on Windows needs `rake windows:register_vulkan`: the Vulkan loader then ignores `VK_DRIVER_FILES`.
- The Steam container has its own folder in `.tools`, `linux-x86_64-steam`: its glibc is older than the one of the host.
- SDL_GPU needs the SDL video system, also for `-record`.
- The colors are not linear. Blending is done on the values of the picture files.
- Odin evaluates the upper bound of `for _ in 0 ..< f()` before each iteration. If `f` changes state, put the result in a
  variable first.

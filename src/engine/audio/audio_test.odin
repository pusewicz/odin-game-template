package audio

import "core:c"
import "core:c/libc"
import "core:slice"
import "core:sync"
import "core:testing"
import "core:time"
import ma "libraries:miniaudio"
import sdl "vendor:sdl3"

import "../../shared"

@(private = "file")
LEVEL :: 0.25

@(private = "file")
FULL :: shared.Sound_Request {
  gain  = 1,
  pitch = 1,
}

@(private = "file")
fixture_create :: proc(frames: int, level: f32 = LEVEL, clip_count := 1) -> ^Audio {
  audio := new(Audio)
  assert(audio_init(audio))
  add_clips(audio, frames, level, clip_count)
  return audio
}

@(private = "file")
add_clips :: proc(audio: ^Audio, frames: int, level: f32, count: int) {
  audio.clips = make([][][2]f32, count)
  for &clip in audio.clips {
    memory := ma.malloc(c.size_t(frames * size_of([2]f32)), nil)
    clip = ([^][2]f32)(memory)[:frames]
    slice.fill(clip, [2]f32{level, level})
  }
}

@(private = "file")
fixture_destroy :: proc(audio: ^Audio) {
  audio_destroy(audio)
  free(audio)
}

@(private = "file")
play :: proc(audio: ^Audio, request: shared.Sound_Request) {
  requests := [1]shared.Sound_Request{request}
  audio_update(audio, requests[:], nil)
}

@(private = "file")
loop :: proc(audio: ^Audio, request: shared.Sound_Request) {
  requests := [1]shared.Loop_Request{{handle = 3, request = request}}
  audio_update(audio, nil, requests[:])
}

@(private = "file")
is_silent :: proc(frames: [][2]f32) -> bool {
  for frame in frames {
    if frame != {} {
      return false
    }
  }
  return true
}

@(private = "file")
near :: proc(value, expected: f32) -> bool {
  return abs(value - expected) < 0.001
}

@(test)
a_sound_plays_one_time_with_its_gain_and_pan :: proc(t: ^testing.T) {
  audio := fixture_create(1000)
  defer fixture_destroy(audio)
  request := FULL
  request.gain = 0.5
  request.pan = -1
  play(audio, request)
  output: [2000][2]f32
  audio_render(audio, output[:])
  testing.expect(t, near(output[500].x, LEVEL / 2))
  testing.expect(t, near(output[500].y, 0))
  testing.expect(t, is_silent(output[1100:]))
  audio_update(audio, nil, nil)
  testing.expect(t, !audio.voices[0].active)
}

@(test)
the_pitch_changes_the_length :: proc(t: ^testing.T) {
  audio := fixture_create(1000)
  defer fixture_destroy(audio)
  request := FULL
  request.pitch = 2
  play(audio, request)
  output: [1000][2]f32
  audio_render(audio, output[:])
  testing.expect(t, near(output[450].x, LEVEL))
  testing.expect(t, is_silent(output[600:]))
}

@(test)
a_loop_plays_until_nobody_requests_it :: proc(t: ^testing.T) {
  audio := fixture_create(100)
  defer fixture_destroy(audio)
  output := make([][2]f32, FADE_FRAMES * 4)
  defer delete(output)
  loop(audio, FULL)
  audio_render(audio, output)
  testing.expect(t, output[0].x < LEVEL / 10)
  testing.expect(t, near(output[len(output) - 1].x, LEVEL))
  loop(audio, FULL)
  testing.expect(t, !audio.loops[1].active)
  audio_update(audio, nil, nil)
  audio_render(audio, output)
  testing.expect(t, output[0].x > LEVEL * 0.9)
  testing.expect(t, is_silent(output[FADE_FRAMES * 2:]))
  audio_update(audio, nil, nil)
  testing.expect(t, !audio.loops[0].active)
}

@(test)
a_group_has_its_volume_and_pauses_alone :: proc(t: ^testing.T) {
  audio := fixture_create(SAMPLE_RATE)
  defer fixture_destroy(audio)
  output := make([][2]f32, SMOOTH_FRAMES * 4)
  defer delete(output)
  audio_set_volume(audio, 0.5, {.Effects = 1, .Music = 0.5, .Interface = 0})
  music := FULL
  music.group = .Music
  play(audio, music)
  play(audio, {group = .Interface, gain = 1, pitch = 1})
  audio_render(audio, output)
  testing.expect(t, near(output[len(output) - 1].x, LEVEL / 4))

  play(audio, FULL)
  audio_set_paused(audio, {.Effects})
  audio_render(audio, output)
  testing.expect(t, near(output[len(output) - 1].x, LEVEL / 4))
  cursor: u64
  ma.sound_get_cursor_in_pcm_frames(&audio.voices[2].sound, &cursor)
  audio_render(audio, output)
  later: u64
  ma.sound_get_cursor_in_pcm_frames(&audio.voices[2].sound, &later)
  testing.expect_value(t, later, cursor)

  audio_set_paused(audio, {})
  audio_render(audio, output)
  testing.expect(t, near(output[len(output) - 1].x, LEVEL * 0.75))
}

@(test)
many_loud_voices_stay_below_the_ceiling :: proc(t: ^testing.T) {
  audio := fixture_create(2000, level = 1)
  defer fixture_destroy(audio)
  for _ in 0 ..< VOICE_COUNT * 2 {
    play(audio, FULL)
  }
  output: [1000][2]f32
  audio_render(audio, output[:])
  for frame in output {
    testing.expect(t, abs(frame.x) <= LIMITER_CEILING + 0.0001)
  }
}

@(private = "file")
play_script :: proc(audio: ^Audio, output: [][2]f32) {
  for block in 0 ..< len(output) / 800 {
    request := FULL
    request.sound = block % 3
    request.pan = f32(block % 5) / 2 - 1
    request.pitch = 1 + f32(block % 7) / 10
    if block % 2 == 0 {
      play(audio, request)
    } else {
      loop(audio, request)
    }
    audio_render(audio, output[block * 800:][:800])
  }
}

@(test)
two_runs_give_the_same_bytes_and_a_used_voice_leaves_nothing :: proc(t: ^testing.T) {
  runs: [2][][2]f32
  for &run in runs {
    run = make([][2]f32, SAMPLE_RATE)
    audio := fixture_create(5000, clip_count = 3)
    defer fixture_destroy(audio)
    play_script(audio, run)
  }
  defer for run in runs {
    delete(run)
  }
  testing.expect(t, slice.equal(runs[0], runs[1]))

  fresh := fixture_create(900, level = 0.1)
  defer fixture_destroy(fresh)
  used := fixture_create(900, level = 0.1)
  defer fixture_destroy(used)
  outputs: [2][1000][2]f32
  loud := FULL
  loud.gain = 4
  loud.pan = 1
  loud.pitch = 1.7
  for _ in 0 ..< 1000 {
    play(used, loud)
    audio_render(used, outputs[0][:37])
  }
  for &voice in used.voices {
    if voice.active {
      ma.sound_stop(&voice.sound)
    }
  }
  used.limiter_gain = 1
  play(used, FULL)
  play(fresh, FULL)
  audio_render(used, outputs[0][:])
  audio_render(fresh, outputs[1][:])
  testing.expect(t, outputs[0] == outputs[1])
}

@(private = "file")
Allocation_Count :: struct {
  calls: int,
}

@(test)
rendering_does_not_allocate :: proc(t: ^testing.T) {
  count: Allocation_Count
  callbacks := ma.allocation_callbacks {
    pUserData = &count,
    onMalloc = proc "c" (size: c.size_t, user_data: rawptr) -> rawptr {
      sync.atomic_add(&(^Allocation_Count)(user_data).calls, 1)
      return libc.malloc(size)
    },
    onRealloc = proc "c" (memory: rawptr, size: c.size_t, user_data: rawptr) -> rawptr {
      sync.atomic_add(&(^Allocation_Count)(user_data).calls, 1)
      return libc.realloc(memory, size)
    },
    onFree = proc "c" (memory: rawptr, user_data: rawptr) {
      libc.free(memory)
    },
  }
  audio := new(Audio)
  defer fixture_destroy(audio)
  testing.expect(t, audio_init(audio, &callbacks))
  add_clips(audio, 3000, LEVEL, 1)
  testing.expect(t, count.calls > 0)
  output: [800][2]f32
  for step in 0 ..< 200 {
    request := FULL
    request.pitch = 1 + f32(step % 9) / 10
    play(audio, request)
    loop(audio, request)
    audio_set_paused(audio, {.Music} if step % 11 == 0 else {})
    before := sync.atomic_load(&count.calls)
    audio_render(audio, output[:])
    testing.expect_value(t, sync.atomic_load(&count.calls), before)
  }
}

@(test)
the_decoder_makes_stereo_samples :: proc(t: ^testing.T) {
  wave: [48]u8
  copy(wave[:], "RIFF\x28\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x01\x00")
  copy(wave[24:], "\x80\xbb\x00\x00\x00\x77\x01\x00\x02\x00\x10\x00data\x04\x00\x00\x00")
  copy(wave[44:], "\x00\x40\x00\xc0")
  clip, ok := decode(wave[:])
  defer ma.free(raw_data(clip), nil)
  if !testing.expect(t, ok) || !testing.expect_value(t, len(clip), 2) {
    return
  }
  testing.expect_value(t, clip[0], [2]f32{0.5, 0.5})
  testing.expect_value(t, clip[1], [2]f32{-0.5, -0.5})
}

@(test)
the_game_and_the_sound_thread_run_together :: proc(t: ^testing.T) {
  defer sdl.CleanupTLS()
  sdl.SetHint(sdl.HINT_AUDIO_DRIVER, "dummy")
  audio := fixture_create(500)
  defer fixture_destroy(audio)
  if !testing.expect(t, audio_open_output(audio)) {
    return
  }
  for step in 0 ..< 20_000 {
    request := FULL
    request.pitch = 1 + f32(step % 13) / 10
    play(audio, request)
    if step % 3 == 0 {
      loop(audio, request)
    }
    audio_set_paused(audio, {.Music} if step % 50 < 5 else {})
    audio_set_output_active(audio, step % 200 != 0)
  }
  time.sleep(100 * time.Millisecond)
  testing.expect(t, ma.engine_get_time_in_pcm_frames(&audio.engine) > 0)
}

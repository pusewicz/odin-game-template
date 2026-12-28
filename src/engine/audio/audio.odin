package audio

import "base:runtime"
import "core:c"
import "core:log"
import ma "libraries:miniaudio"
import sdl "vendor:sdl3"

import "../../shared"

SAMPLE_RATE :: 48000
VOICE_COUNT :: 32
LOOP_COUNT :: shared.MAX_LOOPS * 2
@(private)
FADE_FRAMES :: SAMPLE_RATE / 20
@(private)
SMOOTH_FRAMES :: SAMPLE_RATE / 100
@(private = "file")
BLOCK_FRAMES :: 256

@(private)
Voice :: struct {
  sound:   ma.sound,
  source:  ma.audio_buffer_ref,
  active:  bool,
  ending:  bool,
  handle:  int,
  started: u64,
}

Audio :: struct {
  system:       bool,
  stream:       ^sdl.AudioStream,
  engine:       ma.engine,
  resources:    ma.resource_manager,
  groups:       [shared.Sound_Group]ma.sound_group,
  paused:       bit_set[shared.Sound_Group],
  clips:        [][][2]f32,
  voices:       [VOICE_COUNT]Voice,
  loops:        [LOOP_COUNT]Voice,
  play_count:   u64,
  limiter_gain: f32,
}

audio_init :: proc(audio: ^Audio, allocations: ^ma.allocation_callbacks = nil) -> bool {
  if !layout_matches() {
    log.error("The miniaudio library and its Odin bindings have different structures")
    return false
  }
  audio.limiter_gain = 1
  resources := ma.resource_manager_config_init()
  resources.jobThreadCount = 0
  resources.flags = transmute(u32)ma.resource_manager_flags{.NON_BLOCKING, .NO_THREADING}
  config := ma.engine_config_init()
  config.noDevice = true
  config.channels = 2
  config.sampleRate = SAMPLE_RATE
  config.pResourceManager = &audio.resources
  if allocations != nil {
    resources.allocationCallbacks = allocations^
    config.allocationCallbacks = allocations^
  }
  check(ma.resource_manager_init(&resources, &audio.resources)) or_return
  check(ma.engine_init(&config, &audio.engine)) or_return
  for &group in audio.groups {
    group_config := ma.sound_group_config_init_2(&audio.engine)
    group_config.volumeSmoothTimeInPCMFrames = SMOOTH_FRAMES
    group_config.flags = {.NO_SPATIALIZATION, .NO_PITCH}
    check(ma.sound_group_init_ex(&audio.engine, &group_config, &group)) or_return
  }
  return true
}

audio_open_output :: proc(audio: ^Audio) -> bool {
  if !sdl.InitSubSystem({.AUDIO}) {
    log.warnf("Cannot start the sound system: %s", sdl.GetError())
    return false
  }
  audio.system = true
  spec := sdl.AudioSpec {
    format   = .F32,
    channels = 2,
    freq     = SAMPLE_RATE,
  }
  audio.stream = sdl.OpenAudioDeviceStream(
    sdl.AUDIO_DEVICE_DEFAULT_PLAYBACK,
    &spec,
    output_callback,
    audio,
  )
  if audio.stream == nil || !sdl.ResumeAudioStreamDevice(audio.stream) {
    log.warnf("Cannot open the sound output: %s", sdl.GetError())
    return false
  }
  return true
}

audio_destroy :: proc(audio: ^Audio) {
  if audio.stream != nil {
    sdl.DestroyAudioStream(audio.stream)
  }
  if audio.system {
    sdl.QuitSubSystem({.AUDIO})
  }
  stop_everything(audio)
  for &group in audio.groups {
    ma.sound_group_uninit(&group)
  }
  ma.engine_uninit(&audio.engine)
  ma.resource_manager_uninit(&audio.resources)
  delete_clips(audio.clips)
  audio^ = {}
}

audio_set_sounds :: proc(audio: ^Audio, files: [][]u8) -> bool {
  clips := make([][][2]f32, len(files))
  for file, index in files {
    decoded: bool
    clips[index], decoded = decode(file)
    if !decoded {
      log.errorf("Cannot read the sound %d", index)
      delete_clips(clips)
      return false
    }
  }
  lock(audio)
  defer unlock(audio)
  stop_everything(audio)
  delete_clips(audio.clips)
  audio.clips = clips
  return true
}

audio_update :: proc(audio: ^Audio, sounds: []shared.Sound_Request, loops: []shared.Loop_Request) {
  lock(audio)
  defer unlock(audio)
  for &voice in audio.voices {
    if voice.active && ma.sound_at_end(&voice.sound) {
      voice_stop(&voice)
    }
  }
  for request in sounds {
    voice_start(audio, oldest_voice(audio.voices[:]), request)
  }
  update_loops(audio, loops)
}

audio_set_volume :: proc(audio: ^Audio, master: f32, groups: [shared.Sound_Group]f32) {
  lock(audio)
  defer unlock(audio)
  check(ma.engine_set_volume(&audio.engine, master))
  for volume, group in groups {
    ma.sound_group_set_volume(&audio.groups[group], volume)
  }
}

audio_set_paused :: proc(audio: ^Audio, paused: bit_set[shared.Sound_Group]) {
  if paused == audio.paused {
    return
  }
  lock(audio)
  defer unlock(audio)
  for &group, kind in audio.groups {
    sound := (^ma.sound)(&group)
    if kind in paused && kind not_in audio.paused {
      ma.sound_stop_with_fade_in_pcm_frames(sound, SMOOTH_FRAMES)
    } else if kind not_in paused && kind in audio.paused {
      ma.sound_reset_stop_time_and_fade(sound)
      ma.sound_set_fade_in_pcm_frames(sound, 0, 1, SMOOTH_FRAMES)
      check(ma.sound_start(sound))
    }
  }
  audio.paused = paused
}

audio_set_output_active :: proc(audio: ^Audio, active: bool) {
  if audio.stream == nil || sdl.AudioStreamDevicePaused(audio.stream) == !active {
    return
  }
  changed :=
    sdl.ResumeAudioStreamDevice(audio.stream) if active else sdl.PauseAudioStreamDevice(audio.stream)
  if !changed {
    log.warnf("Cannot pause or resume the sound output: %s", sdl.GetError())
  }
}

audio_render :: proc "contextless" (audio: ^Audio, output: [][2]f32) {
  read: u64
  result := ma.engine_read_pcm_frames(&audio.engine, raw_data(output), u64(len(output)), &read)
  if result != .SUCCESS {
    read = 0
  }
  for &frame in output[read:] {
    frame = {}
  }
  limit(&audio.limiter_gain, output)
}

@(private = "file")
update_loops :: proc(audio: ^Audio, requests: []shared.Loop_Request) {
  for &loop in audio.loops {
    if !loop.active {
      continue
    }
    if loop.ending {
      if !ma.sound_is_playing(&loop.sound) {
        voice_stop(&loop)
      }
      continue
    }
    wanted := false
    for request in requests {
      wanted |= request.handle == loop.handle
    }
    if !wanted {
      loop.ending = true
      ma.sound_stop_with_fade_in_pcm_frames(&loop.sound, FADE_FRAMES)
    }
  }
  for request in requests {
    if loop := find_loop(audio, request.handle); loop != nil {
      voice_adjust(loop, request.request)
      continue
    }
    loop := oldest_voice(audio.loops[:])
    if voice_start(audio, loop, request.request, looping = true) {
      loop.handle = request.handle
    }
  }
}

@(private = "file")
find_loop :: proc(audio: ^Audio, handle: int) -> ^Voice {
  for &loop in audio.loops {
    if loop.active && !loop.ending && loop.handle == handle {
      return &loop
    }
  }
  return nil
}

@(private = "file")
oldest_voice :: proc(voices: []Voice) -> ^Voice {
  chosen := &voices[0]
  for &voice in voices {
    if !voice.active {
      return &voice
    }
    if voice.started < chosen.started {
      chosen = &voice
    }
  }
  return chosen
}

@(private = "file")
voice_start :: proc(
  audio: ^Audio,
  voice: ^Voice,
  request: shared.Sound_Request,
  looping := false,
) -> bool {
  voice_stop(voice)
  clip := audio.clips[request.sound]
  check(ma.audio_buffer_ref_init(.f32, 2, raw_data(clip), u64(len(clip)), &voice.source)) or_return
  result := ma.sound_init_from_data_source(
    &audio.engine,
    (^ma.data_source)(&voice.source),
    {.NO_SPATIALIZATION},
    &audio.groups[request.group],
    &voice.sound,
  )
  if !check(result) {
    ma.audio_buffer_ref_uninit(&voice.source)
    return false
  }
  audio.play_count += 1
  voice.active = true
  voice.started = audio.play_count
  voice_adjust(voice, request)
  if looping {
    ma.sound_set_looping(&voice.sound, true)
    ma.sound_set_fade_in_pcm_frames(&voice.sound, 0, 1, FADE_FRAMES)
  }
  return check(ma.sound_start(&voice.sound))
}

@(private = "file")
voice_adjust :: proc(voice: ^Voice, request: shared.Sound_Request) {
  ma.sound_set_volume(&voice.sound, request.gain)
  ma.sound_set_pan(&voice.sound, request.pan)
  ma.sound_set_pitch(&voice.sound, request.pitch)
}

@(private = "file")
voice_stop :: proc(voice: ^Voice) {
  if voice.active {
    ma.sound_uninit(&voice.sound)
    ma.audio_buffer_ref_uninit(&voice.source)
    voice^ = {}
  }
}

@(private = "file")
stop_everything :: proc(audio: ^Audio) {
  for &voice in audio.voices {
    voice_stop(&voice)
  }
  for &loop in audio.loops {
    voice_stop(&loop)
  }
}

@(private)
decode :: proc(file: []u8) -> (clip: [][2]f32, ok: bool) {
  config := ma.decoder_config_init(.f32, 2, SAMPLE_RATE)
  count: u64
  frames: rawptr
  check(ma.decode_memory(raw_data(file), len(file), &config, &count, &frames)) or_return
  return ([^][2]f32)(frames)[:count], true
}

@(private = "file")
delete_clips :: proc(clips: [][][2]f32) {
  for clip in clips {
    ma.free(raw_data(clip), nil)
  }
  delete(clips)
}

@(private = "file")
check :: proc(result: ma.result, location := #caller_location) -> bool {
  if result != .SUCCESS {
    log.errorf("miniaudio failed: %s", ma.result_description(result), location = location)
    return false
  }
  return true
}

@(private = "file")
lock :: proc(audio: ^Audio) {
  if audio.stream != nil {
    sdl.LockAudioStream(audio.stream)
  }
}

@(private = "file")
unlock :: proc(audio: ^Audio) {
  if audio.stream != nil {
    sdl.UnlockAudioStream(audio.stream)
  }
}

@(private = "file")
output_callback :: proc "c" (
  user_data: rawptr,
  stream: ^sdl.AudioStream,
  additional, total: c.int,
) {
  context = runtime.default_context()
  frames: [BLOCK_FRAMES][2]f32
  for left := int(additional); left > 0; left -= size_of(frames) {
    audio_render((^Audio)(user_data), frames[:])
    if !sdl.PutAudioStreamData(stream, &frames, size_of(frames)) {
      return
    }
  }
}

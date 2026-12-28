package recorder

import "core:fmt"
import "core:log"
import "core:mem"
import "core:os"
import "core:slice"

Video :: struct {
  process: os.Process,
  input:   ^os.File,
}

video_start :: proc(path: string, size: [2]int, rate: int) -> (video: Video, ok: bool) {
  command := []string {
    "ffmpeg",
    "-loglevel",
    "error",
    "-y",
    "-f",
    "rawvideo",
    "-pix_fmt",
    "rgba",
    "-s",
    fmt.tprintf("%dx%d", size.x, size.y),
    "-r",
    fmt.tprint(rate),
    "-i",
    "-",
    "-c:v",
    "libx264",
    "-crf",
    "14",
    "-pix_fmt",
    "yuv420p",
    path,
  }
  pipe_keep_running_when_closed()
  reader, writer, pipe_error := os.pipe()
  if pipe_error != nil {
    log.errorf("Cannot create a pipe: %v", pipe_error)
    return {}, false
  }
  defer os.close(reader)
  process, error := os.process_start({command = command, stdin = reader, stderr = os.stderr})
  if error != nil {
    log.errorf("Cannot start ffmpeg: %v", error)
    os.close(writer)
    return {}, false
  }
  return {process, writer}, true
}

video_write :: proc(video: ^Video, pixels: [][4]u8) -> bool {
  if _, error := os.write(video.input, slice.to_bytes(pixels)); error != nil {
    log.errorf("ffmpeg stopped: %v", error)
    return false
  }
  return true
}

video_finish :: proc(video: ^Video) -> bool {
  os.close(video.input)
  result, error := os.process_wait(video.process)
  if error != nil || result.exit_code != 0 {
    log.errorf("ffmpeg failed: %v %v", result, error)
    return false
  }
  return true
}

wave_save :: proc(path: string, samples: [][2]f32, rate: int) -> bool {
  Header :: struct #packed {
    riff:        [4]u8,
    size:        u32,
    wave:        [4]u8,
    format_name: [4]u8,
    format_size: u32,
    format:      u16,
    channels:    u16,
    rate:        u32,
    byte_rate:   u32,
    block_align: u16,
    bits:        u16,
    data_name:   [4]u8,
    data_size:   u32,
  }
  data := slice.to_bytes(samples)
  header := Header {
    riff        = {'R', 'I', 'F', 'F'},
    size        = 36 + u32(len(data)),
    wave        = {'W', 'A', 'V', 'E'},
    format_name = {'f', 'm', 't', ' '},
    format_size = 16,
    format      = 3,
    channels    = 2,
    rate        = u32(rate),
    byte_rate   = u32(rate) * 8,
    block_align = 8,
    bits        = 32,
    data_name   = {'d', 'a', 't', 'a'},
    data_size   = u32(len(data)),
  }
  bytes := make([]u8, size_of(Header) + len(data))
  defer delete(bytes)
  copy(bytes, mem.ptr_to_bytes(&header))
  copy(bytes[size_of(Header):], data)
  if error := os.write_entire_file(path, bytes); error != nil {
    log.errorf("Cannot write %s: %v", path, error)
    return false
  }
  return true
}

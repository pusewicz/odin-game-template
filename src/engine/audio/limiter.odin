package audio

LIMITER_CEILING :: 0.9
@(private = "file")
LIMITER_RELEASE :: 1.0 / (0.2 * SAMPLE_RATE)

@(private)
limit :: proc "contextless" (gain: ^f32, output: [][2]f32) {
  for &frame in output {
    gain^ += (1 - gain^) * LIMITER_RELEASE
    peak := max(abs(frame.x), abs(frame.y))
    if peak * gain^ > LIMITER_CEILING {
      gain^ = LIMITER_CEILING / peak
    }
    frame *= gain^
  }
}

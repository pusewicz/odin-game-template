# frozen_string_literal: true

require "zlib"

# GAME: draw your own atlas, sounds and icon, then delete this script. Keep the letters and the solid square.
DIRECTORY = __dir__
ATLAS_SIZE = [160, 72].freeze
SQUARE_SIZE = 16
SOLID_CORNER = [98, 18].freeze
SOLID_SIZE = 4
GLYPH_SIZE = [6, 8].freeze
GLYPH_COLUMNS = 16
ICON_SIZE = 1024
ICON_RADIUS = 200
ICON_SQUARE = (312..711)
CLEAR = [0, 0, 0, 0].freeze
WHITE = [255, 255, 255, 255].freeze
DARK = [23, 28, 48, 255].freeze
ACCENT = [255, 204, 77, 255].freeze
SAMPLE_RATE = 48_000
BEEP_SECONDS = 0.12
BEEP_FREQUENCY = 660

GLYPHS = %w[
  0000000000 00005F0000 0007000700 147F147F14 242A7F2A12 2313086462 3649562050 0008070300
  001C224100 0041221C00 2A1C7F1C2A 08083E0808 0080703000 0808080808 0000606000 2010080402
  3E5149453E 00427F4000 7249494946 2141494D33 1814127F10 2745454539 3C4A494931 4121110907
  3649494936 464949291E 0000140000 0040340000 0008142241 1414141414 0041221408 0201590906
  3E415D594E 7C1211127C 7F49494936 3E41414122 7F4141413E 7F49494941 7F09090901 3E41415173
  7F0808087F 00417F4100 2040413F01 7F08142241 7F40404040 7F021C027F 7F0408107F 3E4141413E
  7F09090906 3E4151215E 7F09192946 2649494932 03017F0103 3F4040403F 1F2040201F 3F4038403F
  6314081463 0304780403 6159494D43 007F414141 0204081020 004141417F 0402010204 4040404040
  0003070800 2054547840 7F28444438 3844444428 384444287F 3854545418 00087E0902 18A4A49C78
  7F08040478 00447D4000 2040403D00 7F10284400 00417F4000 7C04780478 7C08040478 3844444438
  FC18242418 18242418FC 7C08040408 4854545424 04043F4424 3C4040207C 1C2040201C 3C4030403C
  4428102844 4C9090907C 4464544C44 0008364100 0000770000 0041360800 0201020402
  2055547940 3845444538 3C4140217C 7815141578 3C4342433C 3E4140413E 7E01494A34 2214081422
  1C2222221C 3E2222223E 302C222C30
].freeze

def write_png(name, width, height, pixels)
  chunk = ->(type, data) { [data.bytesize, type, data, Zlib.crc32(type + data)].pack("Na4a*N") }
  rows = pixels.each_slice(width).map { |row| "\0".b + row.flatten.pack("C*") }.join
  File.binwrite("#{DIRECTORY}/#{name}", [
    "\x89PNG\r\n\x1A\n".b,
    chunk.call("IHDR", [width, height, 8, 6, 0, 0, 0].pack("NNC5")),
    chunk.call("IDAT", Zlib.deflate(rows, 9)),
    chunk.call("IEND", "")
  ].join)
end

def fill(pixels, corner, size)
  size.times { |y| size.times { |x| pixels[(corner[1] + y) * ATLAS_SIZE[0] + corner[0] + x] = WHITE } }
end

def draw_atlas
  pixels = Array.new(ATLAS_SIZE[0] * ATLAS_SIZE[1]) { CLEAR }
  fill(pixels, [0, 0], SQUARE_SIZE)
  fill(pixels, SOLID_CORNER, SOLID_SIZE)
  GLYPHS.each_with_index do |columns, index|
    left = index % GLYPH_COLUMNS * GLYPH_SIZE[0]
    top = SQUARE_SIZE + index / GLYPH_COLUMNS * GLYPH_SIZE[1]
    [columns].pack("H*").bytes.each_with_index do |bits, x|
      GLYPH_SIZE[1].times { |y| pixels[(top + y) * ATLAS_SIZE[0] + left + x] = WHITE if bits[y] == 1 }
    end
  end
  write_png("atlas.png", *ATLAS_SIZE, pixels)
end

def draw_icon
  inner = ICON_RADIUS..(ICON_SIZE - 1 - ICON_RADIUS)
  pixels = Array.new(ICON_SIZE * ICON_SIZE) do |index|
    y, x = index.divmod(ICON_SIZE)
    next CLEAR if Math.hypot(x - x.clamp(inner), y - y.clamp(inner)) > ICON_RADIUS

    ICON_SQUARE.cover?(x) && ICON_SQUARE.cover?(y) ? ACCENT : DARK
  end
  write_png("icon.png", ICON_SIZE, ICON_SIZE, pixels)
end

def make_beep
  samples = Array.new((BEEP_SECONDS * SAMPLE_RATE).round) do |index|
    time = index.to_f / SAMPLE_RATE
    level = [time / 0.004, 1.0].min * (1.0 - time / BEEP_SECONDS)**2
    (0.4 * level * Math.sin(2 * Math::PI * BEEP_FREQUENCY * time) * 32_767).round
  end
  data = samples.pack("s<*")
  header = ["RIFF", 36 + data.bytesize, "WAVEfmt ", 16, 1, 1, SAMPLE_RATE, SAMPLE_RATE * 2, 2, 16, "data", data.bytesize]
  File.binwrite("#{DIRECTORY}/sounds/beep.wav", header.pack("a4Va8VvvVVvva4V") + data)
end

draw_atlas
draw_icon
make_beep

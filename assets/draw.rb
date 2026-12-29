# frozen_string_literal: true

require "zlib"
require_relative "truetype"

# GAME: draw your own atlas, sounds and icon, then delete this script. Keep the letters and the solid square.
DIRECTORY = __dir__
ATLAS_SIZE = [256, 148].freeze
SQUARE_SIZE = 16
SOLID_CORNER = [250, 2].freeze
SOLID_SIZE = 4
FONT = "#{DIRECTORY}/fonts/monogram-extended.ttf".freeze
FONT_PIXELS = 16
GLYPH_SIZE = [8, 12].freeze
GLYPH_OVERHANG = 1
GLYPH_BASELINE = 10
GLYPH_COLUMNS = 32
SOFT_HYPHEN = 0xad
LETTERS = [*0x20..0x7e, *0xa0..0x17e, *"‘’‚“”„–—…•€←↑→↓○□△".codepoints].freeze
SHAPES = {
  "×" => %w[..... #...# .#.#. ..#.. .#.#. #...# .....],
  "○" => %w[.###. #...# #...# #...# #...# #...# .###.],
  "□" => %w[..... ##### #...# #...# #...# ##### .....],
  "△" => %w[..... ..#.. ..#.. .#.#. .#.#. ##### .....]
}.freeze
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
  size.times { |y| size.times { |x| pixels[((corner[1] + y) * ATLAS_SIZE[0]) + corner[0] + x] = WHITE } }
end

def letter_pixels(font, letter)
  shape = SHAPES[[letter].pack("U")]
  if shape
    top = GLYPH_BASELINE - shape.size
    return shape.each_with_index.flat_map { |row, y| row.each_char.with_index.filter_map { |mark, x| [GLYPH_OVERHANG + x, top + y] if mark == "#" } }
  end
  letter = "-".ord if letter == SOFT_HYPHEN
  abort "The font has no letter #{[letter].pack("U")}" unless font.letter?(letter)
  font.pixels(letter, FONT_PIXELS).map { |x, y| [GLYPH_OVERHANG + x, GLYPH_BASELINE - 1 - y] }
end

def draw_atlas
  pixels = Array.new(ATLAS_SIZE[0] * ATLAS_SIZE[1]) { CLEAR }
  fill(pixels, [0, 0], SQUARE_SIZE)
  fill(pixels, SOLID_CORNER, SOLID_SIZE)
  font = TrueType.new(FONT)
  LETTERS.each_with_index do |letter, index|
    left = index % GLYPH_COLUMNS * GLYPH_SIZE[0]
    top = SQUARE_SIZE + (index / GLYPH_COLUMNS * GLYPH_SIZE[1])
    letter_pixels(font, letter).each do |x, y|
      abort "The letter #{[letter].pack("U")} is larger than its place" unless x.between?(0, GLYPH_SIZE[0] - 1) && y.between?(0, GLYPH_SIZE[1] - 1)

      pixels[((top + y) * ATLAS_SIZE[0]) + left + x] = WHITE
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
    level = [time / 0.004, 1.0].min * ((1.0 - (time / BEEP_SECONDS))**2)
    (0.4 * level * Math.sin(2 * Math::PI * BEEP_FREQUENCY * time) * 32_767).round
  end
  data = samples.pack("s<*")
  header = ["RIFF", 36 + data.bytesize, "WAVEfmt ", 16, 1, 1, SAMPLE_RATE, SAMPLE_RATE * 2, 2, 16, "data", data.bytesize]
  File.binwrite("#{DIRECTORY}/sounds/beep.wav", header.pack("a4Va8VvvVVvva4V") + data)
end

draw_atlas
draw_icon
make_beep

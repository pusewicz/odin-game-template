# frozen_string_literal: true

class TrueType
  ON_CURVE = 0x01
  SHORT_X = 0x02
  SHORT_Y = 0x04
  REPEAT = 0x08
  SAME_X = 0x10
  SAME_Y = 0x20
  WORD_OFFSETS = 0x01
  OFFSETS_ARE_XY = 0x02
  SCALES = 0x08 | 0x40 | 0x80
  MORE_PARTS = 0x20

  def initialize(path)
    @data = File.binread(path)
    count = @data.unpack1("n", offset: 4)
    @tables = Array.new(count) { |index| @data.unpack("a4x4N", offset: 12 + (index * 16)) }.to_h
    @glyph_starts = read_glyph_starts
    @letters = read_letters
  end

  def units
    @data.unpack1("n", offset: @tables.fetch("head") + 18)
  end

  def letter?(letter)
    @letters.key?(letter)
  end

  def pixels(letter, pixels_per_em)
    unit = units.fdiv(pixels_per_em)
    contours = outline(@letters.fetch(letter)).map { |points| points.map { |x, y| [whole(x / unit, letter), whole(y / unit, letter)] } }
    points = contours.flatten(1)
    return [] if points.empty?

    rows = Range.new(*points.map(&:last).minmax, true)
    columns = Range.new(*points.map(&:first).minmax, true)
    columns.to_a.product(rows.to_a).select { |x, y| contours.sum { |contour| winding(contour, [x + 0.5, y + 0.5]) }.nonzero? }
  end

  private

  def whole(value, letter)
    raise "The letter #{[letter].pack("U")} does not fit the pixels at this size" unless (value % 1).zero?

    value.to_i
  end

  def winding(contour, point)
    x, y = point
    contour.each_with_index.sum do |(right, bottom), index|
      left, top = contour[index - 1]
      raise "The outline has a line that is not straight up or across" unless left == right || top == bottom
      next 0 unless left == right && left > x && y.between?(*[top, bottom].minmax)

      top < bottom ? 1 : -1
    end
  end

  def read_glyph_starts
    count = @data.unpack1("n", offset: @tables.fetch("maxp") + 4) + 1
    long = @data.unpack1("n", offset: @tables.fetch("head") + 50) == 1
    return @data.unpack("N#{count}", offset: @tables.fetch("loca")) if long

    @data.unpack("n#{count}", offset: @tables.fetch("loca")).map { |half| half * 2 }
  end

  def read_letters
    start = @tables.fetch("cmap")
    count = @data.unpack1("n", offset: start + 2)
    places = Array.new(count) { |index| @data.unpack("nnN", offset: start + 4 + (index * 8)) }
    _, _, place = places.find { |platform, _, offset| [0, 3].include?(platform) && @data.unpack1("n", offset: start + offset) == 4 }
    raise "The font has no Unicode table of format 4" unless place

    read_segments(start + place)
  end

  def read_segments(start)
    size = @data.unpack1("n", offset: start + 6)
    lasts, firsts, deltas, offsets = [14, 16 + size, 16 + (size * 2), 16 + (size * 3)].map do |place|
      @data.unpack("n#{size / 2}", offset: start + place)
    end
    firsts.each_index.with_object({}) do |segment, letters|
      (firsts[segment]..lasts[segment]).each do |letter|
        place = start + 16 + (size * 3) + (segment * 2) + offsets[segment] + ((letter - firsts[segment]) * 2)
        glyph = offsets[segment].zero? ? letter : @data.unpack1("n", offset: place)
        next if glyph.zero?

        glyph = (glyph + deltas[segment]) & 0xffff
        letters[letter] = glyph unless glyph.zero?
      end
    end
  end

  def outline(glyph)
    return [] if @glyph_starts[glyph] == @glyph_starts[glyph + 1]

    start = @tables.fetch("glyf") + @glyph_starts[glyph]
    contours = @data.unpack1("s>", offset: start)
    contours.negative? ? combined_outline(start + 10) : simple_outline(start + 10, contours)
  end

  def combined_outline(place)
    contours = []
    loop do
      flags, glyph = @data.unpack("nn", offset: place)
      raise "The font has a letter with a scaled part" unless flags.anybits?(OFFSETS_ARE_XY) && flags.nobits?(SCALES)

      words = flags.anybits?(WORD_OFFSETS)
      right, up = @data.unpack(words ? "s>2" : "c2", offset: place + 4)
      contours += outline(glyph).map { |points| points.map { |x, y| [x + right, y + up] } }
      place += words ? 8 : 6
      return contours if flags.nobits?(MORE_PARTS)
    end
  end

  def simple_outline(place, contours)
    ends = @data.unpack("n#{contours}", offset: place)
    place += contours * 2
    place += 2 + @data.unpack1("n", offset: place)
    flags, place = read_flags(place, ends.last + 1)
    raise "The font has a curve, so it is not a pixel font" unless flags.all? { |flag| flag.anybits?(ON_CURVE) }

    xs, place = read_coordinates(place, flags, SHORT_X, SAME_X)
    ys, = read_coordinates(place, flags, SHORT_Y, SAME_Y)
    points = xs.zip(ys)
    [-1, *ends].each_cons(2).map { |before, last| points[(before + 1)..last] }
  end

  def read_flags(place, count)
    flags = []
    while flags.size < count
      flag = @data.getbyte(place)
      place += 1
      flags << flag
      next if flag.nobits?(REPEAT)

      flags.concat([flag] * @data.getbyte(place))
      place += 1
    end
    [flags, place]
  end

  def read_coordinates(place, flags, short, same)
    value = 0
    values = flags.map do |flag|
      if flag.anybits?(short)
        value += flag.anybits?(same) ? @data.getbyte(place) : -@data.getbyte(place)
        place += 1
      elsif flag.nobits?(same)
        value += @data.unpack1("s>", offset: place)
        place += 2
      end
      value
    end
    [values, place]
  end
end

# frozen_string_literal: true

MARKED_SOURCES = FileList["game.rb", "{src,assets}/**/*.{odin,slang,c,rb}"]
GAME_MARK = %r{\A\s*(?://|#)\s*GAME:\s*(.*)}

namespace :game do
  desc "List the parts that a new game still has to replace, marked with GAME:"
  task :todo do
    marks = MARKED_SOURCES.flat_map do |path|
      File.readlines(path, encoding: "UTF-8", chomp: true).each_with_index.filter_map do |text, index|
        "#{path}:#{index + 1}: #{text[GAME_MARK, 1]}" if text.match?(GAME_MARK)
      end
    end
    puts marks, "#{marks.size} parts to replace. Remove the comment when a part is done"
  end
end

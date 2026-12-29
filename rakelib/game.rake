# frozen_string_literal: true

MARKED_SOURCES = FileList["game.rb", "{src,assets}/**/*.{odin,slang,c,rb}"]
GAME_MARK = %r{\A\s*(?://|#)\s*GAME:\s*(.*)}

EXAMPLE_NAMES = { id: "game", name: "Game", window_title: "Game", bundle_id: "com.example.game" }.freeze
EXAMPLE_TITLE = "# Odin Game Template"

def template_itself?
  git_output("config", "--get", "remote.origin.url").delete_suffix(".git").end_with?("/#{TEMPLATE_REPOSITORY}", ":#{TEMPLATE_REPOSITORY}")
end

def tool_gaps
  missing = [SLANG_DIR, sdl_directory(HOST_PLATFORM)].reject { |path| Dir.exist?(path) }
  missing << libraries_directory(HOST_PLATFORM) unless miniaudio_current?(HOST_PLATFORM)
  gaps = []
  gaps << "Run `rake setup`: #{missing.join(", ")} is missing or old" if missing.any?
  gaps << "Run `rake hooks:install`: the commit hook is not active" if git_output("config", "--get", "core.hooksPath") != HOOKS_PATH
  gaps
end

def game_gaps
  remotes = git_lines("remote")
  names = EXAMPLE_NAMES.select { |key, value| GAME.fetch(key) == value }.keys
  gaps = []
  gaps << "Add the template: git remote add template #{TEMPLATE_URL}" unless remotes.include?("template")
  gaps << "Add the repository of the game: git remote add origin <address>" unless remotes.include?("origin")
  gaps << "Replace the example names in game.rb: #{names.join(", ")}" if names.any?
  gaps << "Write a new README.md for the game" if File.foreach("README.md").first.to_s.chomp == EXAMPLE_TITLE
  gaps
end

namespace :game do
  desc "Fail if a step of the first setup of a new game is missing"
  task :check do
    gaps = tool_gaps
    if template_itself?
      puts "The remote `origin` is the template. For a new game, run `git remote rename origin template` first"
    else
      gaps += game_gaps
    end
    abort "The setup is not complete:\n  #{gaps.join("\n  ")}" if gaps.any?
    puts "The setup is complete"
  end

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

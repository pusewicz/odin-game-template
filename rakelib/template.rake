# frozen_string_literal: true

TEMPLATE_REPOSITORY = "pusewicz/odin-game-template"
TEMPLATE_URL = "https://github.com/#{TEMPLATE_REPOSITORY}.git".freeze
TEMPLATE_BRANCH = "template/main"
GAME_OWNED_PATHS = %w[game.rb README.md assets references src/game src/view src/passes src/shared/picture.odin].freeze

def git_lines(*arguments)
  output, status = Open3.capture2("git", *arguments)
  abort "git #{arguments.join(" ")} failed" unless status.success?
  output.lines(chomp: true)
end

def fetch_template
  unless git_lines("remote").include?("template")
    abort "Add the template first: git remote add template #{TEMPLATE_URL}"
  end
  sh "git", "fetch", "template"
  common = system("git", "merge-base", "HEAD", TEMPLATE_BRANCH, out: File::NULL)
  abort "This repository has no common history with the template. The README tells how to start a game" unless common
end

def keep_game_paths
  paths = GAME_OWNED_PATHS.select { |path| git_lines("ls-tree", "HEAD", "--", path).any? }
  sh "git", "reset", "--quiet", "HEAD", "--", *paths
  sh "git", "restore", "--", *paths
  sh "git", "clean", "--force", "-d", "--quiet", "--", *paths
end

namespace :template do
  desc "Show the commits that the template has and this game does not, and the template files that this game changed"
  task :check do
    fetch_template
    commits = git_lines("log", "--oneline", "HEAD..#{TEMPLATE_BRANCH}")
    excluded = GAME_OWNED_PATHS.map { |path| ":(exclude)#{path}" }
    changed = git_lines("diff", "--name-status", "#{TEMPLATE_BRANCH}...HEAD", "--", ".", *excluded)
    puts "New commits in the template: #{commits.size}", commits
    puts "Template files that this game changed: #{changed.size}", changed
  end

  desc "Merge the newest template, keep #{GAME_OWNED_PATHS.join(", ")}, and run the tests"
  task :update do
    abort "Commit your changes first" if git_lines("status", "--porcelain").any?

    fetch_template
    if git_lines("rev-list", "HEAD..#{TEMPLATE_BRANCH}").empty?
      puts "The game has the newest template"
      next
    end
    system "git", "merge", "--no-ff", "--no-commit", TEMPLATE_BRANCH
    abort "git did not start the merge" unless File.exist?(git_lines("rev-parse", "--git-path", "MERGE_HEAD").first)

    keep_game_paths
    conflicts = git_lines("diff", "--name-only", "--diff-filter=U")
    if conflicts.any?
      abort "Correct these files, then run `git add`, `git commit` and `rake test`:\n  #{conflicts.join("\n  ")}"
    end
    sh "git", "commit", "--no-edit"
    sh "rake", "test"
  end
end

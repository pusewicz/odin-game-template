# frozen_string_literal: true

HOOKS_PATH = ".githooks"

def git_output(*arguments)
  output, status = Open3.capture2("git", *arguments)
  status.success? ? output.strip : ""
end

namespace :commit do
  task check: %w[lint:format lint:layers]
end

namespace :hooks do
  desc "Use #{HOOKS_PATH} for the commits of this repository"
  task :install do
    abort "This folder is not a Git repository. The README tells how to start a game" if git_output("rev-parse", "--git-dir").empty?

    current = git_output("config", "--get", "core.hooksPath")
    next if current == HOOKS_PATH

    unless current.empty?
      abort "core.hooksPath is already #{current}. To use the hooks of this repository, run `git config --local core.hooksPath #{HOOKS_PATH}`"
    end

    own = FileList["#{git_output("rev-parse", "--git-common-dir")}/hooks/*"].exclude(/\.sample$/)
    abort "This repository already has hooks: #{own.join(", ")}. Move them to #{HOOKS_PATH} first" if own.any?

    sh "git", "config", "--local", "core.hooksPath", HOOKS_PATH
  end
end

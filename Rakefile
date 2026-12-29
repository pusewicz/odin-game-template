# frozen_string_literal: true

require "cgi"
require "erb"
require "open3"
require "rake/clean"
require "rbconfig"
require_relative "game"

Encoding.default_external = Encoding::UTF_8

HOST_OS = case RbConfig::CONFIG["host_os"]
          when /darwin/ then :macos
          when /linux/ then :linux
          when /mingw|mswin/ then :windows
          else abort "This system is not supported"
          end
HOST_CPU = RbConfig::CONFIG["host_cpu"].match?(/arm64|aarch64/) ? "aarch64" : "x86_64"
HOST_PLATFORM = ENV.fetch("HOST_PLATFORM", "#{HOST_OS}-#{HOST_CPU}").freeze

def platform_system(platform)
  platform[/\A[a-z]+/].to_sym
end

BUILD_DIR = "build"
HOST_BUILD_DIR = "#{BUILD_DIR}/#{HOST_PLATFORM}".freeze
TOOLS_DIR = ".tools"
HOST_PACKAGE = "src/host"
MODULE_PACKAGE = "src/module"
GAME_INFO = "#{BUILD_DIR}/game_info/game_info.odin".freeze
ODIN_SOURCES = FileList["src/**/*.odin", "tools/**/*.odin", "doctor/**/*.odin"]

CLOBBER.include(BUILD_DIR)

task default: %i[lint test build]

desc "The gate: everything that must pass before work is done"
task :check do
  %w[doctor lint lint:ruby test test:asan test:tsan build reference:check].each do |name|
    puts "== #{name}"
    Rake::Task[name].invoke
  end
  puts "== all checks passed"
end

desc "Install the pinned tools and libraries in #{TOOLS_DIR}"
task setup: %w[slang:install sdl:install miniaudio:install hooks:install]

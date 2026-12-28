# frozen_string_literal: true

LAYERS = {
  "shared" => %w[shared],
  "game" => %w[game shared],
  "view" => %w[view game shared],
  "module" => %w[module view game shared]
}.freeze
LAYERS_WITH_ASSETS = %w[view module].freeze
LAYER_CORE_PACKAGES = %w[
  container/ fmt hash log math math/bits math/ease math/linalg math/noise mem simd slice sort strconv strings unicode unicode/utf8
].freeze
LAYER_TARGET = "-target:freestanding_arm64"
EMPTY_VENDOR_DIR = "#{BUILD_DIR}/no_vendor".freeze
CHECK_TARGETS = %w[darwin_arm64 linux_amd64 windows_amd64].freeze
CHECK_LIBRARIES_DIR = "#{BUILD_DIR}/check_libraries".freeze
CHECK_FLAGS = [*ENGINE_FLAGS, "-collection:libraries=#{CHECK_LIBRARIES_DIR}", *MATH_FLAGS].freeze
FORBIDDEN_IMPORTS = {
  "game" => %w[engine:platform ../engine/platform ../view vendor:sdl3 core:os core:time core:math/rand core:sync],
  "view" => %w[engine:renderer ../engine/renderer ../passes ../module vendor:sdl3 vendor:miniaudio libraries:miniaudio core:os
               core:thread],
  "shared" => %w[engine:audio ../game vendor:sdl3 core:sys/posix core:dynlib]
}.freeze

def layer_flags(layer, source = "src")
  mkdir_p EMPTY_VENDOR_DIR, verbose: false
  roots = LAYERS.fetch(layer).map { |name| "#{source}/#{name}" }
  roots << "#{File.dirname(source)}/assets" if LAYERS_WITH_ASSETS.include?(layer)
  ["-collection:vendor=#{EMPTY_VENDOR_DIR}", *roots.map { |root| "-sandbox-root:#{root}" }]
end

def forbidden_core_imports(graph, source)
  own = Regexp.escape(File.realpath(source))
  graph.scan(%r{^\s*"#{own}/(\w+)" -> "[^"]*/core/([\w/]+)";}).reject do |_, package|
    LAYER_CORE_PACKAGES.any? { |allowed| allowed.end_with?("/") ? package.start_with?(allowed) : package == allowed }
  end
end

def layer_errors(layer, source = "src")
  output, status = Open3.capture2e("odin", "check", "#{source}/#{layer}", "-no-entry-point", "-show-import-graph",
                                   LAYER_TARGET, *layer_flags(layer, source), *VET_FLAGS)
  return output unless status.success?

  forbidden_core_imports(output, source).map { |from, to| "src/#{from} must not import core:#{to}\n" }.join
end

PROJECT_IMPORTS = {
  "src/engine/renderer" => [],
  "src/passes" => %w[../shared engine:renderer]
}.freeze
PROJECT_IMPORT = %r{^\s*import\s+(?:\w+\s+)?"((?:\.|engine:|libraries:)[^"]*)"}

def forbidden_project_imports(folder, source)
  source.scan(PROJECT_IMPORT).flatten.reject { |path| PROJECT_IMPORTS.fetch(folder).include?(path) }
end

MUTABLE_GLOBAL = /^((?:@(?:\([^)]*\)|\w+)\s*)*)(\w+(?:\s*,\s*\w+)*)\s*:(?![^=\n]*:)/

def mutable_globals(source = "src")
  FileList["#{source}/{#{LAYERS.keys.join(",")}}/*.odin"].flat_map do |path|
    File.read(path).scan(MUTABLE_GLOBAL).filter_map do |attributes, name|
      "#{path}: #{name}\n" unless attributes.include?("rodata")
    end
  end
end

def unformatted_sources
  ODIN_SOURCES.reject do |path|
    formatted, status = Open3.capture2("odinfmt", path)
    abort "odinfmt failed for #{path}" unless status.success?
    formatted.chomp == File.read(path).chomp
  end
end

desc "Run all static checks"
task lint: %w[lint:format lint:layers lint:targets lint:linker]

namespace :lint do
  task :format do
    unformatted = unformatted_sources
    abort "Run `rake fmt`. Not formatted:\n  #{unformatted.join("\n  ")}" if unformatted.any?
  end

  desc "Fail if game, view or shared import the engine or the system, or if the renderer base imports the game"
  task :layers do
    LAYERS.each_key do |layer|
      errors = layer_errors(layer)
      abort "src/#{layer} breaks the layers:\n#{errors}" unless errors.empty?
    end
    PROJECT_IMPORTS.each_key do |folder|
      FileList["#{folder}/*.odin"].each do |path|
        imports = forbidden_project_imports(folder, File.read(path))
        abort "#{path} must not import #{imports.join(", ")}" if imports.any?
      end
    end
    globals = mutable_globals
    abort "The host and the library have separate copies of these globals. Put them in a state:\n#{globals.join}" if globals.any?
  end

  task :check_libraries do
    copy_miniaudio_bindings "#{CHECK_LIBRARIES_DIR}/miniaudio"
    MINIAUDIO_LIBRARIES.each_value do |library|
      path = "#{CHECK_LIBRARIES_DIR}/miniaudio/#{library}"
      mkdir_p File.dirname(path), verbose: false
      touch path, verbose: false
    end
  end

  desc "Build with the system linker, so that LINKER=default stays usable"
  task linker: %i[generated] do
    build_host :debug, output: "#{HOST_BUILD_DIR}/system_linker/#{GAME.fetch(:id)}", linker: "default"
  end

  task targets: %i[generated check_libraries] do
    CHECK_TARGETS.each do |target|
      sh "odin", "check", HOST_PACKAGE, "-target:#{target}", *CHECK_FLAGS, *VET_FLAGS
    end
    sh "odin", "check", HOST_PACKAGE, "-define:HOT_RELOAD=true", *CHECK_FLAGS, *VET_FLAGS
    FileList["tools/*/*.odin"].pathmap("%d").uniq.each do |tool|
      sh "odin", "check", tool, *CHECK_FLAGS, *VET_FLAGS
    end
  end
end

desc "Format the Odin sources"
task :fmt do
  ODIN_SOURCES.each { |path| sh "odinfmt", "-w", path, verbose: false }
end

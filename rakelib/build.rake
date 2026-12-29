# frozen_string_literal: true

MACOS_MINIMUM_VERSION = "14.0"
HOST_FLAGS = HOST_OS == :macos ? ["-minimum-os-version:#{MACOS_MINIMUM_VERSION}"] : []
VET_FLAGS = %w[-vet -strict-style -disallow-do -warnings-as-errors].freeze
MATH_FLAGS = %w[-define:ODIN_MATH_PURE=true].freeze
ENGINE_FLAGS = %w[-collection:engine=src/engine].freeze
LINKER = ENV.fetch("LINKER", "mold")
LINKER_CHOICES = %w[mold default].freeze
MOLD_INSTALL = { macos: "brew install mold", linux: "apt-get install mold" }.fetch(HOST_OS)
CONFIG_FLAGS = {
  debug: %w[-debug -o:minimal],
  release: %w[-o:speed -source-code-locations:filename]
}.freeze
SANITIZER_FLAGS = { address: %w[-debug -sanitize:address], thread: %w[-debug -sanitize:thread] }.freeze
LEAK_FLAGS = %w[-define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true].freeze
LIBRARY_EXTENSION = { macos: ".dylib", linux: ".so" }.fetch(HOST_OS)
MODULE_LIBRARY = "#{HOST_BUILD_DIR}/debug/module#{LIBRARY_EXTENSION}".freeze
MODULE_INPUTS = %w[src/module src/game src/view src/shared assets].freeze
SYSTEM_LIBRARY_PATHS = %w[/usr/lib/ /System/].freeze
WATCH_INTERVAL_SECONDS = 0.25

def check_linker
  abort "LINKER must be #{LINKER_CHOICES.join(" or ")}" unless LINKER_CHOICES.include?(LINKER)
  return if LINKER == "default" || system("mold", "--version", out: File::NULL)

  abort "The linker mold is missing. Install it with `#{MOLD_INSTALL}`, or use the system linker with `LINKER=default rake ...`"
end

def link_flags(*arguments, linker: LINKER)
  check_linker
  flags = []
  if linker == "mold"
    HOST_OS == :macos ? arguments.unshift("-fuse-ld=mold") : flags << "-linker:mold"
  end
  flags << "-extra-linker-flags:#{arguments.join(" ")}" if arguments.any?
  flags
end

def engine_flags(platform)
  [*ENGINE_FLAGS, "-collection:libraries=#{libraries_directory(platform)}", *MATH_FLAGS]
end

def engine_link_arguments
  abort "miniaudio is missing or old. Run `rake miniaudio:install`" unless miniaudio_current?(HOST_PLATFORM)
  sdl_link_arguments
end

def host_binary(config)
  "#{HOST_BUILD_DIR}/#{config}/#{GAME.fetch(:id)}"
end

def check_linked_libraries(binary)
  output, status = Open3.capture2("otool", "-L", binary)
  abort "otool failed for #{binary}" unless status.success?
  libraries = output.scan(/^\t(.+) \(compatibility/).flatten
  abort "otool shows no libraries of #{binary}" if libraries.empty?
  outside = libraries.reject { |path| path.start_with?(*SYSTEM_LIBRARY_PATHS) }
  abort "#{binary} uses libraries that other computers do not have:\n  #{outside.join("\n  ")}" if outside.any?
end

def build_host(config, *flags, output: host_binary(config), linker: LINKER)
  mkdir_p File.dirname(output), verbose: false
  sh "odin", "build", HOST_PACKAGE, "-out:#{output}", *flags, *CONFIG_FLAGS.fetch(config),
     *engine_flags(HOST_PLATFORM), *VET_FLAGS, *HOST_FLAGS, *link_flags(*engine_link_arguments, linker:)
  check_linked_libraries output if HOST_OS == :macos
end

def build_module
  staged = "#{HOST_BUILD_DIR}/debug/staged/module#{LIBRARY_EXTENSION}"
  mkdir_p File.dirname(staged), verbose: false
  sh "odin", "build", MODULE_PACKAGE, "-build-mode:dll", "-out:#{staged}", *CONFIG_FLAGS.fetch(:debug),
     *layer_flags("module"), *MATH_FLAGS, *VET_FLAGS, *HOST_FLAGS, *link_flags
  mv staged, MODULE_LIBRARY, verbose: false
end

def module_stamp
  FileList[*MODULE_INPUTS.map { |directory| "#{directory}/**/*" }].to_h { |path| [path, File.mtime(path)] }
rescue Errno::ENOENT
  {}
end

def run_with_hot_reload(*command)
  stamp = module_stamp
  pid = Process.spawn(*command)
  until Process.wait(pid, Process::WNOHANG)
    sleep WATCH_INTERVAL_SECONDS
    current = module_stamp
    next if current == stamp

    stamp = current
    begin
      build_module
    rescue RuntimeError => error
      warn error.message
    end
  end
  abort "The game failed: #{$?}" unless $?.success?
rescue Interrupt
  Process.wait(pid)
end

def game_commit
  ENV.fetch("GAME_COMMIT") do
    commit, _, status = Open3.capture3("git", "describe", "--always", "--dirty", "--abbrev=10", "--exclude=*")
    status.success? ? commit.strip : "none"
  end
end

task :game_info do
  constants = GAME.merge(commit: game_commit).map { |key, value| "#{key.upcase} :: #{value.dump}" }
  text = "package game_info\n\n#{constants.join("\n")}\n"
  next if File.exist?(GAME_INFO) && File.read(GAME_INFO) == text

  mkdir_p File.dirname(GAME_INFO), verbose: false
  File.write(GAME_INFO, text)
end

task generated: %i[game_info shaders]

desc "Build the debug binary and the hot-reload library"
task build: "build:debug"

namespace :build do
  desc "Build only the hot-reload library; a running debug binary loads it"
  task :module do
    build_module
  end

  task debug: %i[generated module] do
    build_host :debug, "-define:HOT_RELOAD=true"
  end

  desc "Build the release binary"
  task release: :generated do
    build_host :release
  end
end

desc "Run the debug binary, and reload the game, the view and the assets when they change"
task run: "build:debug" do
  run_with_hot_reload host_binary(:debug)
end

namespace :run do
  desc "Build and run the release binary"
  task release: "build:release" do
    sh host_binary(:release)
  end
end

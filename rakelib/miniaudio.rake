# frozen_string_literal: true

MINIAUDIO_VERSION = "0.11.26"
MINIAUDIO_CHECKSUM = "838ba55a21c9142adf7b76bdc4351e5cd8b7ae128f46b25ec25f94ae9969c600"
MINIAUDIO_URL = "https://github.com/mackron/miniaudio/archive/refs/tags/#{MINIAUDIO_VERSION}.tar.gz".freeze
MINIAUDIO_SOURCE_DIR = "#{TOOLS_DIR}/miniaudio-#{MINIAUDIO_VERSION}-source".freeze
MINIAUDIO_BUILD_FILE = "src/engine/audio/miniaudio.c"
MINIAUDIO_INPUTS = [MINIAUDIO_BUILD_FILE, "rakelib/miniaudio.rake"].freeze
MINIAUDIO_LIBRARIES = {
  macos: "lib/darwin/miniaudio.a",
  linux: "lib/miniaudio.a",
  windows: "lib/miniaudio.lib"
}.freeze
MINIAUDIO_COMPILERS = {
  macos: ["clang", "-mmacosx-version-min=#{MACOS_MINIMUM_VERSION}"],
  linux: %w[cc -fPIC],
  windows: %w[x86_64-w64-mingw32-gcc]
}.freeze
MINIAUDIO_ARCHIVERS = { macos: "ar", linux: "ar", windows: "x86_64-w64-mingw32-ar" }.freeze

def libraries_directory(platform)
  "#{TOOLS_DIR}/miniaudio-#{MINIAUDIO_VERSION}-#{platform}"
end

def miniaudio_library(platform)
  "#{libraries_directory(platform)}/miniaudio/#{MINIAUDIO_LIBRARIES.fetch(platform_system(platform))}"
end

def miniaudio_stamp(platform)
  "#{libraries_directory(platform)}/inputs.sha256"
end

def miniaudio_inputs
  MINIAUDIO_INPUTS.map { |path| Digest::SHA256.file(path).hexdigest }.join("\n")
end

def miniaudio_current?(platform)
  stamp = miniaudio_stamp(platform)
  File.exist?(miniaudio_library(platform)) && File.exist?(stamp) && File.read(stamp) == miniaudio_inputs
end

def install_miniaudio(platform, &)
  return if miniaudio_current?(platform)

  miniaudio_build_commands(platform).each(&)
  File.write(miniaudio_stamp(platform), miniaudio_inputs)
end

def copy_miniaudio_bindings(directory)
  root = `odin root`.strip
  mkdir_p directory, verbose: false
  cp FileList["#{root}/vendor/miniaudio/*.odin"], directory, verbose: false
end

def miniaudio_build_commands(platform)
  install_archive MINIAUDIO_URL, MINIAUDIO_CHECKSUM, MINIAUDIO_SOURCE_DIR, "--strip-components=1"
  library = miniaudio_library(platform)
  object = "#{BUILD_DIR}/work/miniaudio-#{platform}.o"
  copy_miniaudio_bindings "#{libraries_directory(platform)}/miniaudio"
  mkdir_p [File.dirname(library), File.dirname(object)], verbose: false
  system = platform_system(platform)
  [
    [*MINIAUDIO_COMPILERS.fetch(system), "-O2", "-ffp-contract=off", "-I", MINIAUDIO_SOURCE_DIR, "-c",
     MINIAUDIO_BUILD_FILE, "-o", object],
    [MINIAUDIO_ARCHIVERS.fetch(system), "rcs", library, object]
  ]
end

namespace :miniaudio do
  desc "Build the pinned static miniaudio #{MINIAUDIO_VERSION}"
  task :install do
    install_miniaudio(HOST_PLATFORM) { |command| sh(*command) }
  end
end

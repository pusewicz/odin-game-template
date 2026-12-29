# frozen_string_literal: true

SDL_VERSION = "3.4.22"
SDL_CHECKSUM = "60311d7eb782ba4db8dcf29c01c25e04071973a464a31dd96016dcdbe3ec9427"
SDL_URL = "https://github.com/libsdl-org/SDL/releases/download/release-#{SDL_VERSION}/SDL3-#{SDL_VERSION}.tar.gz".freeze
SDL_SOURCE_DIR = "#{TOOLS_DIR}/sdl-#{SDL_VERSION}-source".freeze
SDL_CMAKE_FLAGS = %w[
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_LIBDIR=lib -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST_LIBRARY=OFF
  -DSDL_CAMERA=OFF -DSDL_SENSOR=OFF -DSDL_RENDER=OFF
].freeze
SDL_PLATFORM_FLAGS = {
  macos: ["-DCMAKE_OSX_DEPLOYMENT_TARGET=#{MACOS_MINIMUM_VERSION}"],
  linux: [],
  windows: %w[
    -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=x86_64
    -DCMAKE_C_COMPILER=x86_64-w64-mingw32-gcc -DCMAKE_CXX_COMPILER=x86_64-w64-mingw32-g++
    -DCMAKE_RC_COMPILER=x86_64-w64-mingw32-windres
  ]
}.freeze

def sdl_directory(platform)
  "#{TOOLS_DIR}/sdl-#{SDL_VERSION}-#{platform}"
end

def sdl_source
  install_archive SDL_URL, SDL_CHECKSUM, SDL_SOURCE_DIR, "--strip-components=1"
  SDL_SOURCE_DIR
end

def sdl_build_commands(platform)
  work = "#{BUILD_DIR}/work/sdl-#{platform}"
  [
    ["cmake", "-S", sdl_source, "-B", work, "-G", "Ninja", *SDL_CMAKE_FLAGS, *SDL_PLATFORM_FLAGS.fetch(platform_system(platform))],
    ["cmake", "--build", work],
    ["cmake", "--install", work, "--prefix", sdl_directory(platform)]
  ]
end

def install_sdl(platform, &)
  return if File.directory?(sdl_directory(platform))

  sdl_build_commands(platform).each(&)
end

def sdl_system_libraries(platform)
  File.read("#{sdl_directory(platform)}/lib/pkgconfig/sdl3.pc")[/^Libs:.*?-lSDL3(.*)$/, 1].split
end

def sdl_link_arguments
  library = File.expand_path("#{sdl_directory(HOST_PLATFORM)}/lib/libSDL3.a")
  abort "#{library} is missing. Run `rake sdl:install`" unless File.exist?(library)

  library_arguments = if HOST_OS == :macos
                        ["-Wl,-force_load,#{library}", "-L#{File.dirname(library)}", "-Wl,-dead_strip",
                         "-Wl,-dead_strip_dylibs"]
                      else
                        ["-L#{File.dirname(library)}", library]
                      end
  [*library_arguments, *sdl_system_libraries(HOST_PLATFORM)]
end

namespace :sdl do
  desc "Build the pinned static SDL #{SDL_VERSION}"
  task :install do
    install_sdl(HOST_PLATFORM) { |command| sh(*command) }
  end
end

# frozen_string_literal: true

LINUX_PLATFORM = "linux-x86_64-steam"
WINDOWS_PLATFORM = "windows-x86_64"
VIRTUAL_DISPLAY = ["xvfb-run", "-a", "-s", "-screen 0 1600x900x24"].freeze
WINDOWS_WORK_DIR = "#{BUILD_DIR}/work/windows".freeze
WINDOWS_BINARY = "#{BUILD_DIR}/#{WINDOWS_PLATFORM}/release/#{GAME.fetch(:id)}.exe".freeze
WINDOWS_SYMBOLS = "#{WINDOWS_WORK_DIR}/#{GAME.fetch(:id)}.exe".freeze
WINDOWS_SYSTEM_LIBRARIES = %w[ntdll bcrypt userenv ws2_32 winmm synchronization].freeze
START_ATTEMPTS = 3
SMOKE_FAILURE = /\[ERROR|\[FATAL|panic|validation (error|warning)|VUID-/i

def container_image(system)
  "#{GAME.fetch(:id)}-#{system}"
end

def container_user(command)
  return [] if HOST_OS != :linux || command.include?("wine")

  ["--user", "#{Process.uid}:#{Process.gid}", "--env", "HOME=/tmp"]
end

def container_command(system, *command)
  ["docker", "run", "--rm", "--init", "--platform", "linux/amd64", *container_user(command), "--volume", "#{Dir.pwd}:/game",
   "--env", "GAME_COMMIT=#{game_commit}", *(["--env", "HOST_PLATFORM=#{LINUX_PLATFORM}"] if system == :linux),
   "--env", "SDL_AUDIO_DRIVER=dummy", container_image(system), *command]
end

def run_in_container(system, *command)
  sh(*container_command(system, *command))
end

def capture_in_container(system, *command)
  output = status = nil
  START_ATTEMPTS.times do
    output, status = Open3.capture2e(*container_command(system, *VIRTUAL_DISPLAY, *command))
    break unless output.include?("rosetta error") && !output.include?("GPU: ")

    warn "Rosetta stopped Wine before the game had a window. The task tries again"
  end
  [output, status]
end

def smoke_in_container(system, *command)
  puts command.join(" ")
  output, status = capture_in_container(system, *command)
  puts output
  abort "The #{system} version failed" if !status.success? || output.match?(SMOKE_FAILURE)
end

def render_template(path, output)
  version_numbers = (GAME.fetch(:version).split(".").map(&:to_i) + [0, 0, 0, 0]).first(4)
  mkdir_p File.dirname(output), verbose: false
  File.write(output, ERB.new(File.read(path)).result(binding))
end

def build_container(system, directory)
  sh "docker", "build", "--quiet", "--platform", "linux/amd64", "--tag", container_image(system), directory
end

def install_in_container(system, platform)
  install_sdl(platform) { |command| run_in_container system, *command }
  install_miniaudio(platform) { |command| run_in_container system, *command }
end

def check_windows_manifest
  manifest = File.binread("packaging/windows/game.manifest")
  count = File.binread(WINDOWS_BINARY).scan("<assembly xmlns").size
  return if count == 1 && File.binread(WINDOWS_BINARY).include?(manifest)

  abort "#{WINDOWS_BINARY} must have exactly the manifest packaging/windows/game.manifest, and it has #{count} manifests"
end

namespace :container do
  task :linux do
    build_container :linux, "packaging/linux"
    install_in_container :linux, LINUX_PLATFORM
  end

  task :windows do
    build_container :windows, "packaging/windows"
    install_in_container :windows, WINDOWS_PLATFORM
  end
end

namespace :build do
  desc "Build the Linux version for the Steam Linux Runtime 4.0; needs Docker"
  task linux: ["container:linux", :generated] do
    run_in_container :linux, "rake", "build:release"
  end

  desc "Cross-build the Windows version; needs Docker"
  task windows: ["container:windows", :generated] do
    object = "#{WINDOWS_WORK_DIR}/game.obj"
    resource = "#{WINDOWS_WORK_DIR}/game.res.o"
    mkdir_p File.dirname(WINDOWS_BINARY), verbose: false
    render_template "packaging/windows/game.rc.erb", "#{WINDOWS_WORK_DIR}/game.rc"
    sh "odin", "build", HOST_PACKAGE, "-out:#{object}", "-build-mode:obj", "-use-single-module",
       "-target:windows_amd64", *CONFIG_FLAGS.fetch(:release), *engine_flags(WINDOWS_PLATFORM), *VET_FLAGS
    run_in_container :windows, "convert", "assets/icon.png", "-filter", "box",
                     "-define", "icon:auto-resize=256,64,48,32,16", "#{WINDOWS_WORK_DIR}/icon.ico"
    run_in_container :windows, "x86_64-w64-mingw32-windres", "-I", WINDOWS_WORK_DIR, "#{WINDOWS_WORK_DIR}/game.rc",
                     resource
    run_in_container :windows, "x86_64-w64-mingw32-gcc", "-municode", "-static", "-Wl,--subsystem,windows",
                     "-o", WINDOWS_SYMBOLS, object, resource, "packaging/windows/chkstk.s",
                     "#{sdl_directory(WINDOWS_PLATFORM)}/lib/libSDL3.a", miniaudio_library(WINDOWS_PLATFORM),
                     *sdl_system_libraries(WINDOWS_PLATFORM),
                     *WINDOWS_SYSTEM_LIBRARIES.map { |library| "-l#{library}" }
    run_in_container :windows, "x86_64-w64-mingw32-strip", "-o", WINDOWS_BINARY, WINDOWS_SYMBOLS
    check_windows_manifest
  end
end

namespace :smoke do
  desc "Test the Linux version, and present FRAMES frames with GPU validation; needs Docker"
  task linux: ["container:linux", :generated] do
    run_in_container :linux, "rake", "test"
    run_in_container :linux, *VIRTUAL_DISPLAY, "rake", "reference:check"
    run_in_container :linux, "rake", "build:debug"
    binary = "#{BUILD_DIR}/#{LINUX_PLATFORM}/debug/#{GAME.fetch(:id)}"
    smoke_in_container :linux, binary, "-frames:#{ENV.fetch("FRAMES", "60")}", *SMOKE_FLAGS
    check_crash_reports(binary) { |*command| capture_in_container(:linux, *command) }
  end

  desc "Present FRAMES frames of the Windows version in Wine; needs Docker"
  task windows: "build:windows" do
    smoke_in_container :windows, "wine", WINDOWS_BINARY, "-frames:#{ENV.fetch("FRAMES", "20")}", *SMOKE_FLAGS
    check_crash_reports(WINDOWS_BINARY, CRASH_KINDS.slice("Assertion", "Bounds")) do |*command|
      capture_in_container(:windows, "wine", *command)
    end
  end
end

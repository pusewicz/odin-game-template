# frozen_string_literal: true

WINDOWS_PROGRAMS = "#{BUILD_DIR}/#{WINDOWS_PLATFORM}/programs".freeze
WINDOWS_OBJECT_FLAGS = %w[-target:windows_amd64 -build-mode:obj -use-single-module].freeze

VULKAN_VERSION = "1.4.370.0"
VULKAN_CHECKSUM = "c6da9e9a9cd77302e93fa4d1c5e1bbe7587abad80108d5dbebebe0d9ee9dd82f"
VULKAN_URL = "https://sdk.lunarg.com/sdk/download/#{VULKAN_VERSION}/windows/VulkanRT-X64-#{VULKAN_VERSION}-Components.zip".freeze
VULKAN_DIR = "#{TOOLS_DIR}/vulkan-#{VULKAN_VERSION}-windows-x86_64".freeze
MESA_VERSION = "26.3.3"
MESA_CHECKSUM = "13e1eac06eae95235d9fc539479e76249aae620073db2a9f3724c25a4d92f48c"
MESA_URL = "https://github.com/pal1000/mesa-dist-win/releases/download/#{MESA_VERSION}/mesa3d-#{MESA_VERSION}-release-msvc.7z".freeze
VULKAN_DRIVERS_KEY = 'HKLM\SOFTWARE\Khronos\Vulkan\Drivers'
MESA_DIR = "#{TOOLS_DIR}/mesa-#{MESA_VERSION}-windows-x86_64".freeze

def software_driver
  File.expand_path("#{MESA_DIR}/x64/lvp_icd.x86_64.json")
end

def software_vulkan
  return {} unless File.directory?(MESA_DIR)

  { "PATH" => "#{File.expand_path("#{VULKAN_DIR}/x64")};#{ENV.fetch("PATH")}",
    "VK_DRIVER_FILES" => software_driver }
end

def link_windows(output, *objects)
  run_in_container :windows, "x86_64-w64-mingw32-gcc", "-municode", "-static", "-o", output, *objects, "packaging/windows/chkstk.s",
                   "#{sdl_directory(WINDOWS_PLATFORM)}/lib/libSDL3.a", miniaudio_library(WINDOWS_PLATFORM),
                   *sdl_system_libraries(WINDOWS_PLATFORM), *WINDOWS_SYSTEM_LIBRARIES.map { |library| "-l#{library}" }
end

def windows_test_command(package)
  samples = package == HOST_PACKAGE ? ["-define:SAVE_SAMPLES=src/game/saves"] : []
  ["test", package, *LEAK_FLAGS, *samples]
end

def build_windows_program(name, *command)
  object = "#{WINDOWS_WORK_DIR}/#{name}.obj"
  sh "odin", *command, "-out:#{object}", *WINDOWS_OBJECT_FLAGS, *engine_flags(WINDOWS_PLATFORM), *VET_FLAGS
  link_windows "#{WINDOWS_PROGRAMS}/#{name}.exe", object
end

def run_windows_program(*command)
  HOST_OS == :windows ? Open3.capture2e(software_vulkan, *command) : capture_in_container(:windows, "wine", *command)
end

namespace :windows do
  desc "Cross-build the tests and the bot for Windows; needs Docker"
  task programs: ["container:windows", :generated] do
    rm_rf WINDOWS_PROGRAMS, verbose: false
    mkdir_p [WINDOWS_WORK_DIR, WINDOWS_PROGRAMS], verbose: false
    programs = TEST_PACKAGES.to_h { |package| ["test_#{package.delete_prefix("src/").tr("/", "_")}", windows_test_command(package)] }
    programs["playtest"] = ["build", "tools/playtest", "-o:speed"]
    programs.map { |name, command| Thread.new { build_windows_program name, *command } }.each(&:join)
  end

  desc "Run the Windows tests that windows:programs made, on Windows or in Wine"
  task :test do
    tests = FileList["#{WINDOWS_PROGRAMS}/test_*.exe"].to_a
    abort "#{WINDOWS_PROGRAMS} has no tests. Run `rake windows:programs`" if tests.empty?
    failed = tests.zip(tests.map { |test| run_windows_program(test) }).reject do |_, (output, status)|
      status.success? && output.match?(/^Finished [1-9]\d* tests? .* successful/)
    end
    failed.each { |test, (output, _)| puts "#{test}:", output.scrub }
    abort "Windows: failed #{failed.map(&:first).join(", ")}" if failed.any?
    check_bot_hash "Windows", *run_windows_program("#{WINDOWS_PROGRAMS}/playtest.exe", "-seeds:#{REFERENCE_SEEDS}")
    puts "Windows: #{tests.size} test programs passed"
  end

  desc "Install a Vulkan loader and a software driver, for a computer without a GPU"
  task :vulkan do
    install_archive VULKAN_URL, VULKAN_CHECKSUM, VULKAN_DIR, "--strip-components=1"
    install_archive MESA_URL, MESA_CHECKSUM, MESA_DIR
  end

  desc "Write the software driver in the registry; an administrator needs this, because Vulkan then ignores VK_DRIVER_FILES"
  task register_vulkan: :vulkan do
    sh "reg", "add", VULKAN_DRIVERS_KEY, "/v", software_driver.tr("/", "\\"), "/t", "REG_DWORD", "/d", "0", "/f"
  end

  desc "Present frames and check all crash reports of the release binary; needs Windows with Vulkan"
  task :smoke do
    abort "Run this on Windows. `rake smoke:windows` uses Wine" unless HOST_OS == :windows

    binary = File.expand_path(WINDOWS_BINARY)
    output, status = run_windows_program(binary, "-frames:60", *SMOKE_FLAGS)
    puts output
    abort "The game failed: #{status}" if !status.success? || output.match?(SMOKE_FAILURE)
    check_crash_reports(binary) { |*command| run_windows_program(*command) }
  end
end

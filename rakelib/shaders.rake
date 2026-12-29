# frozen_string_literal: true

SLANG_VERSION = "2026.24.2"
SLANG_CHECKSUMS = {
  "linux-aarch64" => "baed51d976d78514d89d1715cc5a6420ac1b4374d909c3f4326558cd5dd3d830",
  "linux-x86_64" => "3f44ec49175057f46ec4391d632c0ee32088e44c84b621694f744684cf39bafc",
  "macos-aarch64" => "e32ec16326f23a1fe707d8006c185497f74e85075645ecf87c628d7d7b1f362f"
}.freeze
SLANG_DIR = "#{TOOLS_DIR}/slang-#{SLANG_VERSION}-#{HOST_PLATFORM}".freeze
SLANG_COMPILER = "#{SLANG_DIR}/bin/slangc".freeze

SHADER_SOURCE_DIR = "src/passes/shaders"
SHADER_DIR = "#{BUILD_DIR}/shaders".freeze
SHADER_SOURCES = FileList["#{SHADER_SOURCE_DIR}/*.{vert,frag}.slang"]
SHADER_STAGES = {
  ".vert" => %w[-stage vertex -entry vertex_main],
  ".frag" => %w[-stage fragment -entry fragment_main]
}.freeze
SHADER_TARGETS = {
  "msl" => %w[-target metal],
  "spv" => %w[-target spirv -profile spirv_1_3]
}.freeze
SHADER_FLAGS = %w[-fvk-use-entrypoint-name -matrix-layout-column-major -warnings-as-errors all].freeze

directory SHADER_DIR

SHADER_SOURCES.each do |source|
  SHADER_TARGETS.each do |extension, target|
    output = source.pathmap("#{SHADER_DIR}/%n.#{extension}")
    file output => [SHADER_DIR, __FILE__, *FileList["#{SHADER_SOURCE_DIR}/*.slang"]] do
      abort "#{SLANG_COMPILER} is missing. Run `rake slang:install`" unless File.exist?(SLANG_COMPILER)

      sh SLANG_COMPILER, source, *SHADER_STAGES.fetch(source.pathmap("%n").pathmap("%x")),
         *target, *SHADER_FLAGS, "-o", output
      touch output, verbose: false
    end
  end
end

desc "Compile the shaders to Metal and SPIR-V"
task shaders: SHADER_SOURCES.to_a.product(SHADER_TARGETS.keys).map { |source, extension| source.pathmap("#{SHADER_DIR}/%n.#{extension}") }

namespace :slang do
  desc "Install the pinned slangc #{SLANG_VERSION}"
  task :install do
    checksum = SLANG_CHECKSUMS.fetch(HOST_PLATFORM) { abort "Slang has no pinned release for #{HOST_PLATFORM}" }
    name = "slang-#{SLANG_VERSION}-#{HOST_PLATFORM}.tar.gz"
    install_archive "https://github.com/shader-slang/slang/releases/download/v#{SLANG_VERSION}/#{name}",
                    checksum, SLANG_DIR
  end
end

# frozen_string_literal: true

ODIN_VERSION = "dev-2026-12a"
ODIN_PACKAGES = {
  "linux-aarch64" => %w[linux-arm64 f63eb955fb6b896ef45e32cd0107a0a5377aefd90f275f3fb3ab3fcaef9a72e3],
  "linux-x86_64" => %w[linux-amd64 891edd28dd430925b1d22de0d73e731eb9a74d049bf16ee50244e970b94c00c3],
  "macos-aarch64" => %w[macos-arm64 01f5c5149b86472ada5637d78bd8f21d65ff33c50039516bcc6358f321c138a1]
}.freeze
ODIN_DIR = "#{TOOLS_DIR}/odin-#{ODIN_VERSION}-#{HOST_PLATFORM}".freeze

ODINFMT_VERSION = "dev-2026-12"
ODINFMT_PACKAGES = {
  "linux-aarch64" => %w[arm64-unknown-linux-gnu ecc47d7793b41324bfc1307b33cde41def3ea6211f2f3b543853d4a12d066344],
  "linux-x86_64" => %w[x86_64-unknown-linux-gnu b78bc6665acc022128bf720d72743f82b74b42d78d662acb7957855ec3571ace],
  "macos-aarch64" => %w[arm64-darwin f975e785841efdddc99a4c536c3553ee11eac02a387a17b73c18af1f38ebee3e]
}.freeze
ODINFMT_DIR = "#{TOOLS_DIR}/odinfmt-#{ODINFMT_VERSION}-#{HOST_PLATFORM}".freeze

def odin_package(platform)
  name, checksum = ODIN_PACKAGES.fetch(platform) { abort "Odin has no pinned release for #{platform}" }
  ["https://github.com/odin-lang/Odin/releases/download/#{ODIN_VERSION}/odin-#{name}-#{ODIN_VERSION}-christmas.tar.gz", checksum]
end

namespace :odin do
  desc "Install the pinned Odin #{ODIN_VERSION} and odinfmt in #{TOOLS_DIR}, for a computer without them; CI uses this"
  task :install do
    install_archive(*odin_package(HOST_PLATFORM), ODIN_DIR, "--strip-components=1")
    name, checksum = ODINFMT_PACKAGES.fetch(HOST_PLATFORM)
    install_archive "https://github.com/DanielGavin/ols/releases/download/#{ODINFMT_VERSION}/ols-#{name}.zip", checksum, ODINFMT_DIR
    ln_sf "odinfmt-#{name}", "#{ODINFMT_DIR}/odinfmt", verbose: false
  end

  desc "Print the folders of odin:install, for PATH"
  task :path do
    puts File.expand_path(ODIN_DIR), File.expand_path(ODINFMT_DIR)
  end
end

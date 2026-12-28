# frozen_string_literal: true

require "rubygems/package"

APP_BUNDLE = "#{BUILD_DIR}/#{GAME.fetch(:name)}.app".freeze
PACKAGE_DIR = "#{BUILD_DIR}/packages".freeze
ICON_SIZES = [16, 32, 128, 256, 512].freeze

def package_path(suffix)
  mkdir_p PACKAGE_DIR, verbose: false
  path = File.expand_path("#{PACKAGE_DIR}/#{GAME.fetch(:id)}-#{GAME.fetch(:version)}-#{suffix}")
  rm_f path, verbose: false
  path
end

def package_directory(system)
  directory = "#{BUILD_DIR}/work/package-#{system}/#{GAME.fetch(:id)}"
  rm_rf directory, verbose: false
  mkdir_p directory, verbose: false
  directory
end

def make_macos_icon(output)
  icons = "#{BUILD_DIR}/work/icon.iconset"
  mkdir_p icons, verbose: false
  ICON_SIZES.product([1, 2]).each do |size, scale|
    suffix = scale == 2 ? "@2x" : ""
    sh "sips", "-z", (size * scale).to_s, (size * scale).to_s, "assets/icon.png",
       "--out", "#{icons}/icon_#{size}x#{size}#{suffix}.png", out: File::NULL, verbose: false
  end
  sh "iconutil", "-c", "icns", "-o", output, icons
end

def pack(suffix, contents)
  check_private_paths contents
  archive = package_path(suffix)
  yield archive
  check_private_paths archive
end

def pack_macos_app
  pack("macos.zip", APP_BUNDLE) { |archive| sh "ditto", "-c", "-k", "--keepParent", APP_BUNDLE, archive }
end

def write_tar(archive, directory)
  Zlib::GzipWriter.open(archive) do |compressed|
    Gem::Package::TarWriter.new(compressed) do |tar|
      tar.mkdir File.basename(directory), 0o755
      FileList["#{directory}/*"].each do |path|
        contents = File.binread(path)
        mode = File.executable?(path) ? 0o755 : 0o644
        tar.add_file_simple(path.delete_prefix("#{File.dirname(directory)}/"), mode, contents.bytesize) { |file| file.write(contents) }
      end
    end
  end
end

def setting(name, meaning)
  abort "Set #{name} to #{meaning}" if ENV.fetch(name, "").empty?
end

if HOST_OS == :macos
  desc "Build #{APP_BUNDLE} with a local signature"
  task app: "build:release" do
    contents = "#{APP_BUNDLE}/Contents"
    rm_rf APP_BUNDLE, verbose: false
    mkdir_p ["#{contents}/MacOS", "#{contents}/Resources"], verbose: false
    cp host_binary(:release), "#{contents}/MacOS/#{GAME.fetch(:id)}", verbose: false
    make_macos_icon "#{contents}/Resources/icon.icns"
    render_template "packaging/macos/Info.plist.erb", "#{contents}/Info.plist"
    sh "codesign", "--force", "--sign", "-", APP_BUNDLE
    check_private_paths APP_BUNDLE
  end

  namespace :app do
    task :signing_settings do
      setting "SIGN_IDENTITY", "the name of your Developer ID Application certificate"
    end

    task :notary_settings do
      setting "NOTARY_PROFILE", "the keychain profile that `xcrun notarytool store-credentials` made"
    end

    desc "Sign the app for a release with the hardened runtime (SIGN_IDENTITY)"
    task sign: %i[signing_settings app] do
      sh "codesign", "--force", "--options", "runtime", "--timestamp", "--sign", ENV.fetch("SIGN_IDENTITY"), APP_BUNDLE
      sh "codesign", "--verify", "--strict", "--verbose=2", APP_BUNDLE
    end

    desc "Sign, notarize and staple the app, and pack it (SIGN_IDENTITY, NOTARY_PROFILE)"
    task release: %w[app:signing_settings app:notary_settings save:check app:sign] do
      upload = "#{BUILD_DIR}/work/notarize.zip"
      sh "ditto", "-c", "-k", "--keepParent", APP_BUNDLE, upload
      sh "xcrun", "notarytool", "submit", upload, "--keychain-profile", ENV.fetch("NOTARY_PROFILE"), "--wait"
      sh "xcrun", "stapler", "staple", APP_BUNDLE
      sh "spctl", "--assess", "--type", "execute", "--verbose", APP_BUNDLE
      pack_macos_app
    end
  end
end

namespace :package do
  if HOST_OS == :macos
    desc "Pack the macOS app in #{PACKAGE_DIR}"
    task macos: :app do
      pack_macos_app
    end
  end

  desc "Pack the Linux version in #{PACKAGE_DIR}; needs Docker"
  task linux: "build:linux" do
    id = GAME.fetch(:id)
    directory = package_directory(:linux)
    cp "#{BUILD_DIR}/#{LINUX_PLATFORM}/release/#{id}", directory, verbose: false
    cp "assets/icon.png", "#{directory}/#{id}.png", verbose: false
    render_template "packaging/linux/game.desktop.erb", "#{directory}/#{id}.desktop"
    pack("linux.tar.gz", directory) { |archive| write_tar(archive, directory) }
  end

  desc "Pack the Windows version in #{PACKAGE_DIR}; needs Docker"
  task windows: "build:windows" do
    directory = package_directory(:windows)
    cp WINDOWS_BINARY, directory, verbose: false
    pack("windows.zip", directory) do |archive|
      cd(File.dirname(directory), verbose: false) { sh "zip", "-q", "-X", "-r", archive, GAME.fetch(:id) }
    end
  end
end

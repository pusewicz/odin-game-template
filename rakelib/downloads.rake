# frozen_string_literal: true

require "digest"
require "open-uri"

def install_archive(url, checksum, target, *tar_flags)
  return if File.directory?(target)

  archive = "#{target}.tar.gz"
  staged = "#{target}.staged"
  mkdir_p File.dirname(target), verbose: false
  puts "Downloading #{url}"
  URI(url).open("rb") { |response| IO.copy_stream(response, archive) }
  if Digest::SHA256.file(archive).hexdigest != checksum
    rm archive, verbose: false
    abort "The checksum of #{url} is wrong"
  end
  rm_rf staged, verbose: false
  mkdir_p staged, verbose: false
  sh "tar", "-xzf", archive, "-C", staged, *tar_flags
  mv staged, target, verbose: false
  rm archive, verbose: false
end

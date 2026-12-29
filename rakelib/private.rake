# frozen_string_literal: true

require "etc"
require "stringio"
require "zlib"

SHORTEST_PRIVATE_WORD = 5

def private_places(home: Dir.home, project: Dir.pwd, user: Etc.getlogin)
  { "home folder" => home, "project folder" => project, "user name" => user }
end

def private_patterns(places)
  places.flat_map do |name, value|
    abort "The #{name} of this computer is empty" if value.to_s.empty?

    [value.b, value.encode("UTF-16LE").b].map do |text|
      gap = text.bytesize == value.bytesize ? "" : "\0"
      quoted = Regexp.escape(text)
      before = "[A-Za-z_]#{gap}"
      after = "[A-Za-z0-9_]#{gap}"
      next [name, /#{quoted}/n] unless name == "user name"
      next [name, /(?<!#{before})#{quoted}(?!#{after})/n] if value.size >= SHORTEST_PRIVATE_WORD

      [name, %r{(?:users|home)#{gap}[/\\]#{gap}#{quoted}(?!#{after})}ni]
    end
  end
end

def archive_parts(path)
  case path
  when /\.tar\.gz\z/
    { "the unpacked archive" => Zlib::GzipReader.open(path, &:read) }
  when /\.zip\z/
    names = IO.popen(["unzip", "-Z1", path], "rb", &:read)
    abort "unzip cannot read #{path}" unless $?.success?
    contents = IO.popen(["unzip", "-p", path], "rb", &:read)
    abort "unzip cannot read #{path}" unless $?.success?
    { "the names in the archive" => names, "the unpacked archive" => contents }
  else
    {}
  end
end

def private_findings(paths, places = private_places)
  patterns = private_patterns(places)
  paths.flat_map do |path|
    { "the file" => File.binread(path) }.merge(archive_parts(path)).flat_map do |part, bytes|
      patterns.select { |_, pattern| bytes.b.match?(pattern) }.map { |name, _| "#{path}: #{name} in #{part}" }
    end
  end.uniq
end

def check_private_paths(*paths)
  files = paths.flat_map { |path| File.directory?(path) ? FileList["#{path}/**/*"].select { |file| File.file?(file) } : path }
  found = private_findings(files)
  abort "Private data of this computer is in the release. The values are not shown:\n  #{found.join("\n  ")}" if found.any?
  puts "#{files.size} files have no private paths"
end

namespace :test do
  desc "Prove that the check for private paths finds them in binaries, names and archives"
  task :private do
    root = File.expand_path("#{BUILD_DIR}/private_test")
    rm_rf root, verbose: false
    mkdir_p "#{root}/pack", verbose: false
    places = private_places(home: "/Users/somebody", project: "/work/secret", user: "somebody")
    short = places.merge("home folder" => "/Users/al", "user name" => "al")
    refused = {
      "home" => ["a\0/Users/somebody/x\0", places], "project" => ["\xFF/work/secret/src/a.odin", places],
      "wide" => ["\0\0#{"/work/secret".encode("UTF-16LE").b}", places], "user" => ["owner=somebody;", places],
      "tar_owner" => ["ustar\x0000somebody\0", places],
      "wide_user" => ["\0#{"somebody".encode("UTF-16LE").b}\0\0", places], "short" => ["C:\\Users\\al\\x", short]
    }
    permitted = { "part" => ["somebodyelse", places], "short_word" => ["al, medal, al", short], "container" => ["/game/src/host", places] }
    results = refused.merge(permitted).to_h do |name, (bytes, used)|
      File.binwrite("#{root}/#{name}", bytes)
      [name, private_findings(["#{root}/#{name}"], used)]
    end
    wrong = refused.keys.select { |name| results[name].empty? } + permitted.keys.reject { |name| results[name].empty? }
    abort "The check for private paths is wrong for: #{wrong.join(", ")}" if wrong.any?

    File.binwrite("#{root}/pack/binary", "/work/secret " * 200)
    File.write("#{root}/pack/somebody.txt", "")
    cd(root, verbose: false) do
      sh "tar", "-czf", "a.tar.gz", "pack/binary", verbose: false
      sh "zip", "-q", "b.zip", "pack/binary", verbose: false
      sh "zip", "-q", "c.zip", "pack/somebody.txt", verbose: false
    end
    missed = %w[a.tar.gz b.zip c.zip].select { |name| private_findings(["#{root}/#{name}"], places).empty? }
    abort "The check for private paths misses them in: #{missed.join(", ")}" if missed.any?
    shown = results.values.flatten.map { |text| text.delete_prefix(root) }.grep(%r{somebody|/work/secret})
    abort "The check shows a private value" if shown.any?
    puts "The check finds private paths in #{refused.size + 3} files and permits #{permitted.size}"
  end
end

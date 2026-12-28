# frozen_string_literal: true

def build_tool(name)
  binary = "#{HOST_BUILD_DIR}/tools/#{name}"
  mkdir_p File.dirname(binary), verbose: false
  sh "odin", "build", "tools/#{name}", "-out:#{binary}", "-o:speed", *engine_flags(HOST_PLATFORM), *VET_FLAGS, *HOST_FLAGS,
     *link_flags(*engine_link_arguments)
  binary
end

desc "Let the bot play SEEDS seeds (default 100); fails if it does not finish each game with a valid state"
task playtest: :generated do
  sh build_tool("playtest"), "-seeds:#{ENV.fetch("SEEDS", "100")}"
end

desc "Measure the rules with the bot and the building of the frame, and warn above the limits in game.rb"
task speed: :generated do
  output, status = Open3.capture2(build_tool("speed"))
  abort "The measurement failed" unless status.success?
  output.scan(/^(\w+) ([\d.]+) ([\d.]+)$/).each do |name, middle, slow|
    limit = SPEED_LIMITS.fetch(name)
    puts "#{name}: #{middle} us, slowest 1 % above #{slow} us, limit #{limit} us"
    warn "WARNING: #{name} is slower than its limit" if middle.to_f > limit
  end
end

namespace :save do
  desc "Fail if the newest save version has no sample; app:release runs it"
  task check: :generated do
    sh build_tool("save_sample"), "src/game/saves", "-check"
  end

  desc "Keep a sample of the newest save version in src/game/saves, before a release"
  task sample: :generated do
    sh build_tool("save_sample"), "src/game/saves"
  end
end

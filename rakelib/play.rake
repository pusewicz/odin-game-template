# frozen_string_literal: true

RECORD_DIR = "#{BUILD_DIR}/record".freeze
SMOKE_FLAGS = ["-mute", "-bot", "-data:#{BUILD_DIR}/smoke_data"].freeze
GPU_VALIDATION = {
  "MTL_DEBUG_LAYER" => "1",
  "MTL_DEBUG_LAYER_ERROR_MODE" => "assert",
  "MTL_SHADER_VALIDATION" => "1"
}.freeze

def record_game(directory, *arguments)
  size = %w[WIDTH HEIGHT].filter_map { |name| "-#{name.downcase}:#{ENV[name]}" if ENV[name] }
  sh host_binary(:release), "-record:#{directory}", "-bot", "-seed:#{ENV.fetch("SEED", "1")}",
     "-from:#{ENV.fetch("AT", "0")}", *arguments, *size
end

def join_video(directory)
  sh "ffmpeg", "-loglevel", "error", "-y", "-i", "#{directory}/picture.mp4", "-i", "#{directory}/sound.wav",
     "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-shortest", "#{directory}/video.mp4"
  puts "#{directory}/video.mp4"
end

desc "Present FRAMES frames (default 120) with GPU validation while the bot plays; needs an unlocked display"
task smoke: "build:debug" do
  sh GPU_VALIDATION, host_binary(:debug), "-frames:#{ENV.fetch("FRAMES", "120")}", *SMOKE_FLAGS
end

desc "Save one picture of a bot game without a window (SEED, AT in seconds, WIDTH, HEIGHT, OUT)"
task shot: "build:release" do
  directory = ENV.fetch("OUT", "#{RECORD_DIR}/shot")
  record_game directory
  puts "#{directory}/picture.png"
end

def replay_file
  File.expand_path(ENV.fetch("FILE") { abort "Set FILE to a replay-*.dat from the folder of the player" })
end

desc "Play a session of a player again in a window (FILE)"
task replay: "build:release" do
  sh host_binary(:release), "-replay:#{replay_file}"
end

namespace :replay do
  desc "Play a session again without a window, and save the last picture or a video (FILE, AT, SECONDS, WIDTH, HEIGHT, OUT)"
  task record: "build:release" do
    seconds = ENV["SECONDS"] ? ["-seconds:#{ENV["SECONDS"]}"] : []
    directory = ENV.fetch("OUT", "#{RECORD_DIR}/replay")
    record_game directory, "-replay:#{replay_file}", *seconds
    join_video directory if ENV["SECONDS"]
  end
end

desc "Save a video with sound of a bot game without a window; needs ffmpeg (SEED, AT, SECONDS, WIDTH, HEIGHT, OUT)"
task record: "build:release" do
  directory = ENV.fetch("OUT", "#{RECORD_DIR}/video")
  record_game directory, "-seconds:#{ENV.fetch("SECONDS", "10")}"
  join_video directory
end

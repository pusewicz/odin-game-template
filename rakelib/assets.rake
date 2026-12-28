# frozen_string_literal: true

ASSET_SCRIPT = "assets/draw.rb"

if File.exist?(ASSET_SCRIPT)
  namespace :assets do
    desc "Draw the font, the square and the icon, and make the beep again"
    task :draw do
      ruby ASSET_SCRIPT
    end
  end
end

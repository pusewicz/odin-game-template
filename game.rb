# frozen_string_literal: true

# GAME: replace the names. The id is also the folder of the player, so do not change it after a release.
GAME = {
  id: "game",
  name: "Game",
  window_title: "Game",
  bundle_id: "com.example.game",
  version: "0.1.0"
}.freeze

# GAME: replace the scenes with moments that show the most of your game, then run `rake reference:update`.
REFERENCE_SCENES = {
  "play" => %w[-seed:7 -from:8],
  "menu" => %w[-seed:7 -paused]
}.freeze

SPEED_LIMITS = { "rules" => 5.0, "frame" => 5.0 }.freeze

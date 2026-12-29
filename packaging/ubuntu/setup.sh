#!/bin/sh
set -eu

export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_SUSPEND=1

retry() {
  for attempt in 1 2 3; do
    echo "Attempt $attempt: $*"
    timeout --kill-after=10 240 "$@" && return
  done
  echo "This failed three times: $*" >&2
  return 1
}

install_packages() {
  retry apt-get install -y -qq --no-install-recommends --download-only "$@"
  apt-get install -y -qq --no-install-recommends "$@"
}

retry apt-get update -qq
install_packages \
  ca-certificates curl clang libclang-rt-dev mold \
  build-essential cmake git ninja-build pkg-config rake ruby ruby-bundler ruby-dev zip unzip \
  mesa-vulkan-drivers vulkan-validationlayers xvfb xauth \
  libasound2-dev libpulse-dev libpipewire-0.3-dev libudev-dev libdbus-1-dev libwayland-dev libdecor-0-dev libxkbcommon-dev \
  libx11-dev libxext-dev libxrandr-dev libxcursor-dev libxfixes-dev libxi-dev libxss-dev libxtst-dev \
  libdrm-dev libgbm-dev libgl1-mesa-dev libegl1-mesa-dev libgles2-mesa-dev

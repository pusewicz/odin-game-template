FROM --platform=linux/amd64 debian:trixie-slim
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    ca-certificates cmake ninja-build imagemagick \
    gcc-mingw-w64-x86-64-win32 g++-mingw-w64-x86-64-win32 \
    wine wine64 libvulkan1 mesa-vulkan-drivers xvfb xauth \
  && rm -rf /var/lib/apt/lists/*
ENV WINEPREFIX=/opt/wine WINEDEBUG=-all
RUN xvfb-run wineboot --init && wineserver --wait
WORKDIR /game

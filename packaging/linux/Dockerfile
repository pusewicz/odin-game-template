FROM --platform=linux/amd64 registry.gitlab.steamos.cloud/steamrt/steamrt4/sdk:4.0.20261110.268882@sha256:e40be07386a331aac273d901786891f53e335b0b999e3168b8b79d9032ec76a8
RUN apt-get update \
  && apt-get install -y --no-install-recommends rake mesa-vulkan-drivers vulkan-validationlayers \
  && rm -rf /var/lib/apt/lists/*
ARG ODIN_URL=https://github.com/odin-lang/Odin/releases/download/dev-2026-12a/odin-linux-amd64-dev-2026-12a-christmas.tar.gz
ARG ODIN_CHECKSUM=891edd28dd430925b1d22de0d73e731eb9a74d049bf16ee50244e970b94c00c3
RUN curl -fsSL -o /tmp/odin.tar.gz "${ODIN_URL}" \
  && echo "${ODIN_CHECKSUM}  /tmp/odin.tar.gz" | sha256sum --check \
  && mkdir -p /opt/odin \
  && tar -xzf /tmp/odin.tar.gz --strip-components=1 -C /opt/odin \
  && rm /tmp/odin.tar.gz \
  && ln -s /opt/odin/odin /usr/local/bin/odin
WORKDIR /game

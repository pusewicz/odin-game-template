#define MA_ENABLE_ONLY_SPECIFIC_BACKENDS
#define MA_ENABLE_NULL
#define MA_NO_ENCODING
#define MA_NO_GENERATION
#define MA_NO_RUNTIME_LINKING
#define MINIAUDIO_IMPLEMENTATION
#include "miniaudio.h"

#include <stddef.h>

static const size_t layout[] = {
  sizeof(ma_engine),
  sizeof(ma_engine_config),
  sizeof(ma_sound),
  sizeof(ma_sound_group_config),
  sizeof(ma_audio_buffer_ref),
  sizeof(ma_resource_manager),
  sizeof(ma_resource_manager_config),
  sizeof(ma_decoder_config),
  offsetof(ma_engine, pitchResamplingConfig),
  offsetof(ma_engine_config, pitchResampling),
  offsetof(ma_engine_config, noDevice),
  offsetof(ma_sound, pResourceManagerDataSource),
  offsetof(ma_sound_group_config, volumeSmoothTimeInPCMFrames),
  offsetof(ma_resource_manager_config, resampling),
  offsetof(ma_decoder_config, allocationCallbacks),
};

const size_t *miniaudio_layout(void) {
  return layout;
}

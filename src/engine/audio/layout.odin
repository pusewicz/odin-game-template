package audio

import "core:c"
import ma "libraries:miniaudio"

@(default_calling_convention = "c")
foreign _ {
  @(private = "file")
  miniaudio_layout :: proc() -> ^[15]c.size_t ---
}

@(private)
layout_matches :: proc() -> bool {
  bindings := [?]c.size_t {
    size_of(ma.engine),
    size_of(ma.engine_config),
    size_of(ma.sound),
    size_of(ma.sound_group_config),
    size_of(ma.audio_buffer_ref),
    size_of(ma.resource_manager),
    size_of(ma.resource_manager_config),
    size_of(ma.decoder_config),
    uint(offset_of(ma.engine, pitchResamplingConfig)),
    uint(offset_of(ma.engine_config, pitchResampling)),
    uint(offset_of(ma.engine_config, noDevice)),
    uint(offset_of(ma.sound, pResourceManagerDataSource)),
    uint(offset_of(ma.sound_group_config, volumeSmoothTimeInPCMFrames)),
    uint(offset_of(ma.resource_manager_config, resampling)),
    uint(offset_of(ma.decoder_config, allocationCallbacks)),
  }
  return bindings == miniaudio_layout()^
}

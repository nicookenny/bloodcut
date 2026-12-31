#ifndef BC_VISION_H
#define BC_VISION_H

#include <stdint.h>
#include <stddef.h>

/// Runs Apple Silicon Neural Engine `VNGeneratePersonSegmentationRequest` on `src_rgba` (`w x h`).
/// Writes a single-channel 0..255 person alpha matte into `out_alpha` (`w * h` bytes).
uint32_t bc_vision_segment_person(
    const uint8_t *src_rgba,
    size_t src_len,
    uint32_t w,
    uint32_t h,
    uint8_t *out_alpha,
    size_t out_len
);

/// Fast-mode-aware Vision segmentation (`fast_mode = 1` uses `QualityLevelFast` ~6ms during live
/// playback; `fast_mode = 0` uses `QualityLevelBalanced` when paused for razor-sharp hair edges).
uint32_t bc_vision_segment_person_fast(
    const uint8_t *src_rgba,
    size_t src_len,
    uint32_t w,
    uint32_t h,
    uint32_t fast_mode,
    uint8_t *out_alpha,
    size_t out_len
);

/// Releases cached Neural Engine masks to keep memory flat when switching projects.
void bc_vision_purge_cache(void);

/// Detects the primary face (via `VNDetectFaceRectanglesRequest`) or salient subject
/// (via `VNGenerateAttentionBasedSaliencyImageRequest`) on Apple Silicon Neural Engine.
uint32_t bc_vision_detect_subject_box(
    const uint8_t *src_rgba,
    size_t src_len,
    uint32_t w,
    uint32_t h,
    float *out_4_floats,
    size_t out_len
);

#endif

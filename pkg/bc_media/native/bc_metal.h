#ifndef BC_METAL_H
#define BC_METAL_H

#include <stdint.h>
#include <stddef.h>

typedef struct {
    uint32_t width;
    uint32_t height;
    uint32_t lut3d_size;
    uint32_t flags;         // bit0=wipe_enabled, bit1=show_original, bit2=has_lut3d, bit3=use_s_curve
    uint32_t qc_mode;       // 0=Normal, 1=FalseColor, 2=Zebra
    uint32_t grain_seed;
    float wipe_x;
    float zebra_thr;
    float lut3d_intensity;
    float halation;
    float halation_thr;
    float grain;
    float vignette;
    float vignette_soft;
    float exposure;
    float contrast;
    float pivot;
    float saturation;
    float temp;
    float tint;
    float bloom;
    float bloom_thr;
    float sharpen;
    float midtone_detail;
} BcMetalGradeUniforms;

typedef struct {
    uint32_t width;
    uint32_t height;
    int64_t duration_ms;
    float fps;
    uint32_t has_audio;
    uint32_t ok;
} BcMediaProbe;

uint32_t bc_metal_available(void);
uint32_t bc_metal_device_name(uint8_t *out_buf, size_t out_len);

/// Runs the Metal GPU 32-bit float grading compute shader (tetrahedral 3D LUT +
/// optical halation, bloom, sharpen, midtone detail, film grain, radial vignette,
/// A/B split wipe, False Color & Zebra) using pooled persistent GPU buffers.
uint32_t bc_metal_grade_rgba8(
    const uint8_t *src_rgba,
    size_t src_len,
    uint8_t *dst_rgba,
    size_t dst_len,
    const float *lut3d_rgb,
    size_t lut3d_len,
    const BcMetalGradeUniforms *u
);

/// Probes a local video file using AVFoundation (VideoToolbox hardware).
void bc_av_probe_video(const uint8_t *path, size_t path_len, BcMediaProbe *out_probe);

/// CapCut-style multithreaded VideoToolbox streaming decoder (`AVAssetReader` + bounded
/// ring buffer + Accelerate SIMD downscale) with zero per-frame GOP re-seeks during playback.
uint32_t bc_av_decode_frame_rgba8(
    const uint8_t *path,
    size_t path_len,
    int64_t time_ms,
    uint32_t target_w,
    uint32_t target_h,
    uint8_t *dst_rgba,
    size_t dst_len
);

/// CapCut-style multithreaded viewport decoder (`mode`: 0=blocking exact, 1=async scrub/step exact,
/// 2=live playback streaming with 65ms tolerance & 16-frame lookahead ring!).
uint32_t bc_av_decode_frame_ex_rgba8(
    const uint8_t *path,
    size_t path_len,
    int64_t time_ms,
    uint32_t target_w,
    uint32_t target_h,
    uint32_t mode,
    uint8_t *dst_rgba,
    size_t dst_len
);

/// Returns 1 (and atomically clears flag) when an async viewport frame finished decoding.
uint32_t bc_av_viewport_take_ready(void);

/// Asynchronously pre-opens and prefetches the upcoming clip onto the secondary stream slot
/// before the playhead reaches a cut boundary (CapCut `ve_enable_find_clip_preload_opt`).
void bc_av_prefetch_clip(
    const uint8_t *path,
    size_t path_len,
    int64_t start_ms,
    uint32_t target_w,
    uint32_t target_h
);

/// Immediately cancels active hardware readers and frees decoded frame ring/still/filmstrip caches.
void bc_av_purge_caches(void);

/// Non-blocking timeline filmstrip tile lookup (`<= 96` bounded LRU tiles, ~1.9 MB max RAM).
/// Returns 1 and copies RGBA8 into `dst_rgba` on cache hit; on miss enqueues low-priority
/// async decode ONLY when `enqueue_on_miss != 0` (enabling zero-work debounce during active pan/zoom).
uint32_t bc_av_get_filmstrip_tile_rgba8(
    const uint8_t *path,
    size_t path_len,
    int64_t time_ms,
    int64_t tol_ms,
    uint32_t tile_w,
    uint32_t tile_h,
    uint32_t enqueue_on_miss,
    uint8_t *dst_rgba,
    size_t dst_len
);

/// Returns 1 (and atomically clears the flag) if background filmstrip tiles finished decoding.
uint32_t bc_av_filmstrip_take_dirty(void);

/// Returns 1 if a ready local 540p VideoToolbox proxy exists in `~/.bloodcut/cache/proxies/` for `path`.
uint32_t bc_av_has_local_proxy(const uint8_t *path, size_t path_len);

/// Queues idle-only hardware VideoToolbox 540p proxy (+AAC audio) generation for a 4K source.
/// Strictly runs 1 background Media Engine job at a time and yields during active scrub/playback.
void bc_av_ensure_proxy(const uint8_t *path, size_t path_len);

/// Trims idle CoreMedia / VideoToolbox / secondary stream memory after >= 5s of pause
/// while keeping the active still & filmstrip tiles hot in RAM.
void bc_av_trim_idle_memory(void);

/// Installs an AppKit local event monitor for native macOS trackpad pinch-to-zoom (`NSEventMaskMagnify`).
void bc_av_pinch_install(void);

/// Reads and clears accumulated trackpad pinch gesture `[magnification, x_pt, y_pt, win_w_pt, win_h_pt]`.
/// Returns 1 if a non-zero pinch delta was captured since the last call, 0 otherwise.
uint32_t bc_av_pinch_take(float *out_5_floats, size_t out_len);

#endif

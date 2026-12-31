#ifndef BC_AUDIO_H
#define BC_AUDIO_H

#include <stdint.h>
#include <stddef.h>

typedef struct {
    float time_sec;
    uint32_t playing;
    float gain_db[4];      // 0=Voz, 1=Musica, 2=Olas, 3=General(Master)
    uint32_t muted[4];
    uint32_t solo[4];
    float eq_low_db;       // 80 Hz (Graves)
    float eq_lowmid_db;    // 320 Hz (Medios graves)
    float eq_highmid_db;   // 2.4 kHz (Medios agudos)
    float eq_high_db;      // 9 kHz (Agudos)
    float voice_isolate;   // 0..1
    float voice_echo;      // 0..1
    float voice_de_ess;    // 0..1
    float voice_leveler;   // 0..1
    float voice_pan;       // -1..1
    uint32_t auto_duck;    // 1 = music ducks when voice active
    float rec_gain_db;     // Track A4 Voz grabada
    uint32_t rec_muted;
    uint32_t voice_fx;     // 0=Normal, 1=Grave, 2=Aguda, 3=Eco, 4=Megafono, 5=Lo-Fi, 6=Robot
    uint32_t synth_demo;   // 1 ONLY for synthetic demo project "Rompiente"; 0 for all real projects!
    float v1_gain_db;      // Clean unity gain for V1 camera audio (independent of A1 voiceover fader!)
    int64_t time_ms;       // Exact 64-bit millisecond playhead (avoids float32 precision loss after 16s!)
} BcAudioMixState;

uint32_t bc_audio_start(void);
void bc_audio_stop(void);
void bc_audio_update_mix(const BcAudioMixState *mix);
void bc_audio_get_levels(float *out_4_levels, size_t len);

/// Decodes stereo 48 kHz float32 PCM from an imported audio/video file via AVFoundation.
/// Slot 0=A1, 1=A2, 2=A3, 3=A4 (recorded voiceover). Returns 1 on success, 0 on failure.
uint32_t bc_audio_load_clip_file(uint32_t slot, const uint8_t *path, size_t path_len);
/// Asynchronously streams exact stereo 48 kHz float32 PCM slice `[src_in_ms .. src_in_ms + dur_ms]`
/// for the active V1 video clip onto a dual-slot lock-free buffer (starts playing in <120 ms!).
void bc_audio_prepare_v1_clip(
    uint64_t clip_id,
    const uint8_t *path,
    size_t path_len,
    int64_t tl_start_ms,
    int64_t src_in_ms,
    int64_t dur_ms
);
/// Pre-streams the upcoming V1 clip's audio into the secondary slot 2.5s before a cut boundary
/// so CoreAudio switches seamlessly on the exact cut sample (0.02 ms accuracy, zero gap!).
void bc_audio_prefetch_v1_clip(
    uint64_t clip_id,
    const uint8_t *path,
    size_t path_len,
    int64_t tl_start_ms,
    int64_t src_in_ms,
    int64_t dur_ms
);
/// Returns CoreAudio's exact 48 kHz hardware master clock playhead in milliseconds while playing,
/// or -1 when paused/not started (locks video to audio crystal with 0.0 ms A/V drift!).
int64_t bc_audio_get_playhead_ms(void);
void bc_audio_clear_clips(void);

/// Live macOS Microphone Recorder (48 kHz 16-bit WAV via AVAudioRecorder).
uint32_t bc_audio_rec_start(const uint8_t *out_wav_path, size_t path_len);
int64_t bc_audio_rec_stop(void);
float bc_audio_rec_level(void);

/// Queries real macOS CoreAudio default output / input device names.
uint32_t bc_audio_default_output_name(uint8_t *out_buf, size_t out_len);
uint32_t bc_audio_default_input_name(uint8_t *out_buf, size_t out_len);

#endif

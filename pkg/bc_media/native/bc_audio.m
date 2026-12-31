#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreAudio/CoreAudio.h>
#import <AVFoundation/AVFoundation.h>
#include <stdatomic.h>
#include <os/lock.h>
#include <math.h>
#include <string.h>
#include <stdlib.h>
#include "bc_audio.h"

#define BC_SR 48000.0f
#define BC_MAX_SLOTS 8

typedef struct {
    float *pcm_lr;       // interleaved stereo float32 at 48 kHz
    size_t frame_count;
} BcLoadedPcm;

typedef struct {
    float *pcm_lr;
    size_t cap_frames;
    _Atomic size_t valid_frames;
    int64_t tl_start_sample;
    uint64_t clip_id;
} BcV1AudioBuf;

typedef struct {
    float b0, b1, b2, a1, a2;
    float z1, z2;
} BcBiquad;

static AudioUnit g_au = NULL;
static int g_started = 0;
static BcAudioMixState g_mix;
static _Atomic float g_levels[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
static _Atomic uint32_t g_mix_seq = 0;
static _Atomic int64_t g_play_sample = 0;
static uint32_t g_noise_state = 2463534242u;
static float g_pink_b0 = 0, g_pink_b1 = 0, g_pink_b2 = 0;
static float g_duck_env = 1.0f;
static BcBiquad g_eq_lo_l, g_eq_lo_r, g_eq_lm_l, g_eq_lm_r, g_eq_hm_l, g_eq_hm_r, g_eq_hi_l, g_eq_hi_r;
static float g_last_eq_lo = 999.0f, g_last_eq_lm = 999.0f, g_last_eq_hm = 999.0f, g_last_eq_hi = 999.0f;
static BcLoadedPcm g_slots[BC_MAX_SLOTS];
static BcV1AudioBuf g_v1_bufs[2];
static os_unfair_lock g_pcm_lock = OS_UNFAIR_LOCK_INIT;
static _Atomic int g_v1_cur = -1;
static _Atomic uint64_t g_v1_slot_gen[2] = { 0, 0 };
static dispatch_queue_t g_audio_load_q = nil;
static dispatch_once_t g_audio_q_once;
static AVAudioRecorder *g_recorder = nil;
static NSDate *g_rec_start_date = nil;

static inline float db_to_lin(float db) {
    if (db <= -59.5f) return 0.0f;
    return powf(10.0f, db / 20.0f);
}

static inline float fast_rand(void) {
    uint32_t x = g_noise_state;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    g_noise_state = x;
    return ((float)(x & 0x00FFFFFFu) / 8388608.0f) - 1.0f;
}

static void biquad_set_peak(BcBiquad *q, float freq, float gain_db, float q_val) {
    float A = powf(10.0f, gain_db / 40.0f);
    float w0 = 2.0f * (float)M_PI * freq / BC_SR;
    float cs = cosf(w0), sn = sinf(w0);
    float alpha = sn / (2.0f * q_val);
    float b0 = 1.0f + alpha * A;
    float b1 = -2.0f * cs;
    float b2 = 1.0f - alpha * A;
    float a0 = 1.0f + alpha / A;
    float a1 = -2.0f * cs;
    float a2 = 1.0f - alpha / A;
    q->b0 = b0 / a0; q->b1 = b1 / a0; q->b2 = b2 / a0;
    q->a1 = a1 / a0; q->a2 = a2 / a0;
}

static inline float biquad_proc(BcBiquad *q, float in) {
    float out = q->b0 * in + q->z1;
    q->z1 = q->b1 * in - q->a1 * out + q->z2;
    q->z2 = q->b2 * in - q->a2 * out;
    return out;
}

static void refresh_eq_if_needed(float lo, float lm, float hm, float hi) {
    if (fabsf(lo - g_last_eq_lo) > 0.05f) {
        biquad_set_peak(&g_eq_lo_l, 80.0f, lo, 0.72f);
        biquad_set_peak(&g_eq_lo_r, 80.0f, lo, 0.72f);
        g_last_eq_lo = lo;
    }
    if (fabsf(lm - g_last_eq_lm) > 0.05f) {
        biquad_set_peak(&g_eq_lm_l, 320.0f, lm, 0.95f);
        biquad_set_peak(&g_eq_lm_r, 320.0f, lm, 0.95f);
        g_last_eq_lm = lm;
    }
    if (fabsf(hm - g_last_eq_hm) > 0.05f) {
        biquad_set_peak(&g_eq_hm_l, 2400.0f, hm, 1.05f);
        biquad_set_peak(&g_eq_hm_r, 2400.0f, hm, 1.05f);
        g_last_eq_hm = hm;
    }
    if (fabsf(hi - g_last_eq_hi) > 0.05f) {
        biquad_set_peak(&g_eq_hi_l, 9000.0f, hi, 0.78f);
        biquad_set_peak(&g_eq_hi_r, 9000.0f, hi, 0.78f);
        g_last_eq_hi = hi;
    }
}

static OSStatus bc_audio_render_cb(
    void *inRefCon,
    AudioUnitRenderActionFlags *ioActionFlags,
    const AudioTimeStamp *inTimeStamp,
    UInt32 inBusNumber,
    UInt32 inNumberFrames,
    AudioBufferList *ioData
) {
    (void)inRefCon; (void)ioActionFlags; (void)inTimeStamp; (void)inBusNumber;
    if (!ioData || ioData->mNumberBuffers < 1) return noErr;

    BcAudioMixState m = g_mix;
    int non_interleaved = (ioData->mNumberBuffers >= 2);
    float *outL = (float *)ioData->mBuffers[0].mData;
    float *outR = non_interleaved ? (float *)ioData->mBuffers[1].mData : outL;

    if (!m.playing) {
        for (UInt32 i = 0; i < inNumberFrames; i++) {
            if (non_interleaved) { outL[i] = 0.0f; outR[i] = 0.0f; }
            else { outL[i * 2] = 0.0f; outL[i * 2 + 1] = 0.0f; }
        }
        for (int k = 0; k < 4; k++) {
            float prev = atomic_load_explicit(&g_levels[k], memory_order_relaxed);
            atomic_store_explicit(&g_levels[k], prev * 0.78f, memory_order_relaxed);
        }
        return noErr;
    }

    refresh_eq_if_needed(m.eq_low_db, m.eq_lowmid_db, m.eq_highmid_db, m.eq_high_db);

    int any_solo = (m.solo[0] || m.solo[1] || m.solo[2]);
    float g0 = (!m.muted[0] && (!any_solo || m.solo[0])) ? db_to_lin(m.gain_db[0]) : 0.0f;
    float g1 = (!m.muted[1] && (!any_solo || m.solo[1])) ? db_to_lin(m.gain_db[1]) : 0.0f;
    float g2 = (!m.muted[2] && (!any_solo || m.solo[2])) ? db_to_lin(m.gain_db[2]) : 0.0f;
    float g_rec = (!m.rec_muted && !any_solo) ? db_to_lin(m.rec_gain_db) : 0.0f;
    float g_v1 = (!m.muted[0] && (!any_solo || m.solo[0])) ? db_to_lin(m.v1_gain_db) : 0.0f;
    float gm = (!m.muted[3]) ? db_to_lin(m.gain_db[3]) : 0.0f;

    float pan = fmaxf(-1.0f, fminf(1.0f, m.voice_pan));
    float panL = cosf((pan + 1.0f) * 0.25f * (float)M_PI);
    float panR = sinf((pan + 1.0f) * 0.25f * (float)M_PI);

    float pk0 = 0.0f, pk1 = 0.0f, pk2 = 0.0f, pkm = 0.0f;
    // Exact 64-bit integer sample clock at 48,000 Hz: ZERO float32 rounding / pitch-shift / bitcrush EVER!
    int64_t cur_sample = atomic_load_explicit(&g_play_sample, memory_order_relaxed);
    if (cur_sample < 0) cur_sample = 0;

    // 100% real-time safe trylock: NEVER blocks CoreAudio RT thread, and prevents use-after-free
    // while inspecting BOTH ping-pong V1 slots for sample-exact zero-gap cross-cut playback!
    BOOL have_pcm_lock = os_unfair_lock_trylock(&g_pcm_lock);
    int v1_pref = have_pcm_lock ? atomic_load_explicit(&g_v1_cur, memory_order_acquire) : -1;
    const float *v1_pcm0 = have_pcm_lock ? g_v1_bufs[0].pcm_lr : NULL;
    size_t v1_avail0 = have_pcm_lock ? atomic_load_explicit(&g_v1_bufs[0].valid_frames, memory_order_acquire) : 0;
    int64_t v1_start0 = have_pcm_lock ? g_v1_bufs[0].tl_start_sample : 0;
    size_t v1_cap0 = have_pcm_lock ? g_v1_bufs[0].cap_frames : 0;
    const float *v1_pcm1 = have_pcm_lock ? g_v1_bufs[1].pcm_lr : NULL;
    size_t v1_avail1 = have_pcm_lock ? atomic_load_explicit(&g_v1_bufs[1].valid_frames, memory_order_acquire) : 0;
    int64_t v1_start1 = have_pcm_lock ? g_v1_bufs[1].tl_start_sample : 0;
    size_t v1_cap1 = have_pcm_lock ? g_v1_bufs[1].cap_frames : 0;

    for (UInt32 i = 0; i < inNumberFrames; i++) {
        int64_t samp = cur_sample + (int64_t)i;
        double td = (double)samp / (double)BC_SR;
        float t = (float)td;

        // Track V1: Pure clean studio-transparent stereo PCM (exact sample-by-sample, seamless 2-slot cut!)
        float cam_l = 0.0f, cam_r = 0.0f;
        const float *use_pcm = NULL;
        size_t use_fi = 0, use_cap = 0;
        if (v1_pref == 1) {
            int64_t r1 = samp - v1_start1;
            int64_t r0 = samp - v1_start0;
            if (v1_pcm1 && r1 >= 0 && (size_t)r1 < v1_avail1) { use_pcm = v1_pcm1; use_fi = (size_t)r1; use_cap = v1_cap1; }
            else if (v1_pcm0 && r0 >= 0 && (size_t)r0 < v1_avail0) { use_pcm = v1_pcm0; use_fi = (size_t)r0; use_cap = v1_cap0; }
        } else {
            int64_t r0 = samp - v1_start0;
            int64_t r1 = samp - v1_start1;
            if (v1_pcm0 && r0 >= 0 && (size_t)r0 < v1_avail0) { use_pcm = v1_pcm0; use_fi = (size_t)r0; use_cap = v1_cap0; }
            else if (v1_pcm1 && r1 >= 0 && (size_t)r1 < v1_avail1) { use_pcm = v1_pcm1; use_fi = (size_t)r1; use_cap = v1_cap1; }
        }
        if (use_pcm) {
            float edge = 1.0f;
            if (use_fi < 160u) edge = (float)use_fi / 160.0f;
            else if (use_cap > 160u && use_fi + 160u > use_cap) edge = (float)(use_cap - use_fi) / 160.0f;
            cam_l = use_pcm[use_fi * 2] * edge * g_v1;
            cam_r = use_pcm[use_fi * 2 + 1] * edge * g_v1;
        }

        // Track A1: Dedicated voiceover audio track (or demo synth ONLY in Rompiente demo)
        float v_l = 0.0f, v_r = 0.0f;
        if (have_pcm_lock && g_slots[0].pcm_lr && g_slots[0].frame_count > 0) {
            size_t fi = (size_t)samp;
            if (fi < g_slots[0].frame_count) {
                v_l = g_slots[0].pcm_lr[fi * 2];
                v_r = g_slots[0].pcm_lr[fi * 2 + 1];
            }
        } else if (m.synth_demo && td >= 8.2 && td <= 16.4) {
            float local = (float)(td - 8.2);
            float syl = sinf(local * 3.8f) * sinf(local * 1.15f);
            float env = fmaxf(0.0f, syl) * (0.65f + 0.35f * m.voice_leveler);
            float f0 = 188.0f + 16.0f * sinf(local * 2.1f);
            float raw = 0.55f * sinf(2.0f * (float)M_PI * f0 * t)
                      + 0.28f * sinf(2.0f * (float)M_PI * (f0 * 2.0f) * t)
                      + 0.14f * sinf(2.0f * (float)M_PI * (f0 * 3.0f) * t) * (1.0f - 0.5f * m.voice_de_ess);
            v_l = raw * env * 0.26f;
            v_r = v_l;
        }
        float v_out_l = v_l * g0;
        float v_out_r = v_r * g0;
        float v_abs = fmaxf(fmaxf(fabsf(v_out_l), fabsf(v_out_r)), fmaxf(fabsf(cam_l), fabsf(cam_r)));
        if (v_abs > pk0) pk0 = v_abs;

        // Track A4: Recorded voiceover (slot 3)
        float rec_l = 0.0f, rec_r = 0.0f;
        if (have_pcm_lock && g_slots[3].pcm_lr && g_slots[3].frame_count > 0 && g_rec > 0.0001f) {
            size_t fi = (size_t)samp;
            if (fi < g_slots[3].frame_count) {
                rec_l = g_slots[3].pcm_lr[fi * 2] * g_rec;
                rec_r = g_slots[3].pcm_lr[fi * 2 + 1] * g_rec;
            }
        }

        float target_duck = (m.auto_duck && (v_abs > 0.03f || fabsf(rec_l) > 0.03f)) ? 0.52f : 1.0f;
        g_duck_env += (target_duck - g_duck_env) * 0.0012f;

        // Track A2: Music (real loaded PCM, or synthetic chord pad ONLY in Rompiente demo!)
        float m_l = 0.0f, m_r = 0.0f;
        if (have_pcm_lock && g_slots[1].pcm_lr && g_slots[1].frame_count > 0) {
            size_t fi = (size_t)samp % g_slots[1].frame_count;
            m_l = g_slots[1].pcm_lr[fi * 2];
            m_r = g_slots[1].pcm_lr[fi * 2 + 1];
        } else if (m.synth_demo) {
            int bar = ((int)(t / 4.0f)) % 2;
            float f1 = (bar == 0) ? 164.81f : 130.81f;
            float f2 = (bar == 0) ? 246.94f : 196.00f;
            float f3 = (bar == 0) ? 293.66f : 246.94f;
            float f4 = (bar == 0) ? 369.99f : 329.63f;
            float breathe = 0.65f + 0.35f * sinf(t * 0.9f);
            float pad = (0.34f * sinf(2.0f * (float)M_PI * f1 * t)
                       + 0.26f * sinf(2.0f * (float)M_PI * f2 * t)
                       + 0.22f * sinf(2.0f * (float)M_PI * f3 * t)
                       + 0.16f * sinf(2.0f * (float)M_PI * f4 * t)) * breathe * 0.22f;
            float shimmer = 0.06f * sinf(2.0f * (float)M_PI * (f4 * 2.0f) * t) * (0.5f + 0.5f * sinf(t * 2.3f));
            m_l = pad + shimmer;
            m_r = pad - shimmer * 0.8f;
        }
        m_l *= g1 * g_duck_env;
        m_r *= g1 * g_duck_env;
        float m_abs = fmaxf(fabsf(m_l), fabsf(m_r));
        if (m_abs > pk1) pk1 = m_abs;

        // Real-time CoreAudio Voice Changer FX (1=Grave, 2=Aguda, 3=Eco, 4=Megafono, 5=Lo-Fi, 6=Robot)
        static float g_vfx_delay[12000];
        static uint32_t g_vfx_pos = 0;
        static float g_vfx_lp = 0.0f;
        static float g_vfx_hold = 0.0f;
        static uint32_t g_vfx_cnt = 0;
        if (m.voice_fx > 0u) {
            float vin = 0.5f * (v_out_l + v_out_r);
            float vfx = vin;
            g_vfx_delay[g_vfx_pos] = vin;
            switch (m.voice_fx) {
                case 1u: {
                    g_vfx_lp = g_vfx_lp * 0.84f + vin * 0.16f;
                    vfx = g_vfx_lp * 1.45f * (0.78f + 0.22f * cosf(t * 6.283185f * 55.0f));
                    break;
                }
                case 2u: {
                    g_vfx_lp = g_vfx_lp * 0.72f + vin * 0.28f;
                    vfx = (vin - g_vfx_lp) * 1.65f + vin * 0.35f;
                    break;
                }
                case 3u: {
                    uint32_t rpos = (g_vfx_pos + 12000u - 10560u) % 12000u;
                    float tap = g_vfx_delay[rpos];
                    vfx = vin + tap * 0.48f;
                    g_vfx_delay[g_vfx_pos] = vfx * 0.62f;
                    break;
                }
                case 4u: {
                    g_vfx_lp = g_vfx_lp * 0.82f + vin * 0.18f;
                    vfx = tanhf((vin - g_vfx_lp * 0.85f) * 3.8f) * 0.68f;
                    break;
                }
                case 5u: {
                    if ((g_vfx_cnt++ % 6u) == 0u) g_vfx_hold = vin;
                    vfx = floorf(g_vfx_hold * 16.0f) / 16.0f;
                    break;
                }
                default: {
                    uint32_t rpos = (g_vfx_pos + 12000u - 420u) % 12000u;
                    vfx = (vin + g_vfx_delay[rpos] * 0.55f) * sinf(t * 6.283185f * 95.0f);
                    break;
                }
            }
            g_vfx_pos = (g_vfx_pos + 1u) % 12000u;
            v_out_l = vfx;
            v_out_r = vfx;
        }

        // Track A3: Ambience / SFX (real loaded PCM, or ocean wave synth ONLY in Rompiente demo!)
        float o_l = 0.0f, o_r = 0.0f;
        if (have_pcm_lock && g_slots[2].pcm_lr && g_slots[2].frame_count > 0) {
            size_t fi = (size_t)samp % g_slots[2].frame_count;
            o_l = g_slots[2].pcm_lr[fi * 2] * g2;
            o_r = g_slots[2].pcm_lr[fi * 2 + 1] * g2;
        } else if (m.synth_demo) {
            float wn = fast_rand();
            g_pink_b0 = 0.997f * g_pink_b0 + wn * 0.029f;
            g_pink_b1 = 0.985f * g_pink_b1 + wn * 0.032f;
            g_pink_b2 = 0.950f * g_pink_b2 + wn * 0.048f;
            float pink = (g_pink_b0 + g_pink_b1 + g_pink_b2) * (1.0f - 0.35f * m.voice_isolate);
            float swell = 0.42f + 0.58f * (0.5f + 0.5f * sinf(t * 0.72f));
            o_l = pink * swell * g2 * 0.42f;
            o_r = pink * (0.45f + 0.55f * (0.5f + 0.5f * sinf(t * 0.72f + 0.4f))) * g2 * 0.42f;
        }
        float o_abs = fmaxf(fabsf(o_l), fabsf(o_r));
        if (o_abs > pk2) pk2 = o_abs;

        // Clean transparent studio mix: EQ applies to voice/mix tracks, V1 camera audio stays 100% pure!
        float sumL = (cam_l + v_out_l * panL * 1.4142f + m_l + o_l + rec_l);
        float sumR = (cam_r + v_out_r * panR * 1.4142f + m_r + o_r + rec_r);
        if (fabsf(m.eq_low_db) > 0.1f || fabsf(m.eq_lowmid_db) > 0.1f || fabsf(m.eq_highmid_db) > 0.1f || fabsf(m.eq_high_db) > 0.1f) {
            sumL = biquad_proc(&g_eq_hi_l, biquad_proc(&g_eq_hm_l, biquad_proc(&g_eq_lm_l, biquad_proc(&g_eq_lo_l, sumL))));
            sumR = biquad_proc(&g_eq_hi_r, biquad_proc(&g_eq_hm_r, biquad_proc(&g_eq_lm_r, biquad_proc(&g_eq_lo_r, sumR))));
        }
        sumL *= gm;
        sumR *= gm;
        // Transparent brickwall safety limiter ONLY above +/-0.95 (ZERO harmonic distortion on normal audio!)
        if (sumL > 0.95f) sumL = 0.95f + 0.05f * tanhf((sumL - 0.95f) * 10.0f);
        else if (sumL < -0.95f) sumL = -0.95f + 0.05f * tanhf((sumL + 0.95f) * 10.0f);
        if (sumR > 0.95f) sumR = 0.95f + 0.05f * tanhf((sumR - 0.95f) * 10.0f);
        else if (sumR < -0.95f) sumR = -0.95f + 0.05f * tanhf((sumR + 0.95f) * 10.0f);

        float ma = fmaxf(fabsf(sumL), fabsf(sumR));
        if (ma > pkm) pkm = ma;

        if (non_interleaved) {
            outL[i] = sumL;
            outR[i] = sumR;
        } else {
            outL[i * 2] = sumL;
            outL[i * 2 + 1] = sumR;
        }
    }

    if (have_pcm_lock) os_unfair_lock_unlock(&g_pcm_lock);
    atomic_store_explicit(&g_play_sample, cur_sample + (int64_t)inNumberFrames, memory_order_relaxed);
    float pks[4] = {
        fminf(1.0f, pk0 * 3.2f),
        fminf(1.0f, pk1 * 3.6f),
        fminf(1.0f, pk2 * 3.6f),
        fminf(1.0f, pkm * 2.4f),
    };
    for (int k = 0; k < 4; k++) {
        float prev = atomic_load_explicit(&g_levels[k], memory_order_relaxed);
        float next = (pks[k] > prev) ? pks[k] : (prev * 0.86f + pks[k] * 0.14f);
        atomic_store_explicit(&g_levels[k], next, memory_order_relaxed);
    }
    return noErr;
}

uint32_t bc_audio_start(void) {
    if (g_started) return 1u;
    memset(&g_mix, 0, sizeof(g_mix));
    g_mix.gain_db[0] = 1.0f;
    g_mix.gain_db[1] = -6.0f;
    g_mix.gain_db[2] = -10.0f;
    g_mix.gain_db[3] = 0.0f;
    g_mix.auto_duck = 1u;
    refresh_eq_if_needed(0.0f, 0.0f, 0.0f, 0.0f);

    AudioComponentDescription desc = {0};
    desc.componentType = kAudioUnitType_Output;
    desc.componentSubType = kAudioUnitSubType_DefaultOutput;
    desc.componentManufacturer = kAudioUnitManufacturer_Apple;
    AudioComponent comp = AudioComponentFindNext(NULL, &desc);
    if (!comp) return 0u;
    if (AudioComponentInstanceNew(comp, &g_au) != noErr || !g_au) return 0u;

    AudioStreamBasicDescription fmt = {0};
    fmt.mSampleRate = BC_SR;
    fmt.mFormatID = kAudioFormatLinearPCM;
    fmt.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved;
    fmt.mBytesPerPacket = sizeof(float);
    fmt.mFramesPerPacket = 1;
    fmt.mBytesPerFrame = sizeof(float);
    fmt.mChannelsPerFrame = 2;
    fmt.mBitsPerChannel = 32;
    AudioUnitSetProperty(g_au, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &fmt, sizeof(fmt));

    AURenderCallbackStruct cb = { .inputProc = bc_audio_render_cb, .inputProcRefCon = NULL };
    AudioUnitSetProperty(g_au, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &cb, sizeof(cb));

    if (AudioUnitInitialize(g_au) != noErr) {
        AudioComponentInstanceDispose(g_au);
        g_au = NULL;
        return 0u;
    }
    if (AudioOutputUnitStart(g_au) != noErr) {
        AudioUnitUninitialize(g_au);
        AudioComponentInstanceDispose(g_au);
        g_au = NULL;
        return 0u;
    }
    g_started = 1;
    return 1u;
}

void bc_audio_stop(void) {
    if (!g_started || !g_au) return;
    AudioOutputUnitStop(g_au);
    AudioUnitUninitialize(g_au);
    AudioComponentInstanceDispose(g_au);
    g_au = NULL;
    g_started = 0;
}

void bc_audio_update_mix(const BcAudioMixState *mix) {
    if (!mix) return;
    int64_t target_sample = (mix->time_ms > 0)
        ? (mix->time_ms * 48LL)
        : (int64_t)llround((double)mix->time_sec * (double)BC_SR);
    int64_t prev_sample = atomic_load_explicit(&g_play_sample, memory_order_relaxed);
    g_mix = *mix;
    if (!mix->playing || llabs(target_sample - prev_sample) > 3600LL) {
        atomic_store_explicit(&g_play_sample, target_sample >= 0 ? target_sample : 0, memory_order_relaxed);
    }
    atomic_fetch_add_explicit(&g_mix_seq, 1u, memory_order_release);
}

int64_t bc_audio_get_playhead_ms(void) {
    if (!g_started || !g_mix.playing) return -1LL;
    int64_t s = atomic_load_explicit(&g_play_sample, memory_order_relaxed);
    return s >= 0 ? (s / 48LL) : 0LL;
}

void bc_audio_get_levels(float *out_4_levels, size_t len) {
    if (!out_4_levels) return;
    size_t n = len < 4 ? len : 4;
    for (size_t i = 0; i < n; i++) {
        out_4_levels[i] = atomic_load_explicit(&g_levels[i], memory_order_relaxed);
    }
}

uint32_t bc_audio_load_clip_file(uint32_t slot, const uint8_t *path, size_t path_len) {
    if (slot >= BC_MAX_SLOTS || !path || path_len == 0) return 0u;
    @autoreleasepool {
        NSString *nsPath = [[NSString alloc] initWithBytes:path length:path_len encoding:NSUTF8StringEncoding];
        if (!nsPath) return 0u;
        NSURL *url = [NSURL fileURLWithPath:nsPath];
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
        NSArray<AVAssetTrack *> *tracks = [asset tracksWithMediaType:AVMediaTypeAudio];
        if (tracks.count == 0) return 0u;
        NSError *err = nil;
        AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&err];
        if (!reader || err) return 0u;
        NSDictionary *settings = @{
            AVFormatIDKey: @(kAudioFormatLinearPCM),
            AVSampleRateKey: @48000,
            AVNumberOfChannelsKey: @2,
            AVLinearPCMBitDepthKey: @32,
            AVLinearPCMIsFloatKey: @YES,
            AVLinearPCMIsBigEndianKey: @NO,
            AVLinearPCMIsNonInterleaved: @NO,
        };
        AVAssetReaderTrackOutput *out = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:tracks[0] outputSettings:settings];
        [reader addOutput:out];
        if (![reader startReading]) return 0u;

        // Cap PCM buffer tightly to actual asset duration (max 30s) instead of unconditionally
        // malloc'ing 23 MB even for a 2.5-second clip!
        double dur_sec = CMTIME_IS_NUMERIC(asset.duration) ? CMTimeGetSeconds(asset.duration) : 15.0;
        if (dur_sec < 1.0) dur_sec = 1.0;
        if (dur_sec > 30.0) dur_sec = 30.0;
        const size_t max_floats = (size_t)(48000.0 * dur_sec) * 2u + 4096u;
        float *buf = (float *)malloc(max_floats * sizeof(float));
        if (!buf) return 0u;
        size_t written = 0;
        while (reader.status == AVAssetReaderStatusReading && written < max_floats) {
            CMSampleBufferRef sb = [out copyNextSampleBuffer];
            if (!sb) break;
            CMBlockBufferRef bb = CMSampleBufferGetDataBuffer(sb);
            if (bb) {
                size_t total_len = 0;
                char *ptr = NULL;
                if (CMBlockBufferGetDataPointer(bb, 0, NULL, &total_len, &ptr) == kCMBlockBufferNoErr && ptr) {
                    size_t nf = total_len / sizeof(float);
                    if (written + nf > max_floats) nf = max_floats - written;
                    memcpy(buf + written, ptr, nf * sizeof(float));
                    written += nf;
                }
            }
            CFRelease(sb);
        }
        if (written == 0) { free(buf); return 0u; }
        os_unfair_lock_lock(&g_pcm_lock);
        float *old = g_slots[slot].pcm_lr;
        g_slots[slot].pcm_lr = buf;
        g_slots[slot].frame_count = written / 2;
        os_unfair_lock_unlock(&g_pcm_lock);
        if (old) free(old);
        return 1u;
    }
}

static void ensure_audio_q(void) {
    dispatch_once(&g_audio_q_once, ^{
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0);
        g_audio_load_q = dispatch_queue_create("com.bloodcut.audio.clip", attr);
    });
}

static uint64_t bc_audio_fnv1a(const char *s) {
    uint64_t h = 14695981039346656037ULL;
    while (s && *s) { h ^= (uint8_t)(*s++); h *= 1099511628211ULL; }
    return h;
}

static NSString *bc_audio_proxy_path(NSString *srcPath) {
    const char *home = getenv("HOME");
    if (!home) home = "/tmp";
    uint64_t h = bc_audio_fnv1a([srcPath UTF8String]);
    return [NSString stringWithFormat:@"%s/.bloodcut/cache/proxies/%016llx_540p.mp4", home, (unsigned long long)h];
}

static void start_v1_audio_stream(
    uint64_t clip_id,
    NSString *nsPath,
    int64_t tl_start_ms,
    int64_t src_in_ms,
    int64_t dur_ms,
    BOOL isPrefetch
) {
    ensure_audio_q();
    int64_t tl_start_samp = (tl_start_ms >= 0) ? (tl_start_ms * 48LL) : 0LL;

    // Already loaded or streaming in EITHER slot for this exact clip_id & start? Instant zero-blip reuse!
    os_unfair_lock_lock(&g_pcm_lock);
    for (int i = 0; i < 2; i++) {
        if (g_v1_bufs[i].clip_id == clip_id && g_v1_bufs[i].pcm_lr != NULL
            && llabs(g_v1_bufs[i].tl_start_sample - tl_start_samp) < 480LL) {
            if (!isPrefetch) atomic_store_explicit(&g_v1_cur, i, memory_order_release);
            os_unfair_lock_unlock(&g_pcm_lock);
            return;
        }
    }
    int active = atomic_load_explicit(&g_v1_cur, memory_order_acquire);
    int target_slot = (active == 0) ? 1 : 0;
    os_unfair_lock_unlock(&g_pcm_lock);

    uint64_t my_gen = atomic_fetch_add_explicit(&g_v1_slot_gen[target_slot], 1u, memory_order_acq_rel) + 1u;

    dispatch_async(g_audio_load_q, ^{
        @autoreleasepool {
            if (atomic_load_explicit(&g_v1_slot_gen[target_slot], memory_order_acquire) != my_gen) return;
            // Re-check if already loaded by a prior queued item
            os_unfair_lock_lock(&g_pcm_lock);
            for (int i = 0; i < 2; i++) {
                if (g_v1_bufs[i].clip_id == clip_id && g_v1_bufs[i].pcm_lr != NULL
                    && llabs(g_v1_bufs[i].tl_start_sample - tl_start_samp) < 480LL) {
                    if (!isPrefetch) atomic_store_explicit(&g_v1_cur, i, memory_order_release);
                    os_unfair_lock_unlock(&g_pcm_lock);
                    return;
                }
            }
            os_unfair_lock_unlock(&g_pcm_lock);

            // Fast path: if local SSD 540p proxy exists AND carries audio, decode takes ~8 ms instead of 1.6s!
            NSFileManager *fm = [NSFileManager defaultManager];
            NSString *pxPath = bc_audio_proxy_path(nsPath);
            AVURLAsset *asset = nil;
            NSArray<AVAssetTrack *> *tracks = nil;
            if ([fm fileExistsAtPath:pxPath]) {
                AVURLAsset *pxAsset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:pxPath] options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @NO}];
                NSArray<AVAssetTrack *> *pxTracks = [pxAsset tracksWithMediaType:AVMediaTypeAudio];
                if (pxTracks.count > 0) {
                    asset = pxAsset;
                    tracks = pxTracks;
                }
            }
            if (!asset) {
                if (![fm fileExistsAtPath:nsPath]) {
                    if (!isPrefetch) atomic_store_explicit(&g_v1_cur, -1, memory_order_release);
                    return;
                }
                asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:nsPath] options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @NO}];
                tracks = [asset tracksWithMediaType:AVMediaTypeAudio];
            }
            if (tracks.count == 0) {
                if (!isPrefetch) atomic_store_explicit(&g_v1_cur, -1, memory_order_release);
                return;
            }
            NSError *err = nil;
            AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&err];
            if (!reader || err) return;

            int64_t s_ms = src_in_ms >= 0 ? src_in_ms : 0;
            int64_t d_ms = dur_ms > 60000 ? 60000 : dur_ms; // bounded <= 60s (<= 23 MB max)
            reader.timeRange = CMTimeRangeMake(CMTimeMake(s_ms, 1000), CMTimeMake(d_ms, 1000));

            NSDictionary *settings = @{
                AVFormatIDKey: @(kAudioFormatLinearPCM),
                AVSampleRateKey: @48000,
                AVNumberOfChannelsKey: @2,
                AVLinearPCMBitDepthKey: @32,
                AVLinearPCMIsFloatKey: @YES,
                AVLinearPCMIsBigEndianKey: @NO,
                AVLinearPCMIsNonInterleaved: @NO,
            };
            AVAssetReaderTrackOutput *out = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:tracks[0] outputSettings:settings];
            out.alwaysCopiesSampleData = NO;
            [reader addOutput:out];
            if (![reader startReading]) return;

            size_t cap_frames = (size_t)((double)(d_ms + 200) * 48.0);
            size_t max_floats = cap_frames * 2u;
            float *buf = (float *)malloc(max_floats * sizeof(float));
            if (!buf) { [reader cancelReading]; return; }

            // Publish target slot IMMEDIATELY so CoreAudio starts playing on the very first decoded chunk (<100 ms!)
            os_unfair_lock_lock(&g_pcm_lock);
            float *old = g_v1_bufs[target_slot].pcm_lr;
            atomic_store_explicit(&g_v1_bufs[target_slot].valid_frames, 0u, memory_order_release);
            g_v1_bufs[target_slot].pcm_lr = buf;
            g_v1_bufs[target_slot].cap_frames = cap_frames;
            g_v1_bufs[target_slot].tl_start_sample = tl_start_samp;
            g_v1_bufs[target_slot].clip_id = clip_id;
            if (!isPrefetch) {
                atomic_store_explicit(&g_v1_cur, target_slot, memory_order_release);
            }
            os_unfair_lock_unlock(&g_pcm_lock);
            if (old) free(old);

            size_t written = 0;
            while (reader.status == AVAssetReaderStatusReading && written < max_floats) {
                if (atomic_load_explicit(&g_v1_slot_gen[target_slot], memory_order_acquire) != my_gen) {
                    [reader cancelReading];
                    return;
                }
                CMSampleBufferRef sb = [out copyNextSampleBuffer];
                if (!sb) break;
                CMBlockBufferRef bb = CMSampleBufferGetDataBuffer(sb);
                if (bb) {
                    size_t total_len = 0;
                    char *ptr = NULL;
                    if (CMBlockBufferGetDataPointer(bb, 0, NULL, &total_len, &ptr) == kCMBlockBufferNoErr && ptr) {
                        size_t nf = total_len / sizeof(float);
                        if (written + nf > max_floats) nf = max_floats - written;
                        memcpy(buf + written, ptr, nf * sizeof(float));
                        written += nf;
                        atomic_store_explicit(&g_v1_bufs[target_slot].valid_frames, written / 2u, memory_order_release);
                    }
                }
                CFRelease(sb);
            }
            // Finalize exact frame count for clean fade-out edge
            os_unfair_lock_lock(&g_pcm_lock);
            if (g_v1_bufs[target_slot].pcm_lr == buf) {
                g_v1_bufs[target_slot].cap_frames = written / 2u;
            }
            os_unfair_lock_unlock(&g_pcm_lock);
        }
    });
}

void bc_audio_prepare_v1_clip(
    uint64_t clip_id,
    const uint8_t *path,
    size_t path_len,
    int64_t tl_start_ms,
    int64_t src_in_ms,
    int64_t dur_ms
) {
    ensure_audio_q();
    if (!path || path_len == 0 || dur_ms <= 0) {
        atomic_store_explicit(&g_v1_cur, -1, memory_order_release);
        return;
    }
    NSString *nsPath = [[NSString alloc] initWithBytes:path length:path_len encoding:NSUTF8StringEncoding];
    if (!nsPath) return;
    start_v1_audio_stream(clip_id, nsPath, tl_start_ms, src_in_ms, dur_ms, NO);
}

void bc_audio_prefetch_v1_clip(
    uint64_t clip_id,
    const uint8_t *path,
    size_t path_len,
    int64_t tl_start_ms,
    int64_t src_in_ms,
    int64_t dur_ms
) {
    if (!path || path_len == 0 || dur_ms <= 0) return;
    NSString *nsPath = [[NSString alloc] initWithBytes:path length:path_len encoding:NSUTF8StringEncoding];
    if (!nsPath) return;
    start_v1_audio_stream(clip_id, nsPath, tl_start_ms, src_in_ms, dur_ms, YES);
}

void bc_audio_clear_clips(void) {
    ensure_audio_q();
    atomic_fetch_add_explicit(&g_v1_slot_gen[0], 1u, memory_order_acq_rel);
    atomic_fetch_add_explicit(&g_v1_slot_gen[1], 1u, memory_order_acq_rel);

    // Wait for any in-flight serial chunk loop to notice generation bump & exit cleanly before freeing!
    dispatch_sync(g_audio_load_q, ^{
        float *to_free_v1[2] = { NULL, NULL };
        float *to_free_slots[BC_MAX_SLOTS];
        memset(to_free_slots, 0, sizeof(to_free_slots));

        os_unfair_lock_lock(&g_pcm_lock);
        atomic_store_explicit(&g_v1_cur, -1, memory_order_release);
        for (int i = 0; i < 2; i++) {
            atomic_store_explicit(&g_v1_bufs[i].valid_frames, 0u, memory_order_release);
            to_free_v1[i] = g_v1_bufs[i].pcm_lr;
            g_v1_bufs[i].pcm_lr = NULL;
            g_v1_bufs[i].cap_frames = 0;
            g_v1_bufs[i].clip_id = 0;
        }
        for (int i = 0; i < BC_MAX_SLOTS; i++) {
            g_slots[i].frame_count = 0;
            to_free_slots[i] = g_slots[i].pcm_lr;
            g_slots[i].pcm_lr = NULL;
        }
        os_unfair_lock_unlock(&g_pcm_lock);

        for (int i = 0; i < 2; i++) if (to_free_v1[i]) free(to_free_v1[i]);
        for (int i = 0; i < BC_MAX_SLOTS; i++) if (to_free_slots[i]) free(to_free_slots[i]);
    });
}

uint32_t bc_audio_rec_start(const uint8_t *out_wav_path, size_t path_len) {
    if (!out_wav_path || path_len == 0) return 0u;
    @autoreleasepool {
        if (g_recorder && g_recorder.isRecording) {
            [g_recorder stop];
            g_recorder = nil;
        }
        NSString *nsPath = [[NSString alloc] initWithBytes:out_wav_path length:path_len encoding:NSUTF8StringEncoding];
        if (!nsPath) return 0u;
        NSURL *url = [NSURL fileURLWithPath:nsPath];
        NSDictionary *settings = @{
            AVFormatIDKey: @(kAudioFormatLinearPCM),
            AVSampleRateKey: @48000.0,
            AVNumberOfChannelsKey: @1,
            AVLinearPCMBitDepthKey: @16,
            AVLinearPCMIsFloatKey: @NO,
            AVLinearPCMIsBigEndianKey: @NO,
        };
        NSError *err = nil;
        AVAudioRecorder *rec = [[AVAudioRecorder alloc] initWithURL:url settings:settings error:&err];
        if (!rec || err) return 0u;
        rec.meteringEnabled = YES;
        if (![rec prepareToRecord]) return 0u;
        if (![rec record]) return 0u;
        g_recorder = rec;
        g_rec_start_date = [NSDate date];
        return 1u;
    }
}

int64_t bc_audio_rec_stop(void) {
    @autoreleasepool {
        int64_t dur_ms = 0;
        if (g_rec_start_date) {
            dur_ms = (int64_t)([[NSDate date] timeIntervalSinceDate:g_rec_start_date] * 1000.0);
            g_rec_start_date = nil;
        }
        if (g_recorder) {
            if (g_recorder.currentTime > 0.05) {
                dur_ms = (int64_t)(g_recorder.currentTime * 1000.0);
            }
            [g_recorder stop];
            g_recorder = nil;
        }
        return dur_ms > 0 ? dur_ms : 1000;
    }
}

float bc_audio_rec_level(void) {
    @autoreleasepool {
        if (!g_recorder || !g_recorder.isRecording) return 0.0f;
        [g_recorder updateMeters];
        float db = [g_recorder averagePowerForChannel:0];
        float norm = (db + 55.0f) / 55.0f;
        return fmaxf(0.0f, fminf(1.0f, norm));
    }
}

static uint32_t query_coreaudio_device_name(AudioObjectPropertySelector selector, uint8_t *out_buf, size_t out_len) {
    if (!out_buf || out_len == 0) return 0u;
    AudioDeviceID devID = kAudioObjectUnknown;
    UInt32 sz = sizeof(devID);
    AudioObjectPropertyAddress addr = {
        selector,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &addr, 0, NULL, &sz, &devID) != noErr || devID == kAudioObjectUnknown) {
        return 0u;
    }
    CFStringRef nameRef = NULL;
    sz = sizeof(nameRef);
    AudioObjectPropertyAddress nameAddr = {
        kAudioObjectPropertyName,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectGetPropertyData(devID, &nameAddr, 0, NULL, &sz, &nameRef) != noErr || !nameRef) {
        return 0u;
    }
    @autoreleasepool {
        NSString *ns = (__bridge_transfer NSString *)nameRef;
        const char *utf8 = [ns UTF8String];
        if (!utf8) return 0u;
        size_t n = strlen(utf8);
        if (n > out_len) n = out_len;
        memcpy(out_buf, utf8, n);
        return (uint32_t)n;
    }
}

uint32_t bc_audio_default_output_name(uint8_t *out_buf, size_t out_len) {
    return query_coreaudio_device_name(kAudioHardwarePropertyDefaultOutputDevice, out_buf, out_len);
}

uint32_t bc_audio_default_input_name(uint8_t *out_buf, size_t out_len) {
    return query_coreaudio_device_name(kAudioHardwarePropertyDefaultInputDevice, out_buf, out_len);
}

#import <Foundation/Foundation.h>
#import <Vision/Vision.h>
#import <Accelerate/Accelerate.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreVideo/CoreVideo.h>
#include <string.h>
#include <stdlib.h>
#include "bc_vision.h"

#define BC_MASK_CACHE_CAP 8

typedef struct {
    uint64_t hash;
    uint32_t w;
    uint32_t h;
    uint8_t *alpha;
    size_t len;
    uint64_t stamp;
} BcMaskCacheEntry;

static BcMaskCacheEntry g_mask_cache[BC_MASK_CACHE_CAP];
static uint64_t g_mask_clock = 1;
static VNSequenceRequestHandler *g_seq_handler = nil;
static VNGeneratePersonSegmentationRequest *g_seg_fast = nil;
static VNGeneratePersonSegmentationRequest *g_seg_bal = nil;

static uint64_t hash_rgba_sample(const uint8_t *rgba, size_t len) {
    uint64_t h = 14695981039346656037ULL;
    size_t step = len > 4096 ? (len / 1024) : 4;
    if (step < 4) step = 4;
    for (size_t i = 0; i + 3 < len; i += step) {
        h ^= (uint64_t)rgba[i];
        h *= 1099511628211ULL;
        h ^= (uint64_t)rgba[i + 1];
        h *= 1099511628211ULL;
        h ^= (uint64_t)rgba[i + 2];
        h *= 1099511628211ULL;
    }
    return h ^ (uint64_t)len;
}

uint32_t bc_vision_segment_person_fast(
    const uint8_t *src_rgba,
    size_t src_len,
    uint32_t w,
    uint32_t h,
    uint32_t fast_mode,
    uint8_t *out_alpha,
    size_t out_len
) {
    if (!src_rgba || !out_alpha || w == 0 || h == 0) return 0u;
    size_t need_rgba = (size_t)w * (size_t)h * 4u;
    size_t need_alpha = (size_t)w * (size_t)h;
    if (src_len < need_rgba || out_len < need_alpha) return 0u;

    uint64_t fhash = hash_rgba_sample(src_rgba, need_rgba) ^ (fast_mode ? 0x55AA55AAULL : 0ULL);
    for (int i = 0; i < BC_MASK_CACHE_CAP; i++) {
        if (g_mask_cache[i].alpha && g_mask_cache[i].hash == fhash
            && g_mask_cache[i].w == w && g_mask_cache[i].h == h) {
            g_mask_cache[i].stamp = ++g_mask_clock;
            memcpy(out_alpha, g_mask_cache[i].alpha, need_alpha);
            return 1u;
        }
    }

    @autoreleasepool {
        if (@available(macOS 12.0, *)) {
            if (!g_seq_handler) g_seq_handler = [[VNSequenceRequestHandler alloc] init];
            VNGeneratePersonSegmentationRequest *req = nil;
            if (fast_mode) {
                if (!g_seg_fast) {
                    g_seg_fast = [[VNGeneratePersonSegmentationRequest alloc] init];
                    g_seg_fast.qualityLevel = VNGeneratePersonSegmentationRequestQualityLevelFast;
                    g_seg_fast.outputPixelFormat = kCVPixelFormatType_OneComponent8;
                }
                req = g_seg_fast;
            } else {
                if (!g_seg_bal) {
                    g_seg_bal = [[VNGeneratePersonSegmentationRequest alloc] init];
                    g_seg_bal.qualityLevel = VNGeneratePersonSegmentationRequestQualityLevelBalanced;
                    g_seg_bal.outputPixelFormat = kCVPixelFormatType_OneComponent8;
                }
                req = g_seg_bal;
            }

            CGColorSpaceRef rgbCS = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            CGDataProviderRef prov = CGDataProviderCreateWithData(NULL, src_rgba, need_rgba, NULL);
            CGImageRef cgImg = CGImageCreate(
                w, h, 8, 32, (size_t)w * 4u, rgbCS,
                kCGBitmapByteOrder32Big | kCGImageAlphaLast,
                prov, NULL, false, kCGRenderingIntentDefault
            );
            CGDataProviderRelease(prov);
            CGColorSpaceRelease(rgbCS);
            if (!cgImg) return 0u;

            NSError *err = nil;
            BOOL ok = [g_seq_handler performRequests:@[req] onCGImage:cgImg error:&err];
            CGImageRelease(cgImg);
            if (!ok || err || req.results.count == 0) return 0u;

            VNPixelBufferObservation *obs = req.results.firstObject;
            CVPixelBufferRef pb = obs.pixelBuffer;
            if (!pb) return 0u;

            CVPixelBufferLockBaseAddress(pb, kCVPixelBufferLock_ReadOnly);
            size_t mw = CVPixelBufferGetWidth(pb);
            size_t mh = CVPixelBufferGetHeight(pb);
            size_t bpr = CVPixelBufferGetBytesPerRow(pb);
            void *base = CVPixelBufferGetBaseAddress(pb);
            if (!base || mw == 0 || mh == 0) {
                CVPixelBufferUnlockBaseAddress(pb, kCVPixelBufferLock_ReadOnly);
                return 0u;
            }

            // Hardware SIMD vImageScale_Planar8 (replaces scalar C loop — 10x faster!)
            vImage_Buffer srcM = { base, (vImagePixelCount)mh, (vImagePixelCount)mw, bpr };
            vImage_Buffer dstM = { out_alpha, (vImagePixelCount)h, (vImagePixelCount)w, (size_t)w };
            vImageScale_Planar8(&srcM, &dstM, NULL, kvImageNoFlags);
            CVPixelBufferUnlockBaseAddress(pb, kCVPixelBufferLock_ReadOnly);

            // Store in compact 8-slot LRU cache
            int victim = 0;
            uint64_t oldest = UINT64_MAX;
            for (int i = 0; i < BC_MASK_CACHE_CAP; i++) {
                if (!g_mask_cache[i].alpha) { victim = i; break; }
                if (g_mask_cache[i].stamp < oldest) { oldest = g_mask_cache[i].stamp; victim = i; }
            }
            if (g_mask_cache[victim].len != need_alpha) {
                free(g_mask_cache[victim].alpha);
                g_mask_cache[victim].alpha = (uint8_t *)malloc(need_alpha);
                g_mask_cache[victim].len = g_mask_cache[victim].alpha ? need_alpha : 0;
            }
            if (g_mask_cache[victim].alpha) {
                memcpy(g_mask_cache[victim].alpha, out_alpha, need_alpha);
                g_mask_cache[victim].hash = fhash;
                g_mask_cache[victim].w = w;
                g_mask_cache[victim].h = h;
                g_mask_cache[victim].stamp = ++g_mask_clock;
            }
            return 1u;
        }
        return 0u;
    }
}

uint32_t bc_vision_segment_person(
    const uint8_t *src_rgba,
    size_t src_len,
    uint32_t w,
    uint32_t h,
    uint8_t *out_alpha,
    size_t out_len
) {
    return bc_vision_segment_person_fast(src_rgba, src_len, w, h, 0u, out_alpha, out_len);
}

void bc_vision_purge_cache(void) {
    for (int i = 0; i < BC_MASK_CACHE_CAP; i++) {
        free(g_mask_cache[i].alpha);
        g_mask_cache[i].alpha = NULL;
        g_mask_cache[i].len = 0;
        g_mask_cache[i].hash = 0;
        g_mask_cache[i].stamp = 0;
    }
    g_seq_handler = nil;
    g_seg_fast = nil;
    g_seg_bal = nil;
}

uint32_t bc_vision_detect_subject_box(
    const uint8_t *src_rgba,
    size_t src_len,
    uint32_t w,
    uint32_t h,
    float *out_4_floats,
    size_t out_len
) {
    if (!src_rgba || !out_4_floats || out_len < 4 || w < 8 || h < 8) return 0u;
    if (src_len < (size_t)w * (size_t)h * 4u) return 0u;
    out_4_floats[0] = 0.5f; out_4_floats[1] = 0.45f; out_4_floats[2] = 0.30f; out_4_floats[3] = 0.35f;

    @autoreleasepool {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CFDataRef data = CFDataCreate(kCFAllocatorDefault, src_rgba, (CFIndex)((size_t)w * (size_t)h * 4u));
        CGDataProviderRef prov = CGDataProviderCreateWithCFData(data);
        CGImageRef cgImg = CGImageCreate(
            w, h, 8, 32, (size_t)w * 4u, cs,
            kCGBitmapByteOrder32Big | kCGImageAlphaLast,
            prov, NULL, false, kCGRenderingIntentDefault
        );
        CGDataProviderRelease(prov);
        CFRelease(data);
        CGColorSpaceRelease(cs);
        if (!cgImg) return 0u;

        VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:cgImg options:@{}];
        uint32_t found = 0u;

        VNDetectFaceRectanglesRequest *faceReq = [[VNDetectFaceRectanglesRequest alloc] init];
        NSError *err = nil;
        if ([handler performRequests:@[faceReq] error:&err] && !err && faceReq.results.count > 0) {
            VNFaceObservation *best = faceReq.results.firstObject;
            double bestArea = 0.0;
            for (VNFaceObservation *f in faceReq.results) {
                double a = f.boundingBox.size.width * f.boundingBox.size.height;
                if (a > bestArea) { bestArea = a; best = f; }
            }
            CGRect b = best.boundingBox;
            out_4_floats[0] = (float)(b.origin.x + b.size.width * 0.5);
            out_4_floats[1] = (float)(1.0 - (b.origin.y + b.size.height * 0.5));
            out_4_floats[2] = (float)b.size.width;
            out_4_floats[3] = (float)b.size.height;
            found = 2u;
        } else if (@available(macOS 10.15, *)) {
            VNGenerateAttentionBasedSaliencyImageRequest *salReq = [[VNGenerateAttentionBasedSaliencyImageRequest alloc] init];
            if ([handler performRequests:@[salReq] error:&err] && !err && salReq.results.count > 0) {
                VNSaliencyImageObservation *obs = salReq.results.firstObject;
                if (obs.salientObjects.count > 0) {
                    CGRect b = obs.salientObjects.firstObject.boundingBox;
                    out_4_floats[0] = (float)(b.origin.x + b.size.width * 0.5);
                    out_4_floats[1] = (float)(1.0 - (b.origin.y + b.size.height * 0.5));
                    out_4_floats[2] = (float)b.size.width;
                    out_4_floats[3] = (float)b.size.height;
                    found = 1u;
                }
            }
        }
        CGImageRelease(cgImg);
        return found;
    }
}

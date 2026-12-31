#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#include "bc_fonts.h"
#include <string.h>
#include <math.h>

static NSArray<NSString *> *g_bc_font_families = nil;
static dispatch_once_t g_bc_fonts_once;

static void bc_ensure_fonts_loaded(void) {
    dispatch_once(&g_bc_fonts_once, ^{
        @autoreleasepool {
            CFArrayRef raw = CTFontManagerCopyAvailableFontFamilyNames();
            NSMutableSet<NSString *> *uniq = [NSMutableSet set];
            if (raw) {
                NSArray *arr = (__bridge_transfer NSArray *)raw;
                for (id item in arr) {
                    if ([item isKindOfClass:[NSString class]]) {
                        NSString *s = (NSString *)item;
                        // Filter private internal dot-prefixed Apple UI families
                        if (s.length > 0 && ![s hasPrefix:@"."]) {
                            [uniq addObject:s];
                        }
                    }
                }
            }
            NSArray<NSString *> *sorted = [[uniq allObjects] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
            g_bc_font_families = sorted ?: @[@"Helvetica Neue", @"Menlo", @"Georgia"];
        }
    });
}

uint32_t bc_fonts_count(void) {
    bc_ensure_fonts_loaded();
    return (uint32_t)g_bc_font_families.count;
}

uint32_t bc_fonts_name_at(uint32_t idx, uint8_t *out_buf, uint32_t cap) {
    bc_ensure_fonts_loaded();
    if (!out_buf || cap == 0 || idx >= g_bc_font_families.count) return 0;
    @autoreleasepool {
        NSString *name = g_bc_font_families[idx];
        const char *utf8 = [name UTF8String];
        if (!utf8) return 0;
        size_t n = strlen(utf8);
        if (n > cap) n = cap;
        memcpy(out_buf, utf8, n);
        return (uint32_t)n;
    }
}

static CTFontRef bc_create_ctfont(NSString *family, CGFloat size_px) {
    if (size_px < 8.0) size_px = 8.0;
    CTFontRef font = NULL;
    if (family.length > 0) {
        // Prefer Bold/Heavy variant when available for crisp video titles; fall back cleanly to Regular.
        NSDictionary *attrs = @{
            (id)kCTFontFamilyNameAttribute: family,
            (id)kCTFontTraitsAttribute: @{
                (id)kCTFontSymbolicTrait: @(kCTFontTraitBold)
            }
        };
        CTFontDescriptorRef boldDesc = CTFontDescriptorCreateWithAttributes((__bridge CFDictionaryRef)attrs);
        if (boldDesc) {
            CTFontRef cand = CTFontCreateWithFontDescriptor(boldDesc, size_px, NULL);
            CFRelease(boldDesc);
            if (cand) {
                NSString *actualFam = (__bridge_transfer NSString *)CTFontCopyFamilyName(cand);
                if (actualFam && [actualFam caseInsensitiveCompare:family] == NSOrderedSame) {
                    font = cand;
                } else {
                    CFRelease(cand);
                }
            }
        }
        if (!font) {
            NSDictionary *regAttrs = @{ (id)kCTFontFamilyNameAttribute: family };
            CTFontDescriptorRef regDesc = CTFontDescriptorCreateWithAttributes((__bridge CFDictionaryRef)regAttrs);
            if (regDesc) {
                CTFontRef cand = CTFontCreateWithFontDescriptor(regDesc, size_px, NULL);
                CFRelease(regDesc);
                if (cand) font = cand;
            }
        }
    }
    if (!font) {
        font = CTFontCreateWithName(CFSTR("HelveticaNeue-Bold"), size_px, NULL);
    }
    if (!font) {
        font = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, size_px, NULL);
    }
    return font;
}

uint32_t bc_fonts_render_title_rgba8(
    const uint8_t *text_utf8, uint32_t text_len,
    const uint8_t *font_utf8, uint32_t font_len,
    float font_size_px,
    uint32_t align,
    uint32_t color_hex,
    float opacity,
    float y_norm,
    uint32_t clear_buf,
    uint32_t width,
    uint32_t height,
    uint8_t *dst_rgba
) {
    if (!dst_rgba || width < 4 || height < 4) return 0;
    size_t total = (size_t)width * (size_t)height * 4;
    if (clear_buf) {
        memset(dst_rgba, 0, total);
    }
    if (!text_utf8 || text_len == 0 || opacity <= 0.005f) return 1;

    @autoreleasepool {
        NSString *text = [[NSString alloc] initWithBytes:text_utf8 length:text_len encoding:NSUTF8StringEncoding];
        if (!text || text.length == 0) return 1;

        NSString *family = (font_utf8 && font_len > 0)
            ? [[NSString alloc] initWithBytes:font_utf8 length:font_len encoding:NSUTF8StringEncoding]
            : @"Helvetica Neue";

        CGFloat r = ((color_hex >> 16) & 0xFF) / 255.0;
        CGFloat g = ((color_hex >> 8) & 0xFF) / 255.0;
        CGFloat b = (color_hex & 0xFF) / 255.0;
        CGFloat a = fmaxf(0.0f, fminf(1.0f, opacity));

        // Render into a temporary premultiplied RGBA8 bitmap, then unpremultiply or blend cleanly.
        uint8_t *tmp = (uint8_t *)calloc(total, 1);
        if (!tmp) return 0;

        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(
            tmp, width, height, 8, (size_t)width * 4, cs,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big
        );
        if (!ctx) {
            CGColorSpaceRelease(cs);
            free(tmp);
            return 0;
        }

        CGContextSetShouldAntialias(ctx, true);
        CGContextSetAllowsAntialiasing(ctx, true);
        CGContextSetShouldSmoothFonts(ctx, true);

        CTFontRef ctFont = bc_create_ctfont(family, (CGFloat)font_size_px);
        CGColorRef textCol = CGColorCreate(cs, (CGFloat[]){r, g, b, a});
        CGColorRef shadowCol = CGColorCreate(cs, (CGFloat[]){0.0, 0.0, 0.0, 0.42 * a});

        // Subtle broadcast drop shadow so any font stays legible on bright highlights
        CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, -2.0), fmax(2.0, font_size_px * 0.06), shadowCol);

        NSArray<NSString *> *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        CGFloat ascent = CTFontGetAscent(ctFont);
        CGFloat descent = CTFontGetDescent(ctFont);
        CGFloat leading = CTFontGetLeading(ctFont);
        CGFloat lineH = (ascent + descent + leading) * 1.12;
        if (lineH < font_size_px) lineH = font_size_px * 1.12;
        CGFloat totalH = lineH * (CGFloat)lines.count;

        // CoreGraphics origin is bottom-left; y_norm=0 is top, y_norm=1 is bottom
        CGFloat clampedY = fmaxf(0.08f, fminf(0.95f, y_norm));
        CGFloat centerYFromTop = clampedY * (CGFloat)height;
        CGFloat topOfBlockFromBottom = (CGFloat)height - (centerYFromTop - totalH * 0.5);

        CGFloat marginX = (CGFloat)width * 0.05;
        CGFloat availW = (CGFloat)width - marginX * 2.0;

        NSDictionary *strAttrs = @{
            (id)kCTFontAttributeName: (__bridge id)ctFont,
            (id)kCTForegroundColorAttributeName: (__bridge id)textCol
        };

        for (NSUInteger li = 0; li < lines.count; li++) {
            NSString *ln = lines[li];
            if (ln.length == 0) continue;
            NSAttributedString *attrStr = [[NSAttributedString alloc] initWithString:ln attributes:strAttrs];
            CTLineRef ctLine = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)attrStr);
            if (!ctLine) continue;

            double lineW = CTLineGetTypographicBounds(ctLine, NULL, NULL, NULL);
            CGFloat scaleFit = (lineW > availW && lineW > 1.0) ? (availW / (CGFloat)lineW) : 1.0;

            CGFloat drawW = (CGFloat)lineW * scaleFit;
            CGFloat x = marginX;
            if (align == 1) {
                x = ((CGFloat)width - drawW) * 0.5;
            } else if (align == 2) {
                x = (CGFloat)width - marginX - drawW;
            }
            CGFloat baselineY = topOfBlockFromBottom - (CGFloat)li * lineH - ascent;

            CGContextSaveGState(ctx);
            CGContextSetTextMatrix(ctx, CGAffineTransformIdentity);
            CGContextTranslateCTM(ctx, x, baselineY);
            if (scaleFit < 0.999) {
                CGContextScaleCTM(ctx, scaleFit, scaleFit);
            }
            CGContextSetTextPosition(ctx, 0.0, 0.0);
            CTLineDraw(ctLine, ctx);
            CGContextRestoreGState(ctx);
            CFRelease(ctLine);
        }

        CGColorRelease(shadowCol);
        CGColorRelease(textCol);
        CFRelease(ctFont);
        CGContextRelease(ctx);
        CGColorSpaceRelease(cs);

        // Write straight RGBA8 (if clear_buf) or alpha-composite over existing dst_rgba!
        size_t n_px = (size_t)width * (size_t)height;
        if (clear_buf) {
            for (size_t i = 0; i < n_px; i++) {
                size_t o = i * 4;
                uint8_t pa = tmp[o + 3];
                if (pa == 0) {
                    dst_rgba[o] = 0; dst_rgba[o + 1] = 0; dst_rgba[o + 2] = 0; dst_rgba[o + 3] = 0;
                } else {
                    float inv = 255.0f / (float)pa;
                    float ur = tmp[o] * inv;
                    float ug = tmp[o + 1] * inv;
                    float ub = tmp[o + 2] * inv;
                    dst_rgba[o] = (uint8_t)(ur > 255.0f ? 255 : ur);
                    dst_rgba[o + 1] = (uint8_t)(ug > 255.0f ? 255 : ug);
                    dst_rgba[o + 2] = (uint8_t)(ub > 255.0f ? 255 : ub);
                    dst_rgba[o + 3] = pa;
                }
            }
        } else {
            for (size_t i = 0; i < n_px; i++) {
                size_t o = i * 4;
                uint8_t pa = tmp[o + 3];
                if (pa == 0) continue;
                float alpha = (float)pa / 255.0f;
                float inv = 1.0f - alpha;
                float nr = (float)tmp[o] + (float)dst_rgba[o] * inv;
                float ng = (float)tmp[o + 1] + (float)dst_rgba[o + 1] * inv;
                float nb = (float)tmp[o + 2] + (float)dst_rgba[o + 2] * inv;
                dst_rgba[o] = (uint8_t)(nr > 255.0f ? 255 : nr);
                dst_rgba[o + 1] = (uint8_t)(ng > 255.0f ? 255 : ng);
                dst_rgba[o + 2] = (uint8_t)(nb > 255.0f ? 255 : nb);
                dst_rgba[o + 3] = 255;
            }
        }
        free(tmp);
        return 1;
    }
}

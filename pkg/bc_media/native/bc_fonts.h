#ifndef BC_FONTS_H
#define BC_FONTS_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Returns total number of installed font families available on this macOS system.
uint32_t bc_fonts_count(void);

// Copies the UTF-8 font family name at sorted index `idx` into `out_buf` (cap bytes).
// Returns byte length written (0 on out-of-range).
uint32_t bc_fonts_name_at(uint32_t idx, uint8_t *out_buf, uint32_t cap);

// Renders a crisp anti-aliased multi-line title using real macOS CoreText into an RGBA8 buffer.
// `align`: 0=Left, 1=Center, 2=Right. `color_hex`: 0xRRGGBB. `opacity`: 0..1.
// `y_norm`: vertical anchor [0..1] (0=top, 1=bottom).
// If `clear_buf != 0`, clears `dst_rgba` to transparent (0,0,0,0) first; otherwise alpha-blends over existing pixels.
// Returns 1 on success, 0 on failure.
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
);

#ifdef __cplusplus
}
#endif

#endif // BC_FONTS_H

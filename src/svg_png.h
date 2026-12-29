#ifndef WD_SVG_PNG_H
#define WD_SVG_PNG_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

int wd_svg_add_font(const char *family, int bold, int italic, const void *data, size_t len);
uint8_t *wd_svg_to_png(const char *svg, size_t svg_len, float scale, uint32_t bg_rgba, size_t *out_len, char **err_out);

#ifdef __cplusplus
}
#endif

#endif

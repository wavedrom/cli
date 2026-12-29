#include "svg_png.h"
#include <lunasvg.h>

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <vector>

static char *dup_err(const char *msg) {
    size_t n = std::strlen(msg);
    char *out = (char *)std::malloc(n + 1);
    if (!out) return nullptr;
    std::memcpy(out, msg, n + 1);
    return out;
}

static void png_write_cb(void *closure, void *data, int size) {
    if (size <= 0) return;
    auto *buf = static_cast<std::vector<uint8_t> *>(closure);
    auto *bytes = static_cast<const uint8_t *>(data);
    buf->insert(buf->end(), bytes, bytes + size);
}

extern "C" int wd_svg_add_font(const char *family, int bold, int italic, const void *data, size_t len) {
    return lunasvg_add_font_face_from_data(family, bold != 0, italic != 0, data, len, nullptr, nullptr) ? 1 : 0;
}

extern "C" uint8_t *wd_svg_to_png(
    const char *svg,
    size_t svg_len,
    float scale,
    uint32_t bg_rgba,
    size_t *out_len,
    char **err_out
) {
    if (err_out) *err_out = nullptr;
    if (out_len) *out_len = 0;

    if (scale <= 0.0f) scale = 1.0f;

    auto doc = lunasvg::Document::loadFromData(svg, svg_len);
    if (!doc) {
        if (err_out) *err_out = dup_err("Failed to parse SVG document");
        return nullptr;
    }

    int w = static_cast<int>(std::ceil(doc->width() * scale));
    int h = static_cast<int>(std::ceil(doc->height() * scale));
    if (w <= 0 || h <= 0) {
        if (err_out) *err_out = dup_err("SVG has zero dimensions");
        return nullptr;
    }

    auto bitmap = doc->renderToBitmap(w, h, bg_rgba);
    if (bitmap.isNull()) {
        if (err_out) *err_out = dup_err("Failed to rasterize SVG");
        return nullptr;
    }

    std::vector<uint8_t> png;
    png.reserve(static_cast<size_t>(w) * static_cast<size_t>(h) / 4);
    if (!bitmap.writeToPng(png_write_cb, &png) || png.empty()) {
        if (err_out) *err_out = dup_err("Failed to encode PNG");
        return nullptr;
    }

    uint8_t *out = (uint8_t *)std::malloc(png.size());
    if (!out) {
        if (err_out) *err_out = dup_err("Out of memory");
        return nullptr;
    }
    std::memcpy(out, png.data(), png.size());
    if (out_len) *out_len = png.size();
    return out;
}

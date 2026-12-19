#pragma once

#include <algorithm>

namespace popdrop::preview {

// Font height in source bitmap pixels. The document is subsequently fitted
// into the preview area, so the source pixel dimensions matter as well as DPI.
constexpr int TextPreviewBodySize(unsigned width, unsigned height, unsigned dpi) {
    // Keep the previous DPI-based size as the floor for small rasters, but
    // reserve about 5% of the shorter bitmap edge for each glyph at larger
    // sizes. A square cache render then stays legible when fitted down.
    const int dpiFloor = std::clamp(
        static_cast<int>((14u * dpi + 48u) / 96u), 13, 28);
    const int relativeSize = static_cast<int>((std::min(width, height) + 10u) / 20u);
    return std::max(dpiFloor, relativeSize);
}

// Build-time regression checks use the same production function for both
// direct rendering and the square cache renders.
static_assert(TextPreviewBodySize(1024, 1024, 192) == 51,
    "Large cached previews must have proportionately larger text.");
static_assert(TextPreviewBodySize(700, 660, 192) == 33,
    "Direct rectangular renders must use their shorter edge.");
static_assert(TextPreviewBodySize(660, 700, 192) == 33,
    "Portrait and landscape renders use the same shorter-edge rule.");
static_assert(TextPreviewBodySize(512, 512, 96) == 26,
    "Smaller cache retry renders must retain relative text size.");
static_assert(TextPreviewBodySize(240, 180, 192) == 28,
    "Small high-DPI renders must retain the old DPI font floor.");
static_assert(TextPreviewBodySize(240, 180, 96) == 14,
    "Small standard-DPI renders must retain the old DPI font floor.");
}


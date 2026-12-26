package com.mila.agent;

/** Coordinate mapping for sampling a source screenshot rendered with ImageView FIT_CENTER. */
final class ScreenColorSampler {
    private ScreenColorSampler() { }

    /** Returns source bitmap x/y or null when the touch falls in letterboxed space. */
    static int[] mapFitCenterPoint(float touchX, float touchY, int viewWidth, int viewHeight,
                                   int bitmapWidth, int bitmapHeight) {
        if (viewWidth <= 0 || viewHeight <= 0 || bitmapWidth <= 0 || bitmapHeight <= 0) return null;
        float scale = Math.min(viewWidth / (float) bitmapWidth, viewHeight / (float) bitmapHeight);
        if (!(scale > 0f) || Float.isInfinite(scale) || Float.isNaN(scale)) return null;
        float drawnWidth = bitmapWidth * scale;
        float drawnHeight = bitmapHeight * scale;
        float left = (viewWidth - drawnWidth) / 2f;
        float top = (viewHeight - drawnHeight) / 2f;
        if (touchX < left || touchY < top || touchX >= left + drawnWidth || touchY >= top + drawnHeight) return null;
        int x = Math.max(0, Math.min(bitmapWidth - 1, (int) ((touchX - left) / scale)));
        int y = Math.max(0, Math.min(bitmapHeight - 1, (int) ((touchY - top) / scale)));
        return new int[]{x, y};
    }

    static String toHex(int color) {
        return String.format(java.util.Locale.ROOT, "#%06X", color & 0x00FFFFFF);
    }
}

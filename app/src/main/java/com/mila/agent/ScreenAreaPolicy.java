package com.mila.agent;

/** Pure coordinate policy for drawing, moving and resizing a screen-recognition rectangle. */
final class ScreenAreaPolicy {
    static final int HANDLE_NONE = -1;
    static final int HANDLE_NW = 0;
    static final int HANDLE_N = 1;
    static final int HANDLE_NE = 2;
    static final int HANDLE_E = 3;
    static final int HANDLE_SE = 4;
    static final int HANDLE_S = 5;
    static final int HANDLE_SW = 6;
    static final int HANDLE_W = 7;

    private ScreenAreaPolicy() { }

    static final class Bounds {
        final int left, top, right, bottom;
        Bounds(int left, int top, int right, int bottom) {
            this.left = left; this.top = top; this.right = right; this.bottom = bottom;
        }
        int width() { return right - left; }
        int height() { return bottom - top; }
        int[] toArray() { return new int[]{left, top, right, bottom}; }
        boolean contains(float x, float y) {
            return x >= left && x <= right && y >= top && y <= bottom;
        }
    }

    static Bounds normalize(float x1, float y1, float x2, float y2,
                            int width, int height, int minimumSize) {
        if (width <= 0 || height <= 0) return null;
        int min = Math.max(1, minimumSize);
        int left = clamp(Math.round(Math.min(x1, x2)), 0, width);
        int right = clamp(Math.round(Math.max(x1, x2)), 0, width);
        int top = clamp(Math.round(Math.min(y1, y2)), 0, height);
        int bottom = clamp(Math.round(Math.max(y1, y2)), 0, height);
        if (right - left < min || bottom - top < min) return null;
        return new Bounds(left, top, right, bottom);
    }

    static int hitHandle(Bounds bounds, float x, float y, float radius) {
        if (bounds == null || radius < 0) return HANDLE_NONE;
        float cx = (bounds.left + bounds.right) / 2f;
        float cy = (bounds.top + bounds.bottom) / 2f;
        float[][] points = {
                {bounds.left, bounds.top}, {cx, bounds.top}, {bounds.right, bounds.top},
                {bounds.right, cy}, {bounds.right, bounds.bottom}, {cx, bounds.bottom},
                {bounds.left, bounds.bottom}, {bounds.left, cy}
        };
        float limit = radius * radius;
        int best = HANDLE_NONE;
        float bestDistance = limit;
        for (int i = 0; i < points.length; i++) {
            float dx = x - points[i][0], dy = y - points[i][1];
            float distance = dx * dx + dy * dy;
            if (distance <= bestDistance) { bestDistance = distance; best = i; }
        }
        return best;
    }

    static Bounds translate(Bounds start, float dx, float dy, int width, int height) {
        if (start == null || width <= 0 || height <= 0) return null;
        int maxLeft = Math.max(0, width - start.width());
        int maxTop = Math.max(0, height - start.height());
        int left = clamp(Math.round(start.left + dx), 0, maxLeft);
        int top = clamp(Math.round(start.top + dy), 0, maxTop);
        return new Bounds(left, top, left + start.width(), top + start.height());
    }

    static Bounds resize(Bounds start, int handle, float x, float y,
                         int width, int height, int minimumSize) {
        if (start == null || width <= 0 || height <= 0 || handle < HANDLE_NW || handle > HANDLE_W) return null;
        int min = Math.max(1, minimumSize);
        int left = start.left, top = start.top, right = start.right, bottom = start.bottom;
        switch (handle) {
            case HANDLE_NW:
                left = clamp(Math.round(x), 0, right - min);
                top = clamp(Math.round(y), 0, bottom - min);
                break;
            case HANDLE_N:
                top = clamp(Math.round(y), 0, bottom - min);
                break;
            case HANDLE_NE:
                right = clamp(Math.round(x), left + min, width);
                top = clamp(Math.round(y), 0, bottom - min);
                break;
            case HANDLE_E:
                right = clamp(Math.round(x), left + min, width);
                break;
            case HANDLE_SE:
                right = clamp(Math.round(x), left + min, width);
                bottom = clamp(Math.round(y), top + min, height);
                break;
            case HANDLE_S:
                bottom = clamp(Math.round(y), top + min, height);
                break;
            case HANDLE_SW:
                left = clamp(Math.round(x), 0, right - min);
                bottom = clamp(Math.round(y), top + min, height);
                break;
            case HANDLE_W:
                left = clamp(Math.round(x), 0, right - min);
                break;
            default:
                return null;
        }
        return new Bounds(left, top, right, bottom);
    }

    private static int clamp(int value, int minimum, int maximum) {
        return Math.max(minimum, Math.min(maximum, value));
    }
}

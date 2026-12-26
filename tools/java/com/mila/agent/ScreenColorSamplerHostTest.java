package com.mila.agent;

/** Host-side coverage for screenshot-to-view color sample coordinate mapping. */
public final class ScreenColorSamplerHostTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        int[] center = ScreenColorSampler.mapFitCenterPoint(100, 100, 200, 200, 100, 100);
        check(center != null && center[0] == 50 && center[1] == 50, "square image maps center pixel");

        // A 100x200 image in a 200x200 view is letterboxed horizontally.
        check(ScreenColorSampler.mapFitCenterPoint(49, 100, 200, 200, 100, 200) == null,
                "left letterbox is not sampleable");
        int[] left = ScreenColorSampler.mapFitCenterPoint(50, 0, 200, 200, 100, 200);
        check(left != null && left[0] == 0 && left[1] == 0, "top-left image pixel maps exactly");
        int[] right = ScreenColorSampler.mapFitCenterPoint(149, 199, 200, 200, 100, 200);
        check(right != null && right[0] == 99 && right[1] == 199, "bottom-right image pixel maps exactly");

        // A 200x100 image in a 200x200 view is letterboxed vertically.
        check(ScreenColorSampler.mapFitCenterPoint(100, 49, 200, 200, 200, 100) == null,
                "top letterbox is not sampleable");
        int[] bottom = ScreenColorSampler.mapFitCenterPoint(199, 149, 200, 200, 200, 100);
        check(bottom != null && bottom[0] == 199 && bottom[1] == 99, "bottom-right widescreen pixel maps");

        check(ScreenColorSampler.mapFitCenterPoint(0, 0, 0, 200, 100, 100) == null,
                "zero-sized view is rejected");
        check(ScreenColorSampler.mapFitCenterPoint(0, 0, 200, 200, 0, 100) == null,
                "zero-width bitmap is rejected");
        check("#12ABCD".equals(ScreenColorSampler.toHex(0xFF12ABCD)), "ARGB sample formats as RGB hex");
        check("#000000".equals(ScreenColorSampler.toHex(0x00000000)), "zero alpha does not contaminate hex value");
        System.out.println("PASS: 9 screenshot color-sampler coordinate and hex-format checks");
    }
}

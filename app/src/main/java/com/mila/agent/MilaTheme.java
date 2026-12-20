package com.mila.agent;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Color;
import org.json.JSONObject;

/** Runtime palette system shared by the app workspace and accessibility overlay. */
public final class MilaTheme {
    private static final String PREFS = "mila_appearance";
    private static final String KEY = "palette";
    private static final String PANEL_SIZE = "panel_size";
    private static final String PANEL_ORIENTATION = "panel_orientation";
    private static final String PANEL_X_DP = "panel_x_dp";
    private static final String PANEL_Y_DP = "panel_y_dp";
    private static final String PANEL_DRAG_LOCKED = "panel_drag_locked";
    private static final String CLOCK_X_DP = "clock_panel_x_dp";
    private static final String CLOCK_Y_DP = "clock_panel_y_dp";
    private static final String CUSTOM_ACCENT = "custom_accent";
    private static final String CUSTOM_BACKGROUND = "custom_background";

    public static final class Palette {
        public final String id;
        public final String label;
        public final int background, ink, muted, accent, card, field, secondary, border, panel, panelInk;
        public final boolean dark;

        Palette(String id, String label, String bg, String ink, String muted, String accent,
                String card, String field, String secondary, String border, String panel,
                String panelInk, boolean dark) {
            this.id = id; this.label = label;
            this.background = Color.parseColor(bg); this.ink = Color.parseColor(ink);
            this.muted = Color.parseColor(muted); this.accent = Color.parseColor(accent);
            this.card = Color.parseColor(card); this.field = Color.parseColor(field);
            this.secondary = Color.parseColor(secondary); this.border = Color.parseColor(border);
            this.panel = Color.parseColor(panel); this.panelInk = Color.parseColor(panelInk);
            this.dark = dark;
        }
    }

    private static final Palette[] PALETTES = new Palette[]{
        new Palette("mila_violet", "Mila Violet", "#F7F7FC", "#1F2033", "#6F7189", "#6860D2", "#FFFFFF", "#F0EFF8", "#F0EFFA", "#E7E7F0", "#202039", "#FFFFFF", false),
        new Palette("shadcn_blue", "Shadcn Blue", "#F8FAFC", "#0F172A", "#64748B", "#2563EB", "#FFFFFF", "#F1F5F9", "#EFF6FF", "#E2E8F0", "#172554", "#FFFFFF", false),
        new Palette("shadcn_gray", "Shadcn Gray", "#F9FAFB", "#111827", "#6B7280", "#4B5563", "#FFFFFF", "#F3F4F6", "#F3F4F6", "#E5E7EB", "#1F2937", "#FFFFFF", false),
        new Palette("shadcn_red", "Shadcn Red", "#FEF2F2", "#450A0A", "#991B1B", "#DC2626", "#FFFFFF", "#FEE2E2", "#FEF2F2", "#FECACA", "#450A0A", "#FFFFFF", false),
        new Palette("shadcn_orange", "Shadcn Orange", "#FFF7ED", "#431407", "#9A3412", "#EA580C", "#FFFFFF", "#FFEDD5", "#FFF7ED", "#FED7AA", "#431407", "#FFFFFF", false),
        new Palette("shadcn_yellow", "Shadcn Yellow", "#FEFCE8", "#422006", "#854D0E", "#CA8A04", "#FFFFFF", "#FEF9C3", "#FEFCE8", "#FDE68A", "#422006", "#FFFFFF", false),
        new Palette("shadcn_green", "Shadcn Green", "#F0FDF4", "#052E16", "#166534", "#16A34A", "#FFFFFF", "#DCFCE7", "#F0FDF4", "#BBF7D0", "#052E16", "#FFFFFF", false),
        new Palette("shadcn_rose", "Shadcn Rose", "#FFF1F2", "#4C0519", "#9F1239", "#E11D48", "#FFFFFF", "#FFE4E6", "#FFF1F2", "#FECDD3", "#4C0519", "#FFFFFF", false),
        new Palette("shadcn_violet", "Shadcn Violet", "#F5F3FF", "#2E1065", "#6D28D9", "#7C3AED", "#FFFFFF", "#EDE9FE", "#F5F3FF", "#DDD6FE", "#2E1065", "#FFFFFF", false),
        new Palette("shadcn_slate", "Shadcn Slate", "#F8FAFC", "#0F172A", "#64748B", "#475569", "#FFFFFF", "#F1F5F9", "#F1F5F9", "#CBD5E1", "#0F172A", "#FFFFFF", false),
        new Palette("shadcn_zinc", "Shadcn Zinc", "#FAFAFA", "#18181B", "#71717A", "#52525B", "#FFFFFF", "#F4F4F5", "#F4F4F5", "#E4E4E7", "#18181B", "#FFFFFF", false),
        new Palette("shadcn_stone", "Shadcn Stone", "#FAFAF9", "#1C1917", "#78716C", "#57534E", "#FFFFFF", "#F5F5F4", "#F5F5F4", "#E7E5E4", "#1C1917", "#FFFFFF", false),
        new Palette("gold_sunset", "Gold Sunset", "#FFF9ED", "#38270D", "#8A6933", "#C58A20", "#FFFFFF", "#F8EDD2", "#FFF4D6", "#EAD8AE", "#38270D", "#FFF9ED", false),
        new Palette("rain_forest", "Rain Forest", "#F1F8F2", "#123526", "#527765", "#287A55", "#FFFFFF", "#E2F0E5", "#EAF5EC", "#C8DFCE", "#123526", "#FFFFFF", false),
        new Palette("deep_ocean", "Deep Ocean", "#101A2A", "#E8F1FF", "#91A5C0", "#4B9FEA", "#1B2B42", "#243750", "#21344D", "#304761", "#091321", "#F4F8FF", true),
        new Palette("espresso", "Espresso", "#201A17", "#F4EDE7", "#B6A69B", "#C78B5B", "#30251F", "#3A2E27", "#3A2B23", "#4C3B31", "#17110E", "#FFF5EB", true),
        new Palette("dark_graphite", "Dark Graphite", "#17191D", "#F4F5F6", "#A0A5AD", "#A3A3A3", "#23262C", "#2B2F36", "#2A2E35", "#3B4049", "#101216", "#FFFFFF", true),
        new Palette("custom", "Custom color scheme", "#F7F7FC", "#1F2033", "#6F7189", "#6860D2", "#FFFFFF", "#F0EFF8", "#F0EFFA", "#E7E7F0", "#202039", "#FFFFFF", false)
    };

    private MilaTheme() { }

    public static Palette[] palettes() { return PALETTES.clone(); }
    public static String[] labels() {
        String[] result = new String[PALETTES.length];
        for (int i = 0; i < PALETTES.length; i++) result[i] = PALETTES[i].label;
        return result;
    }
    public static Palette byId(String id) {
        if (id != null) for (Palette p : PALETTES) if (p.id.equals(id)) return p;
        return PALETTES[0];
    }
    public static Palette load(Context context) {
        SharedPreferences prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        String id = prefs.getString(KEY, "mila_violet");
        if ("custom".equals(id)) {
            String bg = prefs.getString(CUSTOM_BACKGROUND, "#F7F7FC");
            String accent = prefs.getString(CUSTOM_ACCENT, "#6860D2");
            boolean dark = isDark(bg);
            String ink = dark ? "#F4F5F6" : "#1F2033";
            String muted = dark ? "#A0A5AD" : "#6F7189";
            String card = dark ? "#23262C" : "#FFFFFF";
            String field = dark ? "#2B2F36" : "#F0EFF8";
            String secondary = dark ? "#2A2E35" : "#F0EFFA";
            String border = dark ? "#3B4049" : "#E7E7F0";
            String panel = dark ? "#101216" : "#202039";
            return new Palette("custom", "Custom color scheme", bg, ink, muted, accent, card, field, secondary, border, panel, "#FFFFFF", dark);
        }
        return byId(id);
    }

    private static boolean isDark(String color) {
        try {
            int c = Color.parseColor(color);
            double luminance = (0.2126 * Color.red(c) + 0.7152 * Color.green(c) + 0.0722 * Color.blue(c)) / 255.0;
            return luminance < 0.48;
        } catch (Exception ignored) { return false; }
    }

    public static boolean saveCustomColors(Context context, String background, String accent) {
        try { Color.parseColor(background); Color.parseColor(accent); }
        catch (Exception badColor) { return false; }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString(CUSTOM_BACKGROUND, background).putString(CUSTOM_ACCENT, accent).putString(KEY, "custom").apply();
        TaskStore.performAutoBackup(context);
        return true;
    }
    public static void save(Context context, String id) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, byId(id).id).apply();
        TaskStore.performAutoBackup(context);
    }
    public static int indexOf(String id) {
        for (int i = 0; i < PALETTES.length; i++) if (PALETTES[i].id.equals(id)) return i;
        return 0;
    }
    public static String selectedId(Context context) {
        return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "mila_violet");
    }
    public static void savePanelSize(Context context, String value) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(PANEL_SIZE, value).apply();
        TaskStore.performAutoBackup(context);
    }
    public static String panelSize(Context context) {
        return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(PANEL_SIZE, "medium");
    }
    public static void savePanelOrientation(Context context, String value) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(PANEL_ORIENTATION, value).apply();
        TaskStore.performAutoBackup(context);
    }
    public static String panelOrientation(Context context) {
        return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(PANEL_ORIENTATION, "horizontal");
    }
    /** Floating panel offset from the right and top edges, stored in density-independent pixels. */
    public static int panelX(Context context) {
        return Math.max(0, Math.min(1200, context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getInt(PANEL_X_DP, 14)));
    }
    public static int panelY(Context context) {
        return Math.max(0, Math.min(3000, context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getInt(PANEL_Y_DP, 180)));
    }
    public static void savePanelPosition(Context context, int xDp, int yDp) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putInt(PANEL_X_DP, Math.max(0, Math.min(1200, xDp)))
                .putInt(PANEL_Y_DP, Math.max(0, Math.min(3000, yDp))).apply();
        TaskStore.performAutoBackup(context);
    }
    public static void resetPanelPosition(Context context) { savePanelPosition(context, 14, 180); }
    public static boolean panelDragLocked(Context context) {
        return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(PANEL_DRAG_LOCKED, false);
    }
    public static void savePanelDragLocked(Context context, boolean locked) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(PANEL_DRAG_LOCKED, locked).apply();
        TaskStore.performAutoBackup(context);
    }
    public static int clockPanelX(Context context) {
        return Math.max(0, Math.min(1200, context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getInt(CLOCK_X_DP, 14)));
    }
    public static int clockPanelY(Context context) {
        return Math.max(0, Math.min(3000, context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getInt(CLOCK_Y_DP, 80)));
    }
    public static void saveClockPanelPosition(Context context, int xDp, int yDp) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putInt(CLOCK_X_DP, Math.max(0, Math.min(1200, xDp)))
                .putInt(CLOCK_Y_DP, Math.max(0, Math.min(3000, yDp))).apply();
        TaskStore.performAutoBackup(context);
    }

    /** Serialize appearance and floating-panel preferences into the local Mila backup. */
    public static JSONObject exportSettings(Context context) {
        SharedPreferences p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        try {
            return new JSONObject().put("palette", p.getString(KEY, "mila_violet"))
                    .put("panel_size", p.getString(PANEL_SIZE, "medium"))
                    .put("panel_orientation", p.getString(PANEL_ORIENTATION, "horizontal"))
                    .put("panel_x_dp", p.getInt(PANEL_X_DP, 14))
                    .put("panel_y_dp", p.getInt(PANEL_Y_DP, 180))
                    .put("panel_drag_locked", p.getBoolean(PANEL_DRAG_LOCKED, false))
                    .put("custom_background", p.getString(CUSTOM_BACKGROUND, "#F7F7FC"))
                    .put("custom_accent", p.getString(CUSTOM_ACCENT, "#6860D2"));
        } catch (Exception ignored) { return new JSONObject(); }
    }

    /** Restore only recognized palette and layout values; malformed custom colors are ignored. */
    public static void importSettings(Context context, JSONObject values) {
        if (values == null) return;
        String palette = values.optString("palette", "mila_violet");
        String size = values.optString("panel_size", "medium");
        String orientation = values.optString("panel_orientation", "horizontal");
        int panelX = Math.max(0, Math.min(1200, values.optInt("panel_x_dp", 14)));
        int panelY = Math.max(0, Math.min(3000, values.optInt("panel_y_dp", 180)));
        boolean dragLocked = values.optBoolean("panel_drag_locked", false);
        int clockX = Math.max(0, Math.min(1200, values.optInt("clock_panel_x_dp", 14)));
        int clockY = Math.max(0, Math.min(3000, values.optInt("clock_panel_y_dp", 80)));
        String background = values.optString("custom_background", "#F7F7FC");
        String accent = values.optString("custom_accent", "#6860D2");
        if (!"small".equals(size) && !"medium".equals(size) && !"large".equals(size)) size = "medium";
        if (!"vertical".equals(orientation) && !"horizontal".equals(orientation)) orientation = "horizontal";
        if ("custom".equals(palette)) {
            try { Color.parseColor(background); Color.parseColor(accent); }
            catch (Exception invalid) { palette = "mila_violet"; }
        } else palette = byId(palette).id;
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString(KEY, palette).putString(PANEL_SIZE, size).putString(PANEL_ORIENTATION, orientation)
                .putInt(PANEL_X_DP, panelX).putInt(PANEL_Y_DP, panelY).putBoolean(PANEL_DRAG_LOCKED, dragLocked)
                .putInt(CLOCK_X_DP, clockX).putInt(CLOCK_Y_DP, clockY)
                .putString(CUSTOM_BACKGROUND, background).putString(CUSTOM_ACCENT, accent).apply();
    }
}

package com.mila.agent;

/** Bounded behavior for reference-style manual variable prompts. */
final class PromptCountdownPolicy {
    private PromptCountdownPolicy() { }

    static int normalizeSeconds(int seconds) {
        return Math.max(0, Math.min(600, seconds));
    }

    static String inputFallback(String value) {
        return value == null ? "" : value;
    }

    static String choiceFallback(String[] options) {
        return options == null || options.length == 0 || options[0] == null ? "" : options[0];
    }
}

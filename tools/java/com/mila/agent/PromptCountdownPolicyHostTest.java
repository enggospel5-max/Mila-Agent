package com.mila.agent;

/** Host tests for the original reference app's 30-second manual prompt fallback. */
public final class PromptCountdownPolicyHostTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }
    public static void main(String[] args) {
        check(PromptCountdownPolicy.normalizeSeconds(-1) == 0, "negative timeout disables timer");
        check(PromptCountdownPolicy.normalizeSeconds(0) == 0, "zero disables timer");
        check(PromptCountdownPolicy.normalizeSeconds(30) == 30, "reference default remains 30 seconds");
        check(PromptCountdownPolicy.normalizeSeconds(600) == 600, "600-second limit is inclusive");
        check(PromptCountdownPolicy.normalizeSeconds(601) == 600, "long prompts are bounded to 600 seconds");
        check("default".equals(PromptCountdownPolicy.inputFallback("default")), "input timeout uses configured default");
        check("".equals(PromptCountdownPolicy.inputFallback(null)), "missing input default becomes empty");
        check("first".equals(PromptCountdownPolicy.choiceFallback(new String[]{"first", "second"})), "choice timeout selects first option");
        check("".equals(PromptCountdownPolicy.choiceFallback(new String[0])), "empty choice list falls back safely");
        System.out.println("PASS: 9 manual prompt countdown/default policy checks");
    }
}

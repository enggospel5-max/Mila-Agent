package com.mila.agent;

import java.util.Arrays;
import java.util.Collections;
import java.util.List;

/** Host regressions for duplicate resource-library groups during shared-task imports. */
public final class AssetGroupPolicyHostTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    private static List<String> list(String... values) {
        return Arrays.asList(values);
    }

    public static void main(String[] args) {
        List<String> normalized = AssetGroupPolicy.normalize(
                list("Pictures", "pictures", " Pictures ", "Cards", " cards ", "", "   "));
        check(normalized.equals(list("Default", "Pictures", "Cards")),
                "groups are trimmed, case-insensitively unique, and Default remains first");
        check(AssetGroupPolicy.normalize(Collections.emptyList()).equals(list("Default")),
                "Default is supplied when a library has no groups");
        check(AssetGroupPolicy.normalize(null).equals(list("Default")),
                "null group sources produce the Default group");
        check(AssetGroupPolicy.distinct(list("Gallery", " gallery ", "Cards")).equals(list("Gallery", "Cards")),
                "shared packages retain only distinct referenced group labels");
        check(AssetGroupPolicy.distinct(Collections.emptyList()).isEmpty(),
                "an empty shared group list does not invent a group");
        check(AssetGroupPolicy.sameName(" Photos ", "photos"),
                "name comparisons ignore surrounding whitespace and case");
        check(!AssetGroupPolicy.sameName("Photos", "Photo"),
                "different group names remain distinct");
        check("Pictures".equals(AssetGroupPolicy.canonicalName(normalized, " pictures ")),
                "incoming group names reuse the existing display spelling");
        check("New Group".equals(AssetGroupPolicy.canonicalName(normalized, " New Group ")),
                "new group names are stored trimmed");
        check("Default".equals(AssetGroupPolicy.canonicalName(normalized, "  ")),
                "blank imported group names fall back to Default");
        List<String> merged = AssetGroupPolicy.merge(
                list("Default", "Gallery", " gallery "),
                list("GALLERY", "New", " new ", "Default"));
        check(merged.equals(list("Default", "Gallery", "New")),
                "shared group imports merge idempotently with stored group names");
        check(AssetGroupPolicy.merge(merged, list("new", "NEW")).equals(merged),
                "re-importing the same groups does not add duplicates");
        check(AssetGroupPolicy.normalize(normalized).equals(normalized),
                "normalization is idempotent");
        System.out.println("PASS: 13 shared recognition asset group deduplication checks");
    }
}

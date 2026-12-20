package com.mila.agent;

import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Resolves only jump targets whose position is proven inside the same ordered sibling list.
 * The importer supplies a list already scoped to one task or one folder.
 */
final class ReferenceJumpPolicy {
    private ReferenceJumpPolicy() { }

    static final class ActionRef {
        final String uuid;
        final int index;

        ActionRef(String uuid, int index) {
            this.uuid = uuid == null ? "" : uuid;
            this.index = index;
        }
    }

    /**
     * Returns the sibling-list position only when indices are contiguous, UUID resolution is
     * unique, and an optional explicit index agrees. Returns -1 for ambiguous or partial data.
     */
    static int resolveTargetIndex(List<ActionRef> siblings, String targetUuid, int explicitIndex) {
        if (siblings == null || siblings.isEmpty()) return -1;
        String wantedUuid = targetUuid == null ? "" : targetUuid.trim();
        if (wantedUuid.isEmpty() && explicitIndex < 0) return -1;

        Set<String> seenUuids = new HashSet<>();
        int uuidMatches = 0;
        int uuidPosition = -1;
        for (int i = 0; i < siblings.size(); i++) {
            ActionRef ref = siblings.get(i);
            if (ref == null || ref.index != i) return -1;
            if (!ref.uuid.isEmpty() && !seenUuids.add(ref.uuid)) return -1;
            if (!wantedUuid.isEmpty() && wantedUuid.equals(ref.uuid)) {
                uuidMatches++;
                uuidPosition = i;
            }
        }

        if (!wantedUuid.isEmpty() && uuidMatches != 1) return -1;
        if (explicitIndex >= 0) {
            if (explicitIndex >= siblings.size()) return -1;
            if (!wantedUuid.isEmpty() && uuidPosition != explicitIndex) return -1;
            return explicitIndex;
        }
        return uuidMatches == 1 ? uuidPosition : -1;
    }
}

package com.mila.agent;

import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Resolves a jump only from an exact UUID inside the already-scoped sibling list.
 * Numeric source toIndex semantics are not assumed; the importer preserves that field separately.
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
     * Returns the sibling-list position only when indices are contiguous and the requested UUID
     * resolves exactly once. Empty/unknown UUIDs and partial sibling sequences remain unresolved.
     */
    static int resolveTargetIndex(List<ActionRef> siblings, String targetUuid) {
        if (siblings == null || siblings.isEmpty() || targetUuid == null || targetUuid.trim().isEmpty()) return -1;
        String wantedUuid = targetUuid.trim();
        Set<String> seenUuids = new HashSet<>();
        int uuidMatches = 0;
        int uuidPosition = -1;
        for (int i = 0; i < siblings.size(); i++) {
            ActionRef ref = siblings.get(i);
            if (ref == null || ref.index != i) return -1;
            if (!ref.uuid.isEmpty() && !seenUuids.add(ref.uuid)) return -1;
            if (wantedUuid.equals(ref.uuid)) {
                uuidMatches++;
                uuidPosition = i;
            }
        }
        return uuidMatches == 1 ? uuidPosition : -1;
    }
}

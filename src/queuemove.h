// SPDX-License-Identifier: AGPL-3.0-only
#pragma once
namespace QueueMove {
// The destination is the final row, as in QList::move. Keep the active
// occurrence, not just a matching track ID (the queue may contain duplicates).
inline int activeAfter(int active, int from, int to, int size) {
    if (active < 0 || active >= size || from < 0 || from >= size ||
        to < 0 || to >= size || from == active || from == to) return -1;
    if (from < active && to >= active) return active - 1;
    if (from > active && to <= active) return active + 1;
    return active;
}
}

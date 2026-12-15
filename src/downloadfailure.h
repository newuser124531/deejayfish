// SPDX-License-Identifier: AGPL-3.0-only
#ifndef DEEJAYFISH_DOWNLOADFAILURE_H
#define DEEJAYFISH_DOWNLOADFAILURE_H

namespace DownloadFailure {
enum class Action { KeepPending, PauseTrack, PauseQueue };
// A user/network interruption must not be recorded as a failed track.
// A shared account/cache problem requires intervention, not a sweep of failures.
inline Action classify(bool pausedOrInterrupted, bool eligible, bool queueBlocked) {
    if (pausedOrInterrupted || !eligible) return Action::KeepPending;
    return queueBlocked ? Action::PauseQueue : Action::PauseTrack;
}
}
#endif

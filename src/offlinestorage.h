// SPDX-License-Identifier: AGPL-3.0-only
#pragma once
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

namespace OfflineStorage {
struct Location {
    QString id;
    QString folder;
    bool card = false;
    bool valid = true;
};

Location selected(const QString &profile);
QVariantList choices();
QVariantMap folders(const QString &card, const QString &folder);
bool validFolder(const QString &folder);
QString resolve(const QString &config, const Location &location);
bool hasMove(const QString &profile);
bool scheduleMove(const QString &profile, const QString &card, const QString &folder = {});
// Return false to cancel while the original cache is still selected.
using MoveProgress = std::function<bool(qint64 copied, qint64 total)>;
QString finishMove(const QString &profile, const QString &config, const MoveProgress &progress = {});
bool clear(const QString &path);
int openCache(const QString &path);
QString anchoredPath(int fd);
bool stillAttached(const QString &path, int fd);
}

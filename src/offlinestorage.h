// SPDX-License-Identifier: AGPL-3.0-only
#pragma once
#include <QString>
#include <QVariantList>

namespace OfflineStorage {
struct Location {
    QString id;
    bool card = false;
    bool valid = true;
};

Location selected(const QString &profile);
QVariantList choices();
QString resolve(const QString &config, const Location &location);
bool hasMove(const QString &profile);
bool scheduleMove(const QString &profile, const QString &card);
QString finishMove(const QString &profile, const QString &config);
bool clear(const QString &path);
int openCache(const QString &path);
QString anchoredPath(int fd);
bool stillAttached(const QString &path, int fd);
}

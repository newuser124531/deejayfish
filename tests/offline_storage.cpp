// SPDX-License-Identifier: AGPL-3.0-only
#include "../src/offlinestorage.h"
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <cassert>
#include <sys/stat.h>

namespace {
void write(const QString &name, const QByteArray &content)
{
    QFile file(name);
    assert(file.open(QIODevice::WriteOnly));
    assert(file.write(content) == content.size());
}
QByteArray read(const QString &name)
{
    QFile file(name);
    assert(file.open(QIODevice::ReadOnly));
    return file.readAll();
}
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    ::umask(0077);
    QTemporaryDir root;
    assert(root.isValid());
    const QString profile = root.path(), config = profile + "/engine-config";
    const QString legacy = config + "/mediacache", blob = "/31322e464c4143-1";
    assert(QDir().mkpath(legacy));
    write(legacy + blob, "encrypted audio fixture");
    write(legacy + "/index.json", "audio cache index fixture");
    write(legacy + "/.tmp-partial", "partial write");
    write(profile + "/offline.json", "retained library metadata fixture");
    write(profile + "/settings.ini", "settings fixture");

    // Reuse the internal filesystem as model target for the copy-and-commit,
    // including the stale staging directory left by an interrupted move.
    assert(OfflineStorage::scheduleMove(profile, QString()));
    const auto pending = QJsonDocument::fromJson(read(profile + "/offline-storage-move.json")).object();
    const QString staged = config + "/mediacache-" + pending.value("to").toObject().value("id").toString();
    assert(QDir().mkdir(staged));
    write(staged + blob, "incomplete staging copy");
    assert(OfflineStorage::selected(profile).id.isEmpty());
    assert(OfflineStorage::finishMove(profile, config) == "Offline music moved.");
    assert(!OfflineStorage::hasMove(profile));
    const QString selected = OfflineStorage::resolve(config, OfflineStorage::selected(profile));
    assert(selected == staged);
    assert(read(selected + blob) == "encrypted audio fixture");
    assert(read(selected + "/index.json") == "audio cache index fixture");
    assert(read(profile + "/offline.json") == "retained library metadata fixture");
    assert(read(profile + "/settings.ini") == "settings fixture");
    assert(!QFileInfo(legacy + blob).exists());
    assert(!QFileInfo(selected + "/.tmp-partial").exists());

    assert(OfflineStorage::validFolder("Music/DeejayFish offline"));
    for (const auto &path : {"/Music", "Music//Offline", "Music/../Offline", "Music/.hidden", "Music/", "Music/\n"})
        assert(!OfflineStorage::validFolder(QString::fromLatin1(path)));
    assert(!OfflineStorage::scheduleMove(profile, QString(), "Music"));

    // The caller can cancel after the copy starts and continue using the original.
    assert(OfflineStorage::scheduleMove(profile, QString()));
    bool sawBytes = false;
    const auto cancel = [&](qint64, qint64 total) {
        if (total > 0) sawBytes = true;
        return total == 0;
    };
    assert(OfflineStorage::finishMove(profile, config, cancel).startsWith("Move canceled."));
    assert(sawBytes);
    assert(!OfflineStorage::hasMove(profile));
    assert(OfflineStorage::resolve(config, OfflineStorage::selected(profile)) == selected);
    assert(read(selected + blob) == "encrypted audio fixture");

    // A link in a source cache can't be followed, and an unsuccessful move
    // leaves the selected profile and its complete files where they were.
    const QString original = profile + "/do-not-move";
    write(original, "private fixture");
    assert(QFile::link(original, selected + "/31332e464c4143-1"));
    assert(OfflineStorage::scheduleMove(profile, QString()));
    assert(OfflineStorage::finishMove(profile, config).startsWith("Move failed."));
    assert(OfflineStorage::resolve(config, OfflineStorage::selected(profile)) == selected);
    assert(read(original) == "private fixture");
    assert(read(selected + blob) == "encrypted audio fixture");
    assert(!OfflineStorage::hasMove(profile));
    assert(!OfflineStorage::scheduleMove(profile, profile));

    // Existing card records used the card root and omitted the folder.
    write(profile + "/offline-storage.json", "{\"card\":true,\"id\":\"01234567-89ab-cdef-0123-456789abcdef\"}");
    const auto old = OfflineStorage::selected(profile);
    assert(old.valid && old.card && old.folder.isEmpty());
    write(profile + "/offline-storage.json", "{\"card\":true,\"id\":\"01234567-89ab-cdef-0123-456789abcdef\",\"folder\":\"Music/Offline\"}");
    const auto nested = OfflineStorage::selected(profile);
    assert(nested.valid && nested.card && nested.folder == "Music/Offline");
}

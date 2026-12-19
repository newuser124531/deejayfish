// SPDX-License-Identifier: AGPL-3.0-only
#include "offlinestorage.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStorageInfo>
#include <QUuid>
#include <cerrno>
#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace OfflineStorage {
namespace {
const char selectionFile[] = "/offline-storage.json";
const char moveFile[] = "/offline-storage-move.json";
const char cardFolder[] = "/.deejayfish-audio";

struct CacheHandle {
    explicit CacheHandle(const QString &path) : fd(openCache(path)) {}
    ~CacheHandle() { if (fd >= 0) ::close(fd); }
    const int fd;
};

bool validId(const QString &id)
{
    static const QRegularExpression uuid("^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$");
    return uuid.match(id).hasMatch();
}

bool ensurePrivate(const QString &path)
{
    if (QFileInfo(path).isSymLink() || (!QFileInfo(path).exists() && !QDir().mkdir(path)))
        return false;
    CacheHandle directory(path);
    return directory.fd >= 0;
}

QJsonObject readObject(const QString &path)
{
    const QFileInfo info(path);
    QFile file(path);
    if (info.isSymLink() || !info.isFile() || info.ownerId() != uint(::getuid()) ||
        !file.open(QIODevice::ReadOnly) || file.size() > 4096)
        return {};
    return QJsonDocument::fromJson(file.readAll()).object();
}

bool writeObject(const QString &path, const QJsonObject &value)
{
    QSaveFile file(path);
    file.setDirectWriteFallback(false);
    const QByteArray data = QJsonDocument(value).toJson(QJsonDocument::Compact);
    return file.open(QIODevice::WriteOnly) &&
           file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner) &&
           file.write(data) == data.size() && file.commit();
}

Location decode(const QJsonObject &object)
{
    Location result;
    result.id = object.value("id").toString();
    result.card = object.value("card").toBool();
    result.valid = object.value("card").isBool() && object.value("id").isString() &&
        (validId(result.id) || (!result.card && result.id.isEmpty()));
    return result;
}

QJsonObject encode(const Location &location)
{
    return {{"id", location.id}, {"card", location.card}};
}

bool sameLocation(const Location &a, const Location &b)
{
    return a.valid && b.valid && a.id == b.id && a.card == b.card;
}

QString internalPath(const QString &config, const Location &location)
{
    return config + (location.id.isEmpty() ? QString("/mediacache") : "/mediacache-" + location.id);
}

bool isCard(const QStorageInfo &disk)
{
    const QString path = disk.rootPath();
    const QString userMounts = "/run/media/" + QFileInfo(QDir::homePath()).fileName();
    return disk.isValid() && disk.isReady() && !disk.isReadOnly() && disk.fileSystemType() == "ext4" &&
        QFileInfo(path).absolutePath() == userMounts && QFileInfo(path).canonicalFilePath() == path;
}

bool isMountedCard(const QString &path)
{
    for (const auto &disk : QStorageInfo::mountedVolumes())
        if (disk.rootPath() == path && isCard(disk))
            return true;
    return false;
}

bool isCacheFile(const QString &name)
{
    static const QRegularExpression payload("^(?:[0-9a-f]{2})+-[0-9a-f]+$");
    return name == "index.json" || payload.match(name).hasMatch();
}

bool files(int fd, QStringList &names)
{
    const int scan = ::openat(fd, ".", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (scan < 0)
        return false;
    DIR *directory = ::fdopendir(scan);
    if (!directory) {
        ::close(scan);
        return false;
    }
    for (;;) {
        errno = 0;
        const auto *entry = ::readdir(directory);
        if (!entry) {
            const bool complete = errno == 0;
            ::closedir(directory);
            return complete;
        }
        names.append(QFile::decodeName(entry->d_name));
    }
}

bool removeCacheFiles(int fd)
{
    QStringList names;
    if (!files(fd, names))
        return false;
    bool ok = true;
    for (const auto &name : names) {
        if (isCacheFile(name) || name.startsWith(".tmp-") || name.startsWith("index.json.tmp"))
            ok = (::unlinkat(fd, QFile::encodeName(name).constData(), 0) == 0) && ok;
    }
    return ok;
}

bool openRegularFile(QFile &file, const QString &path)
{
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0)
        return false;
    struct stat info;
    if (::fstat(fd, &info) != 0 || !S_ISREG(info.st_mode) || info.st_uid != ::getuid() ||
        !file.open(fd, QIODevice::ReadOnly, QFileDevice::AutoCloseHandle)) {
        ::close(fd);
        return false;
    }
    return true;
}

bool copyFile(const QString &source, const QString &target)
{
    QFile input, output;
    if (!openRegularFile(input, source))
        return false;
    const int fd = ::open(QFile::encodeName(target).constData(), O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    if (fd < 0)
        return false;
    if (!output.open(fd, QIODevice::WriteOnly, QFileDevice::AutoCloseHandle)) {
        ::close(fd);
        return false;
    }
    QCryptographicHash original(QCryptographicHash::Sha256);
    const qint64 expected = input.size();
    qint64 size = 0;
    while (size < expected) {
        const QByteArray block = input.read(qMin<qint64>(1024 * 1024, expected - size));
        if (block.isEmpty() || output.write(block) != block.size())
            return false;
        original.addData(block);
        size += block.size();
    }
    if (input.size() != size || !output.flush() || ::fsync(output.handle()) != 0)
        return false;
    output.close();
    QFile check;
    QCryptographicHash copied(QCryptographicHash::Sha256);
    return openRegularFile(check, target) && check.size() == size &&
           copied.addData(&check) && original.result() == copied.result();
}

bool copyCache(const QString &source, const QString &destination, const QString &card, bool empty)
{
    CacheHandle target(destination);
    if (target.fd < 0)
        return false;
    const QString to = anchoredPath(target.fd);
    if (!removeCacheFiles(target.fd))
        return false;
    if (empty)
        return ::fsync(target.fd) == 0 && stillAttached(destination, target.fd) &&
               (card.isEmpty() || isMountedCard(card));

    CacheHandle origin(source);
    if (origin.fd < 0)
        return false;
    const QString from = anchoredPath(origin.fd);
    QStringList names, entries;
    if (!files(origin.fd, names))
        return false;
    qint64 remaining = QStorageInfo(destination).bytesAvailable();
    for (const auto &name : names) {
        if (!isCacheFile(name))
            continue;
        QFileInfo info(from + "/" + name);
        if (!info.isFile() || info.isSymLink() || info.size() > remaining)
            return false;
        remaining -= info.size();
        entries.append(name);
    }
    for (const auto &name : entries) {
        if (!copyFile(from + "/" + name, to + "/" + name))
            return false;
    }
    return ::fsync(target.fd) == 0 && stillAttached(source, origin.fd) &&
           stillAttached(destination, target.fd) && (card.isEmpty() || isMountedCard(card));
}

bool sameCache(const QString &source, const QString &destination)
{
    CacheHandle origin(source), target(destination);
    if (origin.fd < 0 || target.fd < 0)
        return false;
    const QString from = anchoredPath(origin.fd), to = anchoredPath(target.fd);
    QStringList names;
    if (!files(origin.fd, names))
        return false;
    for (const auto &name : names) {
        if (!isCacheFile(name))
            continue;
        QFile first, second;
        QCryptographicHash a(QCryptographicHash::Sha256), b(QCryptographicHash::Sha256);
        if (!openRegularFile(first, from + "/" + name) || !openRegularFile(second, to + "/" + name) ||
            first.size() != second.size() || !a.addData(&first) || !b.addData(&second) ||
            a.result() != b.result())
            return false;
    }
    return stillAttached(source, origin.fd) && stillAttached(destination, target.fd);
}
}

int openCache(const QString &path)
{
    if (path.isEmpty() || QFileInfo(path).canonicalFilePath() != path)
        return -1;
    const int flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC;
    int fd = ::open("/", flags);
    const auto parts = path.mid(1).split('/');
    for (const auto &part : parts) {
        if (fd < 0)
            return -1;
        const int child = ::openat(fd, QFile::encodeName(part).constData(), flags);
        ::close(fd);
        fd = child;
    }
    struct stat info;
    if (fd >= 0 && (::fstat(fd, &info) != 0 || info.st_uid != ::getuid() || (info.st_mode & 0077))) {
        ::close(fd);
        return -1;
    }
    return fd;
}

QString anchoredPath(int fd)
{
    return fd < 0 ? QString() : QString("/proc/self/fd/%1").arg(fd);
}

bool stillAttached(const QString &path, int fd)
{
    struct stat opened, current;
    return fd >= 0 && ::fstat(fd, &opened) == 0 &&
        ::lstat(QFile::encodeName(path).constData(), &current) == 0 && S_ISDIR(current.st_mode) &&
        opened.st_dev == current.st_dev && opened.st_ino == current.st_ino;
}

Location selected(const QString &profile)
{
    const QString path = profile + selectionFile;
    return QFileInfo(path).exists() || QFileInfo(path).isSymLink()
        ? decode(readObject(path)) : Location();
}

QVariantList choices()
{
    QVariantList result{QVariantMap{{"path", QString()}, {"name", QString("Phone storage")}}};
    for (const auto &disk : QStorageInfo::mountedVolumes()) {
        if (!isCard(disk))
            continue;
        const QString name = disk.displayName();
        result.append(QVariantMap{{"path", disk.rootPath()},
                                  {"name", name.isEmpty() ? QString("microSD card") : name}});
    }
    return result;
}

QString resolve(const QString &config, const Location &location)
{
    if (!location.valid)
        return {};
    if (!location.card)
        return internalPath(config, location);
    for (const auto &disk : QStorageInfo::mountedVolumes()) {
        if (!isCard(disk))
            continue;
        const QString path = disk.rootPath() + cardFolder + "/" + location.id;
        CacheHandle cache(path);
        if (cache.fd >= 0)
            return path;
    }
    return {};
}

bool hasMove(const QString &profile)
{
    const QFileInfo info(profile + moveFile);
    return info.exists() || info.isSymLink();
}

bool scheduleMove(const QString &profile, const QString &card)
{
    const auto current = selected(profile);
    if (!current.valid || hasMove(profile) || (!card.isEmpty() && !isMountedCard(card)))
        return false;
    Location target;
    target.card = !card.isEmpty();
    target.id = QUuid::createUuid().toString().mid(1, 36);
    return writeObject(profile + moveFile, {{"from", encode(current)}, {"to", encode(target)}, {"mount", card}});
}

bool clear(const QString &path)
{
    CacheHandle directory(path);
    return directory.fd >= 0 && removeCacheFiles(directory.fd) &&
           ::fsync(directory.fd) == 0 && stillAttached(path, directory.fd);
}

QString finishMove(const QString &profile, const QString &config)
{
    const QString marker = profile + moveFile;
    const auto request = readObject(marker);
    const auto from = decode(request.value("from").toObject()), to = decode(request.value("to").toObject());
    const auto current = selected(profile);
    if (!validId(to.id) || sameLocation(from, to) ||
        (!sameLocation(current, from) && !sameLocation(current, to))) {
        QFile::remove(marker);
        return QStringLiteral("The offline storage move request was invalid.");
    }
    const QString source = resolve(config, from);
    const bool resumingCleanup = sameLocation(current, to);
    if (!resumingCleanup) {
        const QString card = request.value("mount").toString();
        const bool destinationReady = !to.card || (isMountedCard(card) && ensurePrivate(card + cardFolder));
        const QString target = to.card ? card + cardFolder + "/" + to.id : internalPath(config, to);
        const bool empty = !from.card && from.id.isEmpty() && !QFileInfo(source).exists() &&
                           !QFileInfo(source).isSymLink();
        CacheHandle parent(QFileInfo(target).absolutePath());
        if (!destinationReady || source.isEmpty() || !ensurePrivate(target) ||
            !copyCache(source, target, card, empty) || parent.fd < 0 || ::fsync(parent.fd) != 0 ||
            !writeObject(profile + selectionFile, encode(to))) {
            if (destinationReady && target != source && (!to.card || isMountedCard(card))) {
                clear(target);
                QDir().rmdir(target);
            }
            QFile::remove(marker);
            return QStringLiteral("Move failed. Check that the storage is connected, writable and has enough space.");
        }
    }
    // The location is committed before any source files are removed. Eviction
    // and download workers only start after this transaction has finished.
    CacheHandle profileDirectory(profile);
    if (profileDirectory.fd < 0 || ::fsync(profileDirectory.fd) != 0)
        return QStringLiteral("Offline music moved. The original copy was kept.");
    const QString destination = resolve(config, to);
    if (destination.isEmpty())
        return QStringLiteral("Reconnect the microSD card to finish the move.");
    if (resumingCleanup && !source.isEmpty() && QFileInfo(source).exists() && !sameCache(source, destination)) {
        QFile::remove(marker);
        return QStringLiteral("The previous copy was kept because the two caches differ.");
    }
    const bool cleaned = source.isEmpty() || !QFileInfo(source).exists() || clear(source);
    if (cleaned && !source.isEmpty())
        QDir().rmdir(source);
    QFile::remove(marker);
    return cleaned ? QStringLiteral("Offline music moved.") :
                     QStringLiteral("Offline music moved. Some files remain at the previous location.");
}
}

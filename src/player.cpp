#include "player.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMediaContent>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QtGlobal>

namespace {
const char samplePath[] = "/usr/share/harbour-deejayfish/audio/diagnostic.wav";
}

Player::Player(QObject *parent) : QObject(parent)
{
    connect(&m_player, &QMediaPlayer::stateChanged, this, &Player::playbackChanged);
    connect(&m_player, &QMediaPlayer::durationChanged, this, &Player::playbackChanged);
    connect(&m_player, &QMediaPlayer::seekableChanged, this, &Player::playbackChanged);
    connect(&m_player, &QMediaPlayer::positionChanged, this, &Player::positionChanged);
    connect(&m_player, &QMediaPlayer::mediaStatusChanged, this, [this](QMediaPlayer::MediaStatus status) {
        emit playbackChanged();
        if (status == QMediaPlayer::EndOfMedia && m_repeat && m_playRequested)
            QTimer::singleShot(0, this, [this]() {
                if (m_repeat && m_playRequested && m_player.mediaStatus() == QMediaPlayer::EndOfMedia) {
                    m_player.setPosition(0);
                    m_player.play();
                }
            });
    });
    connect(&m_player, static_cast<void (QMediaPlayer::*)(QMediaPlayer::Error)>(&QMediaPlayer::error),
            this, [this](QMediaPlayer::Error error) {
        m_error = error == QMediaPlayer::NoError ? QString() :
            QStringLiteral("Audio error %1: %2").arg(int(error)).arg(m_player.errorString());
        emit playbackChanged();
    });
    m_player.setVolume(35);
    readPreferences();
    if (QFileInfo(QString::fromLatin1(samplePath)).isReadable())
        m_player.setMedia(QMediaContent(QUrl::fromLocalFile(QString::fromLatin1(samplePath))));
    else
        m_error = QStringLiteral("Packaged audio sample missing or unreadable.");
}
bool Player::playing() const { return m_player.state() == QMediaPlayer::PlayingState; }
bool Player::seekable() const { return m_player.isSeekable(); }
int Player::positionSeconds() const { return int(m_player.position() / 1000); }
int Player::durationSeconds() const { return int(m_player.duration() / 1000); }
QString Player::audioError() const { return m_error; }
bool Player::repeatEnabled() const { return m_repeat; }
QString Player::storageStatus() const { return m_storageStatus; }
bool Player::storageReady() const { return m_storageReady; }
QString Player::playbackStatus() const
{
    if (!m_error.isEmpty()) return QStringLiteral("Playback error");
    if (playing()) return QStringLiteral("Playing");
    if (m_player.state() == QMediaPlayer::PausedState) return QStringLiteral("Paused");
    switch (m_player.mediaStatus()) {
    case QMediaPlayer::LoadingMedia: return QStringLiteral("Loading sample");
    case QMediaPlayer::EndOfMedia: return QStringLiteral("Finished");
    case QMediaPlayer::InvalidMedia: return QStringLiteral("Invalid audio sample");
    case QMediaPlayer::NoMedia: return QStringLiteral("No audio loaded");
    default: return QStringLiteral("Ready");
    }
}
void Player::togglePlayback()
{
    if (playing()) { m_playRequested = false; m_player.pause(); return; }
    if (!QFileInfo(QString::fromLatin1(samplePath)).isReadable()) {
        m_error = QStringLiteral("Packaged audio sample missing or unreadable.");
        emit playbackChanged(); return;
    }
    if (!m_error.isEmpty() || m_player.mediaStatus() == QMediaPlayer::InvalidMedia ||
            m_player.mediaStatus() == QMediaPlayer::NoMedia) {
        m_error.clear();
        m_player.setMedia(QMediaContent(QUrl::fromLocalFile(QString::fromLatin1(samplePath))));
    }
    if (m_player.mediaStatus() == QMediaPlayer::EndOfMedia) m_player.setPosition(0);
    m_playRequested = true;
    m_player.play();
    emit playbackChanged();
}
void Player::stop() { m_playRequested = false; m_player.stop(); m_player.setPosition(0); }
void Player::seekRelative(int seconds)
{
    if (seekable()) m_player.setPosition(qBound<qint64>(0, m_player.position() + qint64(seconds) * 1000, m_player.duration()));
}
void Player::setStorageStatus(bool ready, const QString &message)
{
    m_storageReady = ready; m_storageStatus = message; emit preferencesChanged();
}
void Player::readPreferences()
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    if (dir.isEmpty() || !QDir().mkpath(dir)) {
        setStorageStatus(false, QStringLiteral("Private data directory unavailable.")); return;
    }
    m_preferencesPath = QDir(dir).filePath(QStringLiteral("bootstrap-preferences.json"));
    if (!QFile::exists(m_preferencesPath)) {
        if (savePreferences(false)) setStorageStatus(true, QStringLiteral("Private settings created."));
        return;
    }
    QFile file(m_preferencesPath);
    if (!file.open(QIODevice::ReadOnly)) {
        setStorageStatus(false, QStringLiteral("Cannot read private settings.")); return;
    }
    QJsonParseError error;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &error);
    if (error.error != QJsonParseError::NoError || !doc.isObject() ||
            doc.object().value(QStringLiteral("schema")).toInt(-1) != 1 ||
            !doc.object().value(QStringLiteral("repeat")).isBool()) {
        setStorageStatus(false, QStringLiteral("Unrecognised settings; existing file preserved.")); return;
    }
    m_repeat = doc.object().value(QStringLiteral("repeat")).toBool();
    setStorageStatus(true, QStringLiteral("Private settings restored."));
}
bool Player::savePreferences(bool repeat)
{
    if (m_preferencesPath.isEmpty()) {
        setStorageStatus(false, QStringLiteral("Private settings path unavailable.")); return false;
    }
    QSaveFile file(m_preferencesPath);
    QJsonObject data;
    data.insert(QStringLiteral("schema"), 1);
    data.insert(QStringLiteral("repeat"), repeat);
    const QByteArray bytes = QJsonDocument(data).toJson(QJsonDocument::Compact);
    if (!file.open(QIODevice::WriteOnly)) {
        setStorageStatus(false, QStringLiteral("Cannot open private settings for writing.")); return false;
    }
    if (!file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner) ||
            file.write(bytes) != bytes.size() || !file.commit()) {
        setStorageStatus(false, QStringLiteral("Cannot save private settings.")); return false;
    }
    return true;
}
void Player::toggleRepeat()
{
    if (m_storageReady && savePreferences(!m_repeat)) {
        m_repeat = !m_repeat; setStorageStatus(true, QStringLiteral("Repeat preference saved."));
    }
}
void Player::verifyStorage()
{
    if (m_storageReady && savePreferences(m_repeat)) {
        readPreferences();
        if (m_storageReady) setStorageStatus(true, QStringLiteral("Private settings write and read-back succeeded."));
    }
}

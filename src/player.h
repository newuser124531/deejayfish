#ifndef OPENDEEZER_PLAYER_H
#define OPENDEEZER_PLAYER_H
#include <QObject>
#include <QMediaPlayer>
#include <QString>

class Player : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool playing READ playing NOTIFY playbackChanged)
    Q_PROPERTY(bool seekable READ seekable NOTIFY playbackChanged)
    Q_PROPERTY(int positionSeconds READ positionSeconds NOTIFY positionChanged)
    Q_PROPERTY(int durationSeconds READ durationSeconds NOTIFY playbackChanged)
    Q_PROPERTY(QString playbackStatus READ playbackStatus NOTIFY playbackChanged)
    Q_PROPERTY(QString audioError READ audioError NOTIFY playbackChanged)
    Q_PROPERTY(bool repeatEnabled READ repeatEnabled NOTIFY preferencesChanged)
    Q_PROPERTY(QString storageStatus READ storageStatus NOTIFY preferencesChanged)
    Q_PROPERTY(bool storageReady READ storageReady NOTIFY preferencesChanged)
public:
    explicit Player(QObject *parent = nullptr);
    bool playing() const;
    bool seekable() const;
    int positionSeconds() const;
    int durationSeconds() const;
    QString playbackStatus() const;
    QString audioError() const;
    bool repeatEnabled() const;
    QString storageStatus() const;
    bool storageReady() const;
    Q_INVOKABLE void togglePlayback();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void seekRelative(int seconds);
    Q_INVOKABLE void toggleRepeat();
    Q_INVOKABLE void verifyStorage();
signals:
    void playbackChanged();
    void positionChanged();
    void preferencesChanged();
private:
    void readPreferences();
    bool savePreferences(bool repeat);
    void setStorageStatus(bool ready, const QString &message);
    QMediaPlayer m_player;
    QString m_error, m_preferencesPath, m_storageStatus;
    bool m_repeat = false;
    bool m_storageReady = false;
    bool m_playRequested = false;
};
#endif

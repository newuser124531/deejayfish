// SPDX-License-Identifier: AGPL-3.0-only
#pragma once
#include <QObject>
#include <QVariant>
#include <QStringList>
#include <QTimer>
#include <QLockFile>
#include <QSet>
#include <QHash>
#include <QList>
#include <memory>
#include <atomic>
#include <QThreadPool>
#include <QFutureWatcher>
#include <QtConcurrent/QtConcurrentRun>
#include <functional>
#include <QMediaPlayer>
#include <QNetworkConfigurationManager>

class Engine : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList pendingChanges READ pendingChanges NOTIFY pendingChangesChanged)
    Q_PROPERTY(bool canStageChanges READ canStageChanges NOTIFY accountChanged)
    Q_PROPERTY(bool syncingChanges READ syncingChanges NOTIFY pendingChangesChanged)
    Q_PROPERTY(bool castEnabled READ castEnabled NOTIFY castChanged)
    Q_PROPERTY(bool casting READ casting NOTIFY castChanged)
    Q_PROPERTY(bool castBusy READ castBusy NOTIFY castChanged)
    Q_PROPERTY(bool castingDLNA READ castingDLNA NOTIFY castChanged)
    Q_PROPERTY(QString castFingerprint READ castFingerprint NOTIFY castChanged)
    Q_PROPERTY(QString castStatus READ castStatus NOTIFY castChanged)
    Q_PROPERTY(QVariantList pinned READ pinned NOTIFY pinsChanged)
    Q_PROPERTY(int sleepSeconds READ sleepSeconds NOTIFY sleepChanged)
    Q_PROPERTY(bool configured READ configured NOTIFY accountChanged)
    Q_PROPERTY(bool offlineStorageOnCard READ offlineStorageOnCard NOTIFY offlineStorageChanged)
    Q_PROPERTY(bool offlineStorageAvailable READ offlineStorageAvailable NOTIFY offlineStorageChanged)
    Q_PROPERTY(bool offlineStorageMoving READ offlineStorageMoving NOTIFY offlineStorageChanged)
    Q_PROPERTY(int offlineStorageProgress READ offlineStorageProgress NOTIFY offlineStorageProgressChanged)
    Q_PROPERTY(QString offlineStorageMoveResult READ offlineStorageMoveResult NOTIFY offlineStorageChanged)
    Q_PROPERTY(bool mprisAvailable READ mprisAvailable NOTIFY settingsChanged)
    Q_PROPERTY(bool localDataUnlocked READ localDataUnlocked NOTIFY accountChanged)
    Q_PROPERTY(bool savedSession READ savedSession NOTIFY accountChanged)
    Q_PROPERTY(bool connected READ connected NOTIFY accountChanged)
    Q_PROPERTY(bool linkedProfile READ linkedProfile CONSTANT)
    Q_PROPERTY(bool connecting READ connecting NOTIFY accountChanged)
    Q_PROPERTY(bool wifiOnly READ wifiOnly NOTIFY settingsChanged)
    Q_PROPERTY(bool autoUpdatePlaylists READ autoUpdatePlaylists NOTIFY settingsChanged)
    Q_PROPERTY(int artworkRevision READ artworkRevision NOTIFY artworkChanged)
    Q_PROPERTY(bool offlineMode READ offlineMode NOTIFY accountChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY accountChanged)
    Q_PROPERTY(bool premium READ premium NOTIFY accountChanged)
    Q_PROPERTY(QVariantMap account READ account NOTIFY accountChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString message READ message NOTIFY messageChanged)
    Q_PROPERTY(QVariantMap current READ current NOTIFY currentChanged)
    Q_PROPERTY(QString playbackStatus READ playbackStatus NOTIFY playbackChanged)
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(double duration READ duration NOTIFY playbackChanged)
    Q_PROPERTY(QString format READ format NOTIFY playbackChanged)
    Q_PROPERTY(bool preview READ preview NOTIFY playbackChanged)
    Q_PROPERTY(QVariantList queue READ queue NOTIFY queueChanged)
    Q_PROPERTY(int queueIndex READ queueIndex NOTIFY queueChanged)
    Q_PROPERTY(QVariantList offline READ offline NOTIFY offlineChanged)
    Q_PROPERTY(int offlineCount READ offlineCount NOTIFY offlineChanged)
    Q_PROPERTY(QVariantMap offlineAlbumCatalogs READ offlineAlbumCatalogs NOTIFY offlineChanged)
    Q_PROPERTY(bool offlineCacheVerified READ offlineCacheVerified NOTIFY offlineChanged)
    Q_PROPERTY(QVariantList artists READ artists NOTIFY artistsChanged)
    Q_PROPERTY(QString downloadStatus READ downloadStatus NOTIFY offlineChanged)
    Q_PROPERTY(QVariantList downloadQueue READ downloadQueue NOTIFY offlineChanged)
    Q_PROPERTY(QString downloadEstimate READ downloadEstimate NOTIFY offlineChanged)
    Q_PROPERTY(bool downloading READ downloading NOTIFY offlineChanged)
    Q_PROPERTY(int bufferMode READ bufferMode NOTIFY settingsChanged)
    Q_PROPERTY(bool bufferWifiOnly READ bufferWifiOnly NOTIFY settingsChanged)
    Q_PROPERTY(QString bufferStatus READ bufferStatus NOTIFY bufferChanged)
    Q_PROPERTY(int quality READ quality NOTIFY settingsChanged)
    Q_PROPERTY(bool gapless READ gapless NOTIFY settingsChanged)
    Q_PROPERTY(bool downloadPaused READ downloadPaused NOTIFY offlineChanged)
    Q_PROPERTY(int downloadQuality READ downloadQuality NOTIFY settingsChanged)
    Q_PROPERTY(int cacheMB READ cacheMB NOTIFY settingsChanged)
    Q_PROPERTY(bool shuffle READ shuffle NOTIFY settingsChanged)
    Q_PROPERTY(int repeat READ repeat NOTIFY settingsChanged)
    Q_PROPERTY(double volume READ volume NOTIFY playbackChanged)
    Q_PROPERTY(QVariantList recent READ recent NOTIFY recentChanged)
    Q_PROPERTY(int libraryRevision READ libraryRevision NOTIFY libraryStateChanged)
    Q_PROPERTY(bool albumGrid READ albumGrid NOTIFY settingsChanged)
    Q_PROPERTY(bool purpleAccent READ purpleAccent NOTIFY settingsChanged)
    Q_PROPERTY(QString uiLanguage READ uiLanguage NOTIFY settingsChanged)
    Q_PROPERTY(int uiTextSize READ uiTextSize NOTIFY settingsChanged)
    Q_PROPERTY(int uiDensity READ uiDensity NOTIFY settingsChanged)
    Q_PROPERTY(int uiIconSize READ uiIconSize NOTIFY settingsChanged)
    Q_PROPERTY(int uiPlainBackground READ uiPlainBackground NOTIFY settingsChanged)
    Q_PROPERTY(qreal uiTextScale READ uiTextScale NOTIFY settingsChanged)
    Q_PROPERTY(qreal uiDensityScale READ uiDensityScale NOTIFY settingsChanged)
    Q_PROPERTY(qreal uiIconScale READ uiIconScale NOTIFY settingsChanged)
    Q_PROPERTY(QVariantList favoriteRadios READ favoriteRadios NOTIFY radiosChanged)
    Q_PROPERTY(bool liveRadio READ liveRadio NOTIFY currentChanged)
public:
    explicit Engine(QObject *parent=nullptr);
    ~Engine() override;
    bool restartRequested() const { return restartRequested_; }
    QVariantList pendingChanges() const { return localDataUnlocked_?pendingChanges_:QVariantList{}; }
    bool syncingChanges() const { return syncingChanges_; }
    bool canStageChanges() const;
    Q_INVOKABLE void syncPendingChanges();
    Q_INVOKABLE void discardPendingChange(int index);
    bool castEnabled() const { return castEnabled_; }
    bool casting() const { return casting_ || castStarting_; }
    bool castBusy() const { return castBusy_; }
    bool castingDLNA() const { return castDLNA_; }
    QString castFingerprint() const { return castFingerprint_; }
    QString castStatus() const { return castStatus_; }
    Q_INVOKABLE void setCastEnabled(bool on);
    Q_INVOKABLE void probeCast(const QString &address);
    Q_INVOKABLE void startCast(const QString &address,const QString &fingerprint);
    Q_INVOKABLE void stopCast();
    Q_INVOKABLE void startDLNA(const QString &controlUrl);
    QVariantList pinned() const { return localDataUnlocked_?pinned_:QVariantList{}; }
    int sleepSeconds() const;
    Q_INVOKABLE bool isPinned(const QString &kind,const QString &id) const;
    Q_INVOKABLE void togglePin(const QString &kind,const QVariantMap &item);
    Q_INVOKABLE void setSleepTimer(int minutes);
    Q_INVOKABLE void movePlaylistTrack(const QString &id,const QString &track,int direction,const QVariantList &tracks);
    Q_INVOKABLE void updatePlaylistDetails(const QString &id,const QString &title,const QString &description,bool privacy);
    bool configured() const { return configured_; }
    bool offlineStorageOnCard() const { return storageOnCard_; }
    bool offlineStorageAvailable() const;
    bool offlineStorageMoving() const { return storageMoving_; }
    int offlineStorageProgress() const { return storageProgress_; }
    QString offlineStorageMoveResult() const { return storageMoveResult_; }
    bool mprisAvailable() const { return mprisAvailable_; }
    bool savedSession() const;
    bool linkedProfile() const { return !profileId_.isEmpty(); }
    bool localDataUnlocked() const { return localDataUnlocked_; }
    void setMprisAvailable(bool value) { mprisAvailable_=value; emit settingsChanged(); }
    bool connected() const { return connected_; }
    bool connecting() const { return loginPending_; }
    bool wifiOnly() const { return wifiOnly_; }
    bool autoUpdatePlaylists() const { return autoUpdatePlaylists_; }
    int artworkRevision() const { return artworkRevision_; }
    Q_INVOKABLE bool networkAvailable() const { return network_.isOnline(); }
    Q_INVOKABLE QString plainBiography(const QString &html) const;
    Q_INVOKABLE QString artworkSource(const QString &url,bool networkAllowed) const;
    Q_INVOKABLE void toggleCurrentFavourite();
    Q_INVOKABLE void setWifiOnly(bool value);
    Q_INVOKABLE void setAutoUpdatePlaylists(bool value);
    Q_INVOKABLE void updateDownloadedPlaylists();
    bool offlineMode() const { return offlineMode_; }
    bool ready() const { return connected_ || offlineReady_; }
    bool premium() const;
    QVariantMap account() const { return account_; }
    bool busy() const { return active_>0; }
    QString message() const { return message_; }
    QVariantMap current() const { return current_; }
    QString playbackStatus() const { return status_; }
    double position() const { return position_; }
    double duration() const { return duration_; }
    QString format() const { return format_; }
    bool preview() const { return preview_; }
    QVariantList queue() const;
    int queueIndex() const { return queueOrder_.isEmpty() ? index_ : queueOrder_.indexOf(index_); }
    QVariantList offline() const { return localDataUnlocked_?offline_:QVariantList{}; }
    int offlineCount() const { return localDataUnlocked_?offline_.size():0; }
    QVariantMap offlineAlbumCatalogs() const { return localDataUnlocked_?albumCatalogs_:QVariantMap{}; }
    bool offlineCacheVerified() const { return localDataUnlocked_&&offlineCacheVerified_; }
    QVariantList artists() const { return localDataUnlocked_?artists_:QVariantList{}; }
    QString downloadStatus() const { return downloadStatus_; }
    bool downloading() const { return downloading_; }
    bool downloadPaused() const { return downloading_ && manuallyPaused_; }
    QVariantList downloadQueue() const;
    QString downloadEstimate() const;
    Q_INVOKABLE bool isDownloadQueued(const QString &id) const;
    Q_INVOKABLE void moveDownload(const QString &id,int direction);
    Q_INVOKABLE void setDownloadItemPaused(const QString &id,bool paused);
    Q_INVOKABLE void cancelDownloadItem(const QString &id);
    int downloadQuality() const { return downloadQuality_; }
    int bufferMode() const { return bufferMode_; }
    bool bufferWifiOnly() const { return bufferWifiOnly_; }
    QString bufferStatus() const { return bufferStatus_; }
    Q_INVOKABLE void setBufferMode(int mode);
    Q_INVOKABLE void setBufferWifiOnly(bool on);
    Q_INVOKABLE void setDownloadQuality(int value);
    Q_INVOKABLE void pauseDownloads();
    Q_INVOKABLE void resumeDownloads();
    int quality() const { return quality_; }
    bool gapless() const { return gapless_; }
    int cacheMB() const { return cacheMB_; }
    bool shuffle() const { return shuffle_; }
    int repeat() const { return repeat_; }
    double volume() const { return volume_; }
    QVariantList recent() const { return localDataUnlocked_?recent_:QVariantList{}; }
    int libraryRevision() const { return libraryRevision_; }
    bool albumGrid() const { return albumGrid_; }
    bool purpleAccent() const { return purpleAccent_; }
    QString uiLanguage() const { return uiLanguage_; }
    Q_INVOKABLE void setUiLanguage(const QString &code);
    Q_INVOKABLE void clearLocalHistory();
    int uiTextSize() const { return uiTextSize_; }
    int uiDensity() const { return uiDensity_; }
    int uiPlainBackground() const { return uiPlainBackground_; }
    int uiIconSize() const { return uiIconSize_; }
    qreal uiTextScale() const { return uiTextSize_==0?0.90:uiTextSize_==2?1.15:1.0; }
    qreal uiDensityScale() const { return uiDensity_==0?0.72:uiDensity_==2?1.25:0.90; }
    qreal uiIconScale() const { return uiIconSize_==0?0.85:uiIconSize_==2?1.15:1.0; }
    Q_INVOKABLE void setAppearance(const QString &key,int value);
    QVariantList favoriteRadios() const { return localDataUnlocked_?radios_:QVariantList{}; }
    bool liveRadio() const { return radioActive_; }
    Q_INVOKABLE void playRadio(const QVariantMap &station);
    Q_INVOKABLE void toggleRadioFavorite(const QVariantMap &station);
    Q_INVOKABLE bool radioSaved(const QString &id) const;
    Q_INVOKABLE void setAlbumGrid(bool value);
    Q_INVOKABLE void setPurpleAccent(bool value);
    Q_INVOKABLE int favoriteState(const QString &kind,const QString &id) const;
    Q_INVOKABLE void refreshFavorites(const QString &kind);
    Q_INVOKABLE void setFavorite(const QString &kind,const QString &id,bool on);
    Q_INVOKABLE void enqueue(const QVariantList &tracks,bool next,bool offline);
    Q_INVOKABLE void removeQueueItem(int row,const QVariantMap &expected);
    Q_INVOKABLE void moveQueueItem(int row,int destination,const QVariantMap &expected);
    Q_INVOKABLE void moveQueueItemNext(int row,const QVariantMap &expected);
    Q_INVOKABLE void clearQueue();
    bool canSkipNext() const;
    bool canSkipPrevious() const;
    Q_INVOKABLE bool shufflePlay(const QVariantList &tracks,bool offline);
    Q_INVOKABLE void editPlaylistTracks(const QString &action,const QString &id,const QString &title,const QVariantList &tracks);
    Q_INVOKABLE void removeOffline(const QVariantList &tracks);
    Q_INVOKABLE void shareLink(const QString &kind,const QString &id);
    Q_INVOKABLE void login(const QString &session);
    Q_INVOKABLE void importMacSession();
    Q_INVOKABLE void restoreSession();
    Q_INVOKABLE void playOffline(const QVariantList &tracks,int index);
    Q_INVOKABLE void forgetSession();
    Q_INVOKABLE int request(const QString &kind, const QString &arg=QString());
    Q_INVOKABLE QVariantMap cachedLibrary(const QString &kind) const;
    Q_INVOKABLE int requestLibrary(const QString &kind, bool force=false);
    Q_INVOKABLE void playList(const QVariantList &tracks,int index=0, bool flow=false);
    Q_INVOKABLE void playEpisode(const QVariantMap &episode);
    Q_INVOKABLE void playIndex(int index);
    Q_INVOKABLE void togglePause();
    Q_INVOKABLE void pause();
    Q_INVOKABLE void resume();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void seek(double ms);
    Q_INVOKABLE void next();
    Q_INVOKABLE void previous();
    Q_INVOKABLE void setVolume(double v);
    Q_INVOKABLE void setQuality(int value);
    Q_INVOKABLE void setGapless(bool value);
    Q_INVOKABLE void setCacheMB(int mb);
    Q_INVOKABLE void setShuffle(bool value);
    Q_INVOKABLE void setRepeat(int value);
    Q_INVOKABLE void like(const QString &id,bool on);
    Q_INVOKABLE void favoriteArtist(const QVariantMap &artist,bool on);
    Q_INVOKABLE void editPlaylist(const QString &action,const QString &playlist,const QString &arg);
    Q_INVOKABLE void saveOffline(const QVariantList &tracks);
    Q_INVOKABLE void cancelDownload();
    Q_INVOKABLE void clearOffline();
    Q_INVOKABLE int requestOfflineStorageChoices();
    Q_INVOKABLE int requestOfflineStorageFolders(const QString &card, const QString &folder);
    Q_INVOKABLE int requestOfflineStorageUsage();
    Q_INVOKABLE void moveOfflineStorage(const QString &card, const QString &folder);
    Q_INVOKABLE bool cancelOfflineStorageMove();
    Q_INVOKABLE void reconnectOfflineStorage();
    Q_INVOKABLE void refreshOffline();
    Q_INVOKABLE void openLoginWebsite();
    Q_INVOKABLE bool isSaved(const QString &id) const;
    Q_INVOKABLE bool isArtistSaved(const QString &id) const;
    Q_INVOKABLE QString timeLabel(double ms) const;
    Q_INVOKABLE void dismissMessage() { setMessage(QString()); }
    void raiseWindow();
    void setRaiseHandler(std::function<void()> handler) { raiseHandler_=handler; }
signals:
    void offlineStorageChanged();
    void offlineStorageProgressChanged();
    void bufferChanged();
    void accountChanged(); void busyChanged(); void messageChanged();
    void playbackChanged(); void currentChanged(); void positionChanged(); void queueChanged(); void offlineChanged();
    void queueMoveNextAboutToChange(int from,int to);
    void artistsChanged(); void settingsChanged();
    void artworkChanged();
    void artworkCached(const QString &url);
    void networkRouteRestored();
    void pendingChangesChanged();
    void castChanged();
    void pinsChanged(); void sleepChanged();
    void playlistEditFinished(bool ok);
    void recentChanged(); void libraryStateChanged(); void libraryChanged(); void radiosChanged();
    void response(int token, const QVariantMap &result);
    void seeked(qlonglong microseconds);
private:
    using Work=std::function<QVariantMap()>;
    using Done=std::function<void(const QVariantMap&)>;
    void run(Work work, Done done, bool count=true, QThreadPool *pool=nullptr);
    QString changeOwner() const;
    bool stageChange(QVariantMap payload);
    bool rememberLibrarySnapshot(const QString &kind,const QVariantList &rows);
    void finishLibraryRequest(const QString &kind,int token,const QVariantMap &result);
    void loadLibrarySnapshots();
    void checkSleep();
    bool castNetworkAllowed() const;
    void castCommand(const QString &action,double seconds=0);
    void castState(const QVariantMap &state);
    void startReceiver(const QString &address,const QString &pin,bool dlna);
    void castPlayIndex(int i);
    void castAdvance(bool automatic);
    void castNetworkChanged();
    void playlistEdit(const QString &kind,const QVariantMap &payload);
    void poll(); void startAt(int index, qlonglong resumeMs=0, bool automatic=false); void preloadNext();
    bool playCollection(const QVariantList &tracks,int row,bool flow,bool shuffled);
    bool playOfflineCollection(const QVariantList &tracks,int row,bool shuffled);
    void startMusic(const QVariantList &replacement,int row,bool shuffled,bool flow,
                    qlonglong resumeMs=0,bool automatic=false,int step=0);
    int queueRow(int displayedRow) const;
    void updateQueueOrder();
    QList<int> queueOrder_;
    void updateBuffer(); bool bufferNetworkAllowed() const; void interruptBuffer();
    void cancelRecovery(); void scheduleRecovery(int row, qlonglong ms); void retryRecovery();
    struct QueueEdit {
        enum Kind { Append, PlayNext, Remove, Move, MoveNext, Clear };
        explicit QueueEdit(Kind operation):kind(operation){}
        Kind kind;
        QVariantList tracks, original;
        int source=-1, target=-1;
        bool afterTarget=false, waiting=false;
    };
    bool canEditQueue() const;
    void stageQueueEdit(const QueueEdit &edit);
    void stageQueueRowEdit(QueueEdit::Kind kind,int row,int destination,const QVariantMap &expected);
    void processQueueEdits();
    QList<QueueEdit> queueEdits_;
    void updateNetworkRoute();
    void updateDownloadNetwork();
    bool persistDownloads();
    bool replaceDownloads(const QVariantList &next);
    void downloadNext(); void loadLocal(); void storeLocal();
    void recordRecent();
    void syncPins();
    void cacheOfflineArtwork();
    void cacheNextArtwork();
    bool downloadNetworkAllowed() const;
    void syncNextPlaylist();
    bool acceptLibrary(const QString &kind,const QVariantMap &result);
    void loadAlbumCatalogs();
    bool rememberAlbumCatalog(const QString &album,const QVariantMap &result);
    bool rememberOfflineTrackAlbum(const QString &id,const QVariantMap &result);
    void mutateLibrary(const QVariantMap &payload,Done done);
    bool resetCacheOnNextLaunch();
    void unlockLocalData();
    bool hasUnownedData() const;
    bool readRetainedOwner(QString &owner) const;
    QString verifiedCacheOwner() const;
    bool ensurePrivateStorage();
    void initialise();
    QString sessionPath() const { return rootDir_+"/session"; }
    void restartApplication();
    bool profileIdle() const;
    void selectFamilyProfile(int token,const QString &id);
    void finishProfileSelection(int token,const QString &id);
    QVariantMap cacheIndex() const;
    QString cacheKey(const QVariantMap &index, const QString &id, const QString &hint=QString()) const;
    static QString cacheKey(const QVariantMap &index, const QString &id, const QString &hint, const QString &path);
    void setMessage(const QString &s);
    void finishPlayback();
    void restoreOfflineAccess();
    void rememberOnlineVerification(const QByteArray &secret);
    void revokeOfflineAccess();
    void stopRadio();
    void pollRadio();
    QVariantMap pipeRequest(const QString &kind,const QString &arg,const QString &userId,const QString &path) const;
    QString rootDir_, rootOwner_, profileId_;
    QString dir_, configDir_, cacheDirectory_, cachePath_, message_, status_="Stopped", format_, downloadStatus_;
    int cacheFd_=-1;
    bool storageOnCard_=false, storageMoving_=false, storageWasAvailable_=false;
    QString storageFolder_, storageMoveResult_;
    QTimer storageProgressTimer_;
    std::atomic<bool> storageCancel_{false};
    std::atomic<int> storageWorkerProgress_{-1};
    int storageProgress_=-1;
    QVariantMap account_, current_, albumCatalogs_;
    bool offlineCacheVerified_=false;
    mutable bool savedIdsDirty_=true;
    mutable QSet<QString> savedIds_;
    bool historyEnabled_=true;
    QString historySuppressedTrack_;
    QVariantList queue_, offline_, artists_, pendingDownloads_, recent_, radios_;
    std::unique_ptr<QMediaPlayer> radioPlayer_;
    bool radioActive_=false;
    QHash<QString,QSet<QString>> favouriteIds_;
    QHash<QString,QList<int>> libraryRequests_;
    QHash<QString,int> librarySnapshotVersions_;
    QHash<QString,qlonglong> libraryRefreshTimes_;
    QSet<QString> knownFavourites_, loadingFavourites_, artworkResolved_;
    int libraryRevision_=0;
    bool albumGrid_=false, purpleAccent_=true, removingDownloads_=false;
    QString uiLanguage_="system";
    int uiTextSize_=1, uiDensity_=1, uiIconSize_=1, uiPlainBackground_=0;
    QTimer timer_, playlistTimer_, sleepTimer_, downloadTimer_, castTimer_, changeTimer_, bufferTimer_;
    int bufferMode_=2; // 0 off, 1 next, 2 three, 3 up to 15 min / six tracks
    bool bufferWifiOnly_=true, bufferInFlight_=false;
    QString bufferStatus_, bufferTrack_;
    QHash<QString,QString> bufferedKeys_;
    QHash<QString,qlonglong> bufferRetryAfter_;
    qlonglong lastNetworkLoss_=0, recoveryAt_=0, recoveryPosition_=0, pendingSeek_=0;
    int recoveryRow_=-1, recoveryAttempts_=0;
    QVariantMap recoveryTrack_;
    QString pendingSeekId_;
    QVariantList pendingChanges_,librarySnapshots_;
    bool syncingChanges_=false;
    QThreadPool castPool_;
    bool castEnabled_=false, casting_=false, castBusy_=false, castStarting_=false, castStopping_=false;
    QString castFingerprint_, castStatus_, castNetworkId_;
    bool castDLNA_=false;
    int castLocalIndex_=-1;
    QVariantMap castLocalTrack_;

    bool downloadInFlight_=false, manuallyPaused_=false, networkInterrupted_=false;
    int downloadQuality_=-1;
    qlonglong sleepDeadline_=0;
    QVariantList pinned_, downloadExclusions_;
    QNetworkConfigurationManager network_;
    QString networkRoute_;
    int networkBearer_=-1, networkRevision_=0;
    bool networkOnline_=false;
    QThreadPool artworkPool_, datePool_;
    QStringList artworkPending_, playlistPending_;
    QHash<QString,QString> watchedPlaylists_;
    bool artworkActive_=false, loginPending_=false, wifiOnly_=false, autoUpdatePlaylists_=false, playlistSyncActive_=false;
    int artworkRevision_=0;
    QString activeDownloadId_;
    QThreadPool browsePool_, playbackPool_, downloadPool_;
    std::unique_ptr<QLockFile> lock_;
    bool configured_=false, mprisAvailable_=false;
    bool localDataUnlocked_=false, signingOut_=false, profileSelecting_=false, restartRequested_=false;
    qlonglong verifiedAt_=0;
    bool offlineReady_=false;
    bool connected_=false, offlineMode_=false, preview_=false, downloading_=false, cancel_=false,
         gapless_=true, shuffle_=false, flow_=false, episode_=false, switching_=false;
    int active_=0, token_=0, index_=-1, quality_=2, cacheMB_=16384, repeat_=0,
        downloadTotal_=0, downloadDone_=0, downloadFailed_=0,
        lastFinished_=0;
    double position_=0, duration_=0, volume_=1;
    std::function<void()> raiseHandler_;
};

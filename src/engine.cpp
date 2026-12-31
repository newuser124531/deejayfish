// SPDX-License-Identifier: AGPL-3.0-only
#include "engine.h"
#include "offlinestorage.h"
#include "downloadfailure.h"
#include "queuemove.h"
#include "libdeezercore.h"
#include <QDir>
#include <QFileInfo>
#include <QFile>
#include <QSaveFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QStandardPaths>
#include <QSettings>
#include <QDesktopServices>
#include <QUrl>
#include <QCoreApplication>
#include <QGuiApplication>
#include <QClipboard>
#include <QCryptographicHash>
#include <QDateTime>
#include <QMediaContent>
#include <QTextDocumentFragment>
#include <QNetworkConfiguration>
#include <QRegularExpression>
#include <random>
#include <QStorageInfo>
#include <QSet>
#include <algorithm>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace {
QString take(char *p) { if(!p) return {}; QString s=QString::fromUtf8(p); DZFree(p); return s; }
QVariantMap err(const QString &s) { return {{"error",s}}; }
QVariantMap success(bool ok, const QString &failure) { return ok ? QVariantMap{{"ok",true}} : err(failure); }
QVariantMap json(char *p) {
    QByteArray bytes=take(p).toUtf8(); QJsonParseError e;
    auto d=QJsonDocument::fromJson(bytes,&e);
    if(e.error!=QJsonParseError::NoError) return err("Invalid response from the audio engine");
    if(d.isArray()) return {{"items",d.array().toVariantList()}};
    auto r=d.object().toVariantMap(); if(r.contains("error")){if(r.value("error").toString().isEmpty())r.remove("error");else r["error"]="Service request failed";}return r;
}
QString idOf(const QVariantMap &v) { return v.value("id").toString(); }
QByteArray idBytes(const QVariantMap &v) { return idOf(v).toUtf8(); }
bool validID(const QString &id) { bool ok=false; auto n=id.toULongLong(&ok); return ok && n>0 && QString::number(n)==id; }
bool validStationID(const QString &id) { return QRegularExpression("^[A-Za-z0-9_.:=+-]{1,128}$").match(id).hasMatch(); }
QVariantList trackIDs(const QVariantList &tracks) {
    QVariantList out; QSet<QString> seen;
    if(tracks.size()>10000)return {};
    for(const auto &v:tracks){auto id=idOf(v.toMap());if(!validID(id)||v.toMap().value("isEpisode").toBool())return {};if(!seen.contains(id)){seen.insert(id);out.append(id);}}
    return out;
}
QString libraryType(const QString &kind) {
    if(kind=="favorites")return "track";if(kind=="profileArtists")return "artist";
    if(kind=="profileAlbums")return "album";if(kind=="playlists")return "playlist";if(kind=="favoritePodcasts")return "podcast";return {};
}
QVariantList readList(const QString &path) {
    QFile f(path); if(QFileInfo(path).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()>32*1024*1024) return {};
    auto d=QJsonDocument::fromJson(f.readAll()); return d.isArray()?d.array().toVariantList():QVariantList{};
}
bool privateWrite(const QString &path,const QByteArray &data) {
    QSaveFile f(path); f.setDirectWriteFallback(false);
    if(!f.open(QIODevice::WriteOnly)) return false;
    if(!f.setPermissions(QFileDevice::ReadOwner|QFileDevice::WriteOwner)) return false;
    if(f.write(data)!=data.size()) return false;
    return f.commit();
}
// Never traverse a substituted profile directory, or read a shared secret.
bool privateDirectory(const QString &path) {
    QFileInfo info(path);
    if(info.isSymLink())return false;
    if(!info.exists()&&!QDir().mkdir(path))return false;
    info.refresh();
    if(!info.isDir()||info.isSymLink()||info.ownerId()!=uint(getuid()))return false;
    return QFile::setPermissions(path,QFileDevice::ReadOwner|QFileDevice::WriteOwner|QFileDevice::ExeOwner);
}
bool readPrivateFile(const QString &path,QByteArray &out,qint64 limit) {
    QFileInfo info(path);QFile f(path);
    const auto forbidden=QFileDevice::ReadGroup|QFileDevice::WriteGroup|QFileDevice::ExeGroup|QFileDevice::ReadOther|QFileDevice::WriteOther|QFileDevice::ExeOther;
    if(!info.isFile()||info.isSymLink()||info.ownerId()!=uint(getuid())||(info.permissions()&forbidden)||info.size()<1||info.size()>limit||!f.open(QIODevice::ReadOnly))return false;
    out=f.read(limit+1);return !out.isEmpty()&&out.size()<=limit;
}
bool writeList(const QString &path,const QVariantList &list) {
    const auto data=QJsonDocument::fromVariant(list).toJson(QJsonDocument::Compact);
    return data.size()<=32*1024*1024&&privateWrite(path,data);
}
}

static qlonglong nowSeconds();

Engine::Engine(QObject *parent):QObject(parent) {
    browsePool_.setMaxThreadCount(1); playbackPool_.setMaxThreadCount(1); downloadPool_.setMaxThreadCount(1); artworkPool_.setMaxThreadCount(1); datePool_.setMaxThreadCount(1);castPool_.setMaxThreadCount(1);
    if(!ensurePrivateStorage()) {setMessage("Private storage unavailable or another instance is running");return;}
    if(OfflineStorage::hasMove(dir_)){
        storageMoving_=true;
        setMessage("Moving offline music…");
        const auto profile=dir_, config=configDir_;
        connect(&storageProgressTimer_,&QTimer::timeout,this,[this]{
            const int progress=storageWorkerProgress_.load();
            if(storageProgress_!=progress){storageProgress_=progress;emit offlineStorageProgressChanged();}
        });
        storageProgressTimer_.start(250);
        run([this,profile,config]{
            const auto progress=[this](qint64 copied,qint64 total){
                storageWorkerProgress_=total<0?-2:total==0?-1:int(100.0*copied/total);
                return !storageCancel_.load();
            };
            return QVariantMap{{"message",OfflineStorage::finishMove(profile,config,progress)}};
        },[this](const QVariantMap &result){
            storageProgressTimer_.stop();
            storageMoving_=false;
            initialise();
            storageMoveResult_=result.value("message").toString();
            if(configured_)setMessage(storageMoveResult_);
            emit offlineStorageChanged();
            emit accountChanged();
            emit settingsChanged();
            if(configured_&&network_.isOnline()&&savedSession())restoreSession();
        },true,&downloadPool_);
        return;
    }
    initialise();
}
void Engine::initialise(){
    QSettings settings(dir_+"/settings.ini",QSettings::IniFormat);
    historyEnabled_=settings.value("historyEnabled",true).toBool();
    connect(this,&Engine::offlineChanged,this,[this]{savedIdsDirty_=true;});
    quality_=qBound(0,settings.value("quality",2).toInt(),2);
    castEnabled_=settings.value("castEnabled",false).toBool();
    bufferMode_=qBound(0,settings.value("bufferMode",2).toInt(),3);
    bufferWifiOnly_=settings.value("bufferWifiOnly",true).toBool();
    downloadQuality_=qBound(-1,settings.value("downloadQuality",-1).toInt(),2);
    gapless_=settings.value("gapless",true).toBool();
    cacheMB_=qBound(256,settings.value("cacheMB",16384).toInt(),32768);
    albumGrid_=settings.value("albumGrid",false).toBool();purpleAccent_=settings.value("purpleAccent",true).toBool();
    QSettings appearance(rootDir_+"/settings.ini",QSettings::IniFormat);
    uiLanguage_=appearance.value("uiLanguage","system").toString();
    if(!QStringList({QStringLiteral("en"),QStringLiteral("ar"),QStringLiteral("eu"),QStringLiteral("bn"),QStringLiteral("bg"),QStringLiteral("ca"),QStringLiteral("zh-Hans"),QStringLiteral("zh-Hant"),QStringLiteral("zh-HK"),QStringLiteral("yue"),QStringLiteral("hr"),QStringLiteral("cs"),QStringLiteral("da"),QStringLiteral("nl"),QStringLiteral("et"),QStringLiteral("fi"),QStringLiteral("fr"),QStringLiteral("gl"),QStringLiteral("de"),QStringLiteral("el"),QStringLiteral("he"),QStringLiteral("hi"),QStringLiteral("hu"),QStringLiteral("id"),QStringLiteral("it"),QStringLiteral("ja"),QStringLiteral("ko"),QStringLiteral("lv"),QStringLiteral("lt"),QStringLiteral("ms"),QStringLiteral("nb"),QStringLiteral("fa"),QStringLiteral("pl"),QStringLiteral("pt"),QStringLiteral("ro"),QStringLiteral("ru"),QStringLiteral("sr"),QStringLiteral("sk"),QStringLiteral("sl"),QStringLiteral("es"),QStringLiteral("sw"),QStringLiteral("sv"),QStringLiteral("th"),QStringLiteral("tr"),QStringLiteral("uk"),QStringLiteral("ur"),QStringLiteral("vi"),QStringLiteral("system")}).contains(uiLanguage_))uiLanguage_="system";
    uiTextSize_=qBound(0,appearance.value("uiTextSize",1).toInt(),2);
    uiDensity_=qBound(0,appearance.value("uiDensity",1).toInt(),2);
    uiIconSize_=qBound(0,appearance.value("uiIconSize",1).toInt(),2);
    uiPlainBackground_=qBound(0,appearance.value("uiPlainBackground",0).toInt(),1);
    wifiOnly_=settings.value("wifiOnly",false).toBool();autoUpdatePlaylists_=settings.value("autoUpdatePlaylists",false).toBool();
    const auto storage=OfflineStorage::selected(dir_);
    storageOnCard_=storage.card;
    storageFolder_=storage.folder;
    cacheDirectory_=OfflineStorage::resolve(configDir_,storage);
    if(storage.valid&&!storage.card&&!privateDirectory(cacheDirectory_))cacheDirectory_.clear();
    cacheFd_=OfflineStorage::openCache(cacheDirectory_);
    cachePath_=OfflineStorage::anchoredPath(cacheFd_);
    storageWasAvailable_=offlineStorageAvailable();
    auto cfg=configDir_.toUtf8(),media=cachePath_.toUtf8(),selected=profileId_.toUtf8();
    configured_=SFSetProfileContext(selected.data())&&SFConfigure(cfg.data(),media.data(),cacheMB_)!=0;
    if(!configured_){setMessage("Could not initialise private engine configuration");return;}
    if(!storageWasAvailable_)setMessage(storageOnCard_?"Reconnect the microSD card to access offline music":"Offline storage unavailable");
    // Do not load personal records at all after sign-out. For a legacy saved
    // session allow the existing behaviour until the first verified login.
    QString owner;
    if(!linkedProfile()&&savedSession()&&readRetainedOwner(owner)&&(owner.isEmpty()||verifiedCacheOwner()==owner)){
        unlockLocalData();refreshOffline();restoreOfflineAccess();loadLibrarySnapshots();
    }
    connect(&changeTimer_,&QTimer::timeout,this,&Engine::syncPendingChanges);changeTimer_.start(10000);
    downloading_=!pendingDownloads_.isEmpty();downloadTotal_=pendingDownloads_.size();
    connect(&downloadTimer_,&QTimer::timeout,this,[this]{updateNetworkRoute();updateDownloadNetwork();});downloadTimer_.start(3000);
    connect(&bufferTimer_,&QTimer::timeout,this,[this]{retryRecovery();updateBuffer();});bufferTimer_.start(10000);
    connect(this,&Engine::queueChanged,this,[this]{if(bufferInFlight_)interruptBuffer();});
    connect(this,&Engine::libraryChanged,this,[this]{libraryRefreshTimes_.clear();});
    connect(&castTimer_,&QTimer::timeout,this,[this]{castNetworkChanged();if(casting_&&!castBusy_)castCommand("GET_STATUS");});
    connect(&timer_,&QTimer::timeout,this,[this]{poll();processQueueEdits();});timer_.start(350);
    connect(&sleepTimer_,&QTimer::timeout,this,&Engine::checkSleep);
    connect(&playlistTimer_,&QTimer::timeout,this,&Engine::updateDownloadedPlaylists);playlistTimer_.start(30*60*1000);
    networkOnline_=network_.isOnline();
    const auto route=network_.defaultConfiguration();
    networkRoute_=route.identifier();
    networkBearer_=route.bearerType();
    SFNetworkChanged(networkOnline_ ? 1 : 0);
    const auto networkChanged=[this]{
        updateNetworkRoute();
        if(!bufferNetworkAllowed())interruptBuffer();
        updateDownloadNetwork();
        castNetworkChanged();
    };
    connect(&network_,&QNetworkConfigurationManager::configurationChanged,this,networkChanged);
    connect(&network_,&QNetworkConfigurationManager::onlineStateChanged,this,networkChanged);
}
void Engine::updateNetworkRoute(){
    const bool online=network_.isOnline();
    const auto route=network_.defaultConfiguration();
    const auto id=route.identifier();
    const int bearer=route.bearerType();
    if(online==networkOnline_&&id==networkRoute_&&bearer==networkBearer_)return;

    const bool regained=online&&!networkOnline_;
    networkOnline_=online;
    networkRoute_=id;
    networkBearer_=bearer;
    ++networkRevision_;
    lastNetworkLoss_=nowSeconds();
    SFNetworkChanged(online ? 1 : 0);
    if(!online)return;

    emit networkRouteRestored();
    retryRecovery();
    if(!connected_){
        if(!loginPending_&&savedSession())restoreSession();
    }else if(regained){
        cacheOfflineArtwork();
        updateDownloadedPlaylists();
    }
}
bool Engine::ensurePrivateStorage(){
    rootDir_=QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    dir_=rootDir_;
    if(dir_.isEmpty()||QFileInfo(dir_).isSymLink()||!QDir().mkpath(dir_)||!privateDirectory(dir_))return false;
    lock_.reset(new QLockFile(rootDir_+"/engine.lock"));
    if(!lock_->tryLock(0))return false;
    if(!readRetainedOwner(rootOwner_))return false;
    const QString selection=rootDir_+"/active-profile";
    if(QFileInfo(selection).exists()||QFileInfo(selection).isSymLink()){
        QByteArray selected,secret;
        if(!readPrivateFile(selection,selected,80))return false;
        const auto parts=QString::fromLatin1(selected).split(':');
        if(parts.size()!=2||!validID(parts[0])||!validID(parts[1])||parts[0]!=rootOwner_||parts[0]==parts[1])return false;
        // A sign-out may have removed the session before the selection marker.
        // Only a genuinely absent credential permits recovery to the signed-out
        // main data path. A present but invalid credential still fails closed.
        const QFileInfo sessionInfo(sessionPath());
        if(!sessionInfo.exists()&&!sessionInfo.isSymLink()){
            if(!QFile::remove(selection))return false;
        }else{
            profileId_=parts[1];
            // Keep a recovery route to main even if credentials expired or a profile
            // directory is invalid. No automatic fallback to a different identity.
            if(!readPrivateFile(sessionPath(),secret,4096))return false;
            secret.fill('\0');
            const auto profiles=rootDir_+"/profiles",family=profiles+"/"+rootOwner_,target=family+"/"+profileId_;
            if(!privateDirectory(profiles)||!privateDirectory(family)||!privateDirectory(target))return false;
            dir_=target;
            QString owner;if(!readRetainedOwner(owner)||(!owner.isEmpty()&&owner!=profileId_))return false;
            // First-use preferences inherit network/quality policies, not queues or credentials.
            if(!QFileInfo(dir_+"/settings.ini").exists()&&!QFileInfo(dir_+"/settings.ini").isSymLink()){
                QSettings root(rootDir_+"/settings.ini",QSettings::IniFormat), child(dir_+"/settings.ini",QSettings::IniFormat);
                for(const auto &k:QStringList{"quality","gapless","cacheMB","albumGrid","purpleAccent","wifiOnly","bufferMode","bufferWifiOnly","downloadQuality"})if(root.contains(k))child.setValue(k,root.value(k));
                child.sync();if(child.status()!=QSettings::NoError)return false;
            }
            if(QFileInfo(dir_+"/settings.ini").isSymLink())return false;
        }
    }
    configDir_=dir_+"/engine-config";
    if(QFileInfo(configDir_).isSymLink())return false;
    QString marker=dir_+"/reset-cache";
    if(QFile::exists(marker)){
        const auto storage=OfflineStorage::selected(dir_);
        if(!storage.valid||(storage.card&&!OfflineStorage::clear(OfflineStorage::resolve(configDir_,storage))))
            return privateDirectory(configDir_);
        if(QDir(configDir_).exists()&&!QDir(configDir_).removeRecursively())return false;
        if(QFile::exists(dir_+"/offline.json")&&!QFile::remove(dir_+"/offline.json"))return false;
        if(QFile::exists(dir_+"/download-queue.json")&&!QFile::remove(dir_+"/download-queue.json"))return false;
        if(QFile::exists(dir_+"/download-exclusions.json")&&!QFile::remove(dir_+"/download-exclusions.json"))return false;
        // Audio-only reset must not release ownership of remaining personal records.
        if(!QFile::remove(marker))return false;
    }
    return privateDirectory(configDir_);
}
Engine::~Engine(){storageCancel_=true;bufferTimer_.stop();timer_.stop();playlistTimer_.stop();sleepTimer_.stop();downloadTimer_.stop();castTimer_.stop();changeTimer_.stop();SFNetworkStop();SFCastAbort();SFInterruptDownload();browsePool_.waitForDone();playbackPool_.waitForDone();downloadPool_.waitForDone();SFEndDownload();castPool_.waitForDone();SFCastStop();artworkPool_.waitForDone();datePool_.waitForDone();stopRadio();if(ready())DZStop();if(cacheFd_>=0)::close(cacheFd_);}
void Engine::loadLocal(){savedIdsDirty_=true;offline_=readList(dir_+"/offline.json");artists_=readList(dir_+"/artists.json");recent_=readList(dir_+"/recent.json");radios_=readList(dir_+"/radios.json");pinned_=readList(dir_+"/pinned.json");downloadExclusions_=readList(dir_+"/download-exclusions.json");}
void Engine::unlockLocalData(){
    if(localDataUnlocked_)return;
    localDataUnlocked_=true;
    loadLocal();
    loadAlbumCatalogs();
    pendingDownloads_=readList(dir_+"/download-queue.json");
    pendingChanges_=readList(dir_+"/pending-changes.json");
    librarySnapshots_=readList(dir_+"/library-snapshots.json");
    manuallyPaused_=QSettings(dir_+"/settings.ini",QSettings::IniFormat).value("downloadsPaused",false).toBool();
    downloading_=!pendingDownloads_.isEmpty();downloadTotal_=pendingDownloads_.size();downloadDone_=downloadFailed_=0;
    if(downloading_)downloadStatus_=(manuallyPaused_?QString("Paused · "):QString("Waiting for connection · "))+QString::number(downloadTotal_)+" remaining";
}
void Engine::storeLocal(){if(!configured_||!localDataUnlocked_)return;if(!writeList(dir_+"/offline.json",offline_)||!writeList(dir_+"/artists.json",artists_))setMessage("Could not save library metadata");}
void Engine::setMessage(const QString &s){if(message_!=s){message_=s;emit messageChanged();}}
void Engine::run(Work work,Done done,bool count,QThreadPool *pool){
    if(count){++active_;emit busyChanged();}
    auto *w=new QFutureWatcher<QVariantMap>(this);
    connect(w,&QFutureWatcher<QVariantMap>::finished,this,[this,w,done,count]{auto r=w->result();w->deleteLater();if(count){--active_;emit busyChanged();}if(!signingOut_)done(r);});
    w->setFuture(QtConcurrent::run(pool?pool:&browsePool_,work));
}
bool Engine::savedSession()const{QByteArray secret;const bool ok=configured_&&readPrivateFile(sessionPath(),secret,4096);secret.fill('\0');return ok;}
// Local offline-access policy, not a server-issued Deezer licence. It is bound
// to the saved session and expires thirty days after a successful paid login.
static const qlonglong offlineWindow=30LL*24*60*60;
static qlonglong nowSeconds(){return QDateTime::currentMSecsSinceEpoch()/1000;}
static QByteArray sessionDigest(const QByteArray &session){return QCryptographicHash::hash(session,QCryptographicHash::Sha256).toHex();}
bool Engine::premium()const{
    if(connected_)return account_.value("premium").toBool();
    const auto now=nowSeconds();return offlineReady_&&verifiedAt_>0&&now>=verifiedAt_&&now-verifiedAt_<offlineWindow;
}
void Engine::revokeOfflineAccess(){
    verifiedAt_=0;offlineReady_=false;QFile::remove(dir_+"/offline-access.json");
}
void Engine::rememberOnlineVerification(const QByteArray &secret){
    if(!connected_||!premium()||account_.value("userId").toString().isEmpty()){revokeOfflineAccess();return;}
    const auto now=nowSeconds();
    QVariantMap receipt{{"userId",account_.value("userId").toString()},{"verifiedAt",now},{"sessionHash",QString::fromLatin1(sessionDigest(secret))}};
    if(privateWrite(dir_+"/offline-access.json",QJsonDocument::fromVariant(receipt).toJson(QJsonDocument::Compact)))verifiedAt_=now;
    else {revokeOfflineAccess();setMessage("Could not save offline verification; online playback still works");}
}
void Engine::restoreOfflineAccess(){
    if(!localDataUnlocked_||!savedSession()||offline_.isEmpty())return;
    QFile f(dir_+"/offline-access.json"), session(sessionPath());
    if(QFileInfo(f.fileName()).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()>4096||!session.open(QIODevice::ReadOnly))return;
    const auto receipt=QJsonDocument::fromJson(f.readAll()).object().toVariantMap();
    QString retainedOwner;if(!readRetainedOwner(retainedOwner)||(!retainedOwner.isEmpty()&&receipt.value("userId").toString()!=retainedOwner))return;
    const auto t=receipt.value("verifiedAt").toLongLong(), now=nowSeconds();
    QByteArray secret=session.read(4096);const auto digest=sessionDigest(secret);secret.fill('\0');
    if(t<=0||now<t||now-t>=offlineWindow||receipt.value("userId").toString().isEmpty()||receipt.value("sessionHash").toByteArray()!=digest)return;
    if(!SFInitCacheOnly()){setMessage("Could not initialise the offline audio cache");return;}
    verifiedAt_=t;offlineReady_=true;offlineMode_=true;lastFinished_=DZFinishedCount();
    DZSetGapless(0);emit accountChanged();
}
// Return false on a malformed or substituted marker, never treating it as
// an unrestricted cache. Absence is the pre-0.12.2 compatibility case.
bool Engine::readRetainedOwner(QString &owner) const {
    owner.clear();const QString path=dir_+"/cache-owner";QFileInfo info(path);
    if(info.isSymLink())return false;
    if(!info.exists())return true;
    const QFileDevice::Permissions forbidden=QFileDevice::ReadGroup|QFileDevice::WriteGroup|QFileDevice::ExeGroup|QFileDevice::ReadOther|QFileDevice::WriteOther|QFileDevice::ExeOther;
    QFile f(path);if(!info.isFile()||info.ownerId()!=uint(getuid())||(info.permissions()&forbidden)||info.size()<1||info.size()>32||!f.open(QIODevice::ReadOnly))return false;
    owner=QString::fromLatin1(f.readAll());return validID(owner);
}
QString Engine::verifiedCacheOwner() const {
    if(connected_&&validID(account_.value("userId").toString()))return account_.value("userId").toString();
    // An expired receipt can still identify the account that owns retained
    // storage. It cannot restore playback entitlement without a new login.
    QFile receipt(dir_+"/offline-access.json"), session(sessionPath());
    if(!savedSession()||QFileInfo(receipt.fileName()).isSymLink()||!receipt.open(QIODevice::ReadOnly)||receipt.size()>4096||!session.open(QIODevice::ReadOnly))return {};
    const auto r=QJsonDocument::fromJson(receipt.readAll()).object().toVariantMap();
    auto secret=session.read(4096);auto digest=sessionDigest(secret);secret.fill('\0');
    auto owner=r.value("userId").toString();return validID(owner)&&r.value("sessionHash").toByteArray()==digest?owner:QString();
}
bool Engine::hasUnownedData()const{
    for(const auto &name:QStringList{"offline.json","artists.json","recent.json","radios.json","pinned.json","download-exclusions.json","download-queue.json","pending-changes.json","library-snapshots.json","album-catalogs.json"}){
        const QFileInfo info(dir_+"/"+name);if(info.isSymLink())return true;
        if(info.exists()){
            QFile f(info.filePath());if(!info.isFile()||info.size()>32*1024*1024||!f.open(QIODevice::ReadOnly))return true;
            QJsonParseError e;auto doc=QJsonDocument::fromJson(f.readAll(),&e);if(e.error!=QJsonParseError::NoError||!doc.isArray()||!doc.array().isEmpty())return true;
        }
    }
    return storageOnCard_||(!cachePath_.isEmpty()&&!QDir(cachePath_).entryList(QDir::AllEntries|QDir::NoDotAndDotDot|QDir::Hidden|QDir::System).isEmpty());
}
void Engine::login(const QString &session){
    if(!configured_||signingOut_||connected_||loginPending_)return;
    QByteArray secret=session.trimmed().toUtf8();
    if(secret.isEmpty()||secret.size()>4096||secret.contains('\n')||secret.contains('\r')||secret.contains(';')){setMessage("Enter your own Deezer session token");return;}
    if(savedSession()){QFile f(sessionPath());if(!f.open(QIODevice::ReadOnly)||f.read(4096)!=secret){setMessage("Sign out before changing sessions");return;}}
    QString retainedOwner;if(!readRetainedOwner(retainedOwner)){setMessage("Retained account ownership is invalid; sign-in blocked");return;}
    if(linkedProfile()){
        if(!savedSession()||(!retainedOwner.isEmpty()&&retainedOwner!=profileId_)||(retainedOwner.isEmpty()&&hasUnownedData())){setMessage("Linked profile storage or credential could not be verified; return to main profile");return;}
        retainedOwner=profileId_;
    }else if(retainedOwner.isEmpty()&&savedSession())retainedOwner=verifiedCacheOwner();
    if(!savedSession()&&retainedOwner.isEmpty()&&hasUnownedData()){setMessage("Retained account data has no verified owner. Sign-in blocked to protect it");return;}
    const QString pinDir=cachePath_,metadataPath=dir_+"/offline.json",selected=profileId_,primary=rootOwner_;
    const int loginRoute=networkRevision_;
    loginPending_=true;emit accountChanged();
    run([secret,retainedOwner,pinDir,metadataPath,selected,primary]()mutable{
        if(!selected.isEmpty()){
            auto p=primary.toUtf8(),id=selected.toUtf8();
            if(!SFVerifyLinkedProfile(secret.data(),p.data(),id.data()))return QVariantMap{{"error","Linked profile could not be verified"},{"linkedMismatch",true}};
        }
        // A new credential must first prove ownership. A rejected credential
        // never enters the shared player, and no cache is exposed to it.
        if(!retainedOwner.isEmpty()){auto owner=retainedOwner.toUtf8();if(!SFVerifyRetainedAccount(secret.data(),owner.data()))return QVariantMap{{"error","Retained download account not verified"},{"retainedMismatch",true}};}
        // Pins are process-local in the Go cache. Re-establish them after
        // owner verification and BEFORE DZInit can initialise/evict cache.
        if(!retainedOwner.isEmpty()&&!pinDir.isEmpty()){
            QVariantList ids;for(const auto &v:readList(metadataPath))if(validID(idOf(v.toMap())))ids.append(idOf(v.toMap()));
            auto d=pinDir.toUtf8(),j=QJsonDocument::fromVariant(ids).toJson(QJsonDocument::Compact);
            if(!SFSetPins(d.data(),j.data()))return err("Could not protect retained downloads");
        }
        if(!DZInit(secret.data()))return QVariantMap{{"error","Could not connect to Deezer"},{"loginError",int(DZLoginErrorKind())}};
        auto r=json(DZAccountJSON());if(!retainedOwner.isEmpty()&&r.value("userId").toString()!=retainedOwner)return QVariantMap{{"error","Unexpected account"},{"unexpectedAccount",true}};return r;
    },[this,secret,loginRoute](const QVariantMap&r){
        loginPending_=false;
        if(r.value("unexpectedAccount").toBool()){revokeOfflineAccess();DZStop();setMessage("Account mismatch; application closed to protect retained downloads");QCoreApplication::quit();return;}
        // A route may recover while the saved login worker is still busy.
        // Retry against the new route using the same credential and ownership checks.
        if(r.contains("error")&&r.value("loginError").toInt()!=1&&loginRoute!=networkRevision_&&networkAvailable()&&savedSession()){
            restoreSession();
            return;
        }
        if(r.value("linkedMismatch").toBool()){setMessage("Linked profile could not be verified. Retry or return to main profile");emit accountChanged();return;}
        if(r.value("retainedMismatch").toBool()){setMessage("Sign in to the account that owns your retained data");emit accountChanged();return;}
        if(r.contains("error")||!r.value("loggedIn").toBool()){
            if(r.value("loginError").toInt()==1){if(offlineReady_)DZStop();revokeOfflineAccess();status_="Stopped";emit playbackChanged();}
            setMessage(offlineReady_?"Connection unavailable; downloads remain available":"Deezer account could not be verified");emit accountChanged();return;
        }
        const auto uid=r.value("userId").toString();
        if(!validID(uid)||!privateWrite(dir_+"/cache-owner",uid.toLatin1())){
            DZStop();setMessage("Could not protect account data; sign-in cancelled");QCoreApplication::quit();return;
        }
        if(!linkedProfile())rootOwner_=uid;
        account_=r;connected_=true;knownFavourites_.clear();loadingFavourites_.clear();libraryRefreshTimes_.clear();
        unlockLocalData();
        if(!premium()){if(offlineMode_)DZStop();revokeOfflineAccess();status_="Stopped";emit playbackChanged();}
        if(!linkedProfile()&&!privateWrite(sessionPath(),secret)){revokeOfflineAccess();setMessage("Signed in, but could not save session");}
        else {setMessage(premium()?QString():QString("Signed in; a paid account is required for music downloads"));rememberOnlineVerification(secret);}
        DZSetQuality(quality_);if(!offlineMode_)DZSetGapless(gapless_?1:0);
        // Cached snapshots are restored by unlockLocalData; online favourite
        // state should still be fetched fresh, as before.
        emit accountChanged();emit artistsChanged();emit recentChanged();emit radiosChanged();emit pinsChanged();emit pendingChangesChanged();++libraryRevision_;emit libraryStateChanged();
        refreshOffline();refreshFavorites("track");updateDownloadNetwork();
        QTimer::singleShot(3000,this,[this]{if(connected_&&!signingOut_&&!profileSelecting_)cacheOfflineArtwork();});
        QTimer::singleShot(5000,this,[this]{updateDownloadedPlaylists();});
    },false,&browsePool_);
}
void Engine::importMacSession(){
    if(!configured_||linkedProfile()||signingOut_||connected_||loginPending_||savedSession()){setMessage("Existing account is not replaced by an import");return;}
    const auto path=rootDir_+"/session-inbox";QFileInfo info(path);QFile f(path);
    const QFileDevice::Permissions forbidden=QFileDevice::ReadGroup|QFileDevice::WriteGroup|QFileDevice::ExeGroup|QFileDevice::ReadOther|QFileDevice::WriteOther|QFileDevice::ExeOther;
    if(!info.isFile()||info.isSymLink()||info.ownerId()!=uint(getuid())||(info.permissions()&forbidden)||info.size()<1||info.size()>4096||!f.open(QIODevice::ReadOnly)){setMessage("No private Mac sign-in import available");return;}
    const auto age=info.lastModified().secsTo(QDateTime::currentDateTimeUtc());if(age<0||age>900){f.close();QFile::remove(path);setMessage("Mac sign-in import expired; sign in again");return;}
    auto secret=f.read(4096);f.close();if(!QFile::remove(path)){secret.fill('\0');setMessage("Cannot remove the one-time import");return;}
    login(QString::fromUtf8(secret));secret.fill('\0');
}
void Engine::restoreSession(){if(!savedSession())return;QFile f(sessionPath());if(f.open(QIODevice::ReadOnly))login(QString::fromUtf8(f.read(4096)));}
bool Engine::resetCacheOnNextLaunch(){
    if(!localDataUnlocked_){setMessage("Sign in to manage retained downloads");return false;}
    if(!offlineStorageAvailable()||OfflineStorage::hasMove(dir_)){setMessage("Reconnect offline storage before clearing downloads");return false;}
    if(!configured_||loginPending_||casting()||castBusy_||busy()||downloading_||bufferInFlight_||removingDownloads_||switching_||(status_!="Stopped"&&status_!="Error")){setMessage("Stop playback and finish other operations first");return false;}
    if(!privateWrite(dir_+"/reset-cache",QByteArray("1"))){setMessage("Unable to schedule cache deletion");return false;}
    QCoreApplication::quit();return true;
}
void Engine::forgetSession(){
    if(!configured_||!lock_||!lock_->isLocked()||signingOut_||profileSelecting_||loginPending_||casting()||castBusy_||busy()||syncingChanges_||playlistSyncActive_||bufferInFlight_||removingDownloads_||switching_){setMessage("Stop Cast and finish other operations first");return;}
    // A waiting or manually paused queue is not an obstacle to sign-out.
    // Never cancel the queue to end a live transfer: pause and retry instead.
    if(downloadInFlight_){pauseDownloads();setMessage("Downloads paused; sign out again after the current transfer stops");return;}
    QString previousOwner;if(!readRetainedOwner(previousOwner)){setMessage("Retained account ownership is invalid; sign-out cancelled");return;}
    const QString verified=verifiedCacheOwner();
    const QString owner=verified.isEmpty()?(previousOwner.isEmpty()&&linkedProfile()&&!hasUnownedData()?profileId_:previousOwner):verified;
    if(!validID(owner)||(linkedProfile()&&owner!=profileId_)||(!previousOwner.isEmpty()&&previousOwner!=owner)){setMessage("Connect to Deezer to verify ownership before signing out");return;}
    if(localDataUnlocked_&&!pendingDownloads_.isEmpty()&&!persistDownloads()){setMessage("Could not preserve download queue; sign-out cancelled");return;}
    if(!privateWrite(dir_+"/cache-owner",owner.toLatin1())){setMessage("Could not protect retained account data; sign-out cancelled");return;}
    // Validate the selection before touching credentials. In particular, never
    // use sign-out to switch a still-authenticated process to another owner.
    const auto marker=rootDir_+"/active-profile";
    if(linkedProfile()){
        QByteArray selected;
        if(!validID(rootOwner_)||!readPrivateFile(marker,selected,80)||selected!=(rootOwner_+":"+profileId_).toLatin1()){setMessage("Profile selection invalid; sign-out cancelled");return;}
    }else if(QFileInfo(marker).exists()||QFileInfo(marker).isSymLink()){setMessage("Unexpected profile selection; sign-out cancelled");return;}
    // Remove only credentials and offline authorisation, never personal data.
    if((QFile::exists(rootDir_+"/session-inbox")||QFileInfo(rootDir_+"/session-inbox").isSymLink())&&!QFile::remove(rootDir_+"/session-inbox")){setMessage("Could not remove the pending sign-in import");return;}
    if((QFile::exists(sessionPath())||QFileInfo(sessionPath()).isSymLink())&&!QFile::remove(sessionPath())){setMessage("Could not remove the saved session");return;}
    // Delete the shared session first. If marker removal fails or the process
    // dies here, next startup can recover only to a signed-out main profile.
    if(linkedProfile()&&!QFile::remove(marker))setMessage("Signed out; profile selection will be cleared on restart");
    signingOut_=true;localDataUnlocked_=false;
    cancelRecovery();stopRadio();if(ready())DZStop();
    revokeOfflineAccess();connected_=false;account_.clear();offlineMode_=false;
    downloading_=false;status_="Stopped";current_.clear();queue_.clear();queueOrder_.clear();queueEdits_.clear();index_=-1;position_=duration_=0;format_.clear();downloadStatus_.clear();
    // All retained lists stay on disk untouched; accessors hide them and the
    // next process loads them only after the owner has authenticated.
    emit accountChanged();emit offlineChanged();emit artistsChanged();emit recentChanged();emit radiosChanged();emit pinsChanged();emit pendingChangesChanged();++libraryRevision_;emit libraryStateChanged();emit currentChanged();emit queueChanged();emit playbackChanged();emit positionChanged();emit artworkChanged();
    restartApplication();
}
void Engine::restartApplication(){
    restartRequested_=true;
    QCoreApplication::quit();
}
bool Engine::profileIdle() const {
    return !signingOut_&&!profileSelecting_&&!loginPending_&&!busy()&&!switching_&&!casting()&&!castBusy_&&!downloadInFlight_&&!bufferInFlight_&&!removingDownloads_&&!syncingChanges_&&!playlistSyncActive_;
}
void Engine::selectFamilyProfile(int token,const QString &id) {
    auto reject=[this,token](const QString &message){QTimer::singleShot(0,this,[this,token,message]{emit response(token,err(message));});};
    if(!lock_||!lock_->isLocked()||!profileIdle()){reject("Pause downloads, stop Cast and finish other operations, then retry");return;}
    if(id=="main"&&linkedProfile()) {profileSelecting_=true;QTimer::singleShot(0,this,[this,token]{profileSelecting_=false;finishProfileSelection(token,"main");});return;}
    if(!configured_||!connected_||!networkAvailable()||!validID(rootOwner_)||!validID(id)||id==rootOwner_||id==account_.value("userId").toString()){reject("Linked profile unavailable");return;}
    const auto path=sessionPath(),primary=rootOwner_;
    profileSelecting_=true;
    run([path,primary,id]{QByteArray secret;if(!readPrivateFile(path,secret,4096))return err("Private session unavailable");auto p=primary.toUtf8(),i=id.toUtf8();bool ok=SFVerifyLinkedProfile(secret.data(),p.data(),i.data());secret.fill('\0');return success(ok,"Linked profile sign-in could not be verified");},[this,token,id](const QVariantMap &r){profileSelecting_=false;if(r.contains("error")){emit response(token,r);return;}finishProfileSelection(token,id);});
}
void Engine::finishProfileSelection(int token,const QString &id) {
    if(!profileIdle()){emit response(token,err("Another operation started. Pause downloads and retry"));return;}
    if(localDataUnlocked_&&!pendingDownloads_.isEmpty()&&!persistDownloads()){emit response(token,err("Could not preserve download queue"));return;}
    const auto marker=rootDir_+"/active-profile";
    if(QFileInfo(marker).isSymLink()){emit response(token,err("Profile selection file is invalid"));return;}
    const bool saved=id=="main"?(!QFile::exists(marker)||QFile::remove(marker)):privateWrite(marker,(rootOwner_+":"+id).toLatin1());
    if(!saved){emit response(token,err("Could not save profile selection"));return;}
    // The running player and cache are never reassigned to another account.
    // Old callbacks are suppressed and all workers finish in the destructor.
    signingOut_=true;cancelRecovery();stopRadio();if(ready())DZStop();
    emit response(token,QVariantMap{{"ok",true}});
    restartApplication();
}
QVariantMap Engine::pipeRequest(const QString &kind,const QString &arg,const QString &userId,const QString &path) const {
    QFile f(path);
    if(!validID(userId)||QFileInfo(path).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()<1||f.size()>4096)return err("Saved account session unavailable");
    QByteArray session=f.read(4096),uid=userId.toUtf8(),k=kind.toUtf8(),a=arg.toUtf8();
    auto r=json(SFPipe(session.data(),uid.data(),k.data(),a.data()));session.fill('\0');return r;
}
// Catalogs hold only numeric public IDs and their service order; they are
// stored inside the active profile, never shared or read after sign-out.
void Engine::loadAlbumCatalogs(){
    albumCatalogs_.clear();QByteArray raw;
    if(!readPrivateFile(dir_+"/album-catalogs.json",raw,32*1024*1024))return;
    const auto doc=QJsonDocument::fromJson(raw);if(!doc.isArray())return;
    for(const auto &v:doc.array().toVariantList()){
        const auto m=v.toMap();const auto ids=m.value("tracks").toList();const auto album=idOf(m);
        if(!validID(album)||ids.isEmpty()||ids.size()>5000||albumCatalogs_.size()>=10000)continue;
        bool valid=true;for(const auto &x:ids)if(!validID(x.toString())){valid=false;break;}
        if(valid)albumCatalogs_.insert(album,ids);
    }
}
bool Engine::rememberAlbumCatalog(const QString &album,const QVariantMap &result){
    if(!localDataUnlocked_||!connected_||profileSelecting_||signingOut_||!validID(album)||result.contains("error")||!result.value("complete").toBool())return false;
    const auto rows=result.value("tracks").toList();if(rows.isEmpty()||rows.size()>5000)return false;
    QVariantList ids;QSet<QString> members;
    for(const auto &v:rows){const auto id=idOf(v.toMap());if(!validID(id))return false;ids.append(id);members.insert(id);}
    auto catalogs=albumCatalogs_;catalogs[album]=ids;
    if(catalogs.size()>10000)return false;
    QVariantList records;for(auto i=catalogs.constBegin();i!=catalogs.constEnd();++i)records.append(QVariantMap{{"id",i.key()},{"tracks",i.value()}});
    if(catalogs!=albumCatalogs_&&!writeList(dir_+"/album-catalogs.json",records))return false;
    albumCatalogs_=catalogs;
    // Backfill legacy records only on an exact track-ID match; never guess
    // from the title or change an existing different album identity.
    auto saved=offline_;bool changed=false;
    for(int i=0;i<saved.size();++i){auto t=saved[i].toMap();if(members.contains(idOf(t))&&!validID(t.value("albumId").toString())){t["albumId"]=album;saved[i]=t;changed=true;}}
    if(changed){if(!writeList(dir_+"/offline.json",saved)){emit offlineChanged();return false;}offline_=saved;}
    emit offlineChanged();return true;
}
bool Engine::rememberOfflineTrackAlbum(const QString &id,const QVariantMap &result){
    const auto album=result.value("albumId").toString();
    if(!localDataUnlocked_||!connected_||profileSelecting_||signingOut_||!validID(id)||!validID(album)||result.contains("error"))return false;
    auto saved=offline_;bool changed=false;
    for(int i=0;i<saved.size();++i){auto t=saved[i].toMap();if(idOf(t)!=id)continue;
        if(validID(t.value("albumId").toString())&&t.value("albumId").toString()!=album)return false;
        t["albumId"]=album;if(!result.value("albumName").toString().isEmpty())t["albumName"]=result.value("albumName");saved[i]=t;changed=true;break;
    }
    if(!changed)return false;
    if(!writeList(dir_+"/offline.json",saved))return false;offline_=saved;emit offlineChanged();return true;
}
QVariantMap Engine::cachedLibrary(const QString &kind) const {
    const auto owner=changeOwner(), type=libraryType(kind);
    if(owner.isEmpty()||type.isEmpty()||signingOut_||profileSelecting_)return {};
    for(const auto &v:librarySnapshots_){const auto row=v.toMap();if(row.value("owner").toString()==owner&&row.value("kind").toString()==type)return {{"items",row.value("rows").toList()},{"cached",true},{"libraryVersion",librarySnapshotVersions_.value(type,1)}};}
    return {};
}
int Engine::requestLibrary(const QString &kind,bool force){
    const auto type=libraryType(kind);
    const auto age=nowSeconds()-libraryRefreshTimes_.value(type,0);
    if(!force&&!type.isEmpty()&&connected_&&networkAvailable()&&!libraryRequests_.contains(kind)&&libraryRefreshTimes_.contains(type)&&age>=0&&age<60){
        const auto snapshot=cachedLibrary(kind);
        if(snapshot.contains("items")){
            const int token=++token_; const auto owner=changeOwner();
            QTimer::singleShot(0,this,[this,token,owner,snapshot]{
                if(signingOut_||profileSelecting_||owner.isEmpty()||changeOwner()!=owner){emit response(token,err("Library unavailable"));return;}
                // If a mutation occurred, the page's libraryChanged handler
                // requests a fresh result after this queued response.
                emit response(token,snapshot);
            });return token;
        }
    }
    return request(kind,QString());
}
void Engine::finishLibraryRequest(const QString &kind,int token,const QVariantMap &r){
    const auto tokens=libraryRequests_.take(kind);
    QVariantMap result=r;
    if(acceptLibrary(kind,r))result["libraryVersion"]=librarySnapshotVersions_.value(libraryType(kind),1);
    if(tokens.isEmpty())emit response(token,result);
    else for(int waiting:tokens)emit response(waiting,result);
}
int Engine::request(const QString &kind,const QString &arg) {
    int token=++token_;
    if(kind=="switchProfile"){selectFamilyProfile(token,arg);return token;}
    if(kind=="familyProfiles"&&connected_&&networkAvailable()){
        const auto path=sessionPath(),primary=rootOwner_,active=account_.value("userId").toString();
        run([path,primary,active]{QByteArray secret;if(!readPrivateFile(path,secret,4096))return err("Private session unavailable");auto p=primary.toUtf8(),a=active.toUtf8();auto r=json(SFFamilyList(secret.data(),p.data(),a.data()));secret.fill('\0');return r;},[this,token](const QVariantMap&r){emit response(token,r);});return token;
    }
    if(!connected_||!networkAvailable()){
        const auto owner=changeOwner(),k=libraryType(kind);
        if(!k.isEmpty()&&!owner.isEmpty()){auto snapshot=cachedLibrary(kind);if(snapshot.contains("items")){QTimer::singleShot(0,this,[this,token,owner,snapshot]{if(signingOut_||profileSelecting_||changeOwner()!=owner){emit response(token,err("Library unavailable"));return;}emit response(token,snapshot);});return token;}}
        QTimer::singleShot(0,this,[this,token]{emit response(token,err("Sign in to browse"));});return token;
    }
    if(arg.isEmpty()&&!libraryType(kind).isEmpty()){
        if(libraryRequests_.contains(kind)){libraryRequests_[kind].append(token);return token;}
        libraryRequests_[kind].append(token);
    }
    if(kind=="album"||kind=="offlineAlbumCatalog"||kind=="offlineTrackAlbum"){
        const bool background=kind!="album",link=kind=="offlineTrackAlbum";
        if(!validID(arg)||!localDataUnlocked_||profileSelecting_||signingOut_){QTimer::singleShot(0,this,[this,token]{emit response(token,err("Album details unavailable"));});return token;}
        run([arg,link]{auto a=arg.toUtf8();return json(link?SFTrackLinks(a.data()):SFAlbumCatalog(a.data()));},[this,token,arg,background,link](const QVariantMap&r){
            const bool saved=link?rememberOfflineTrackAlbum(arg,r):rememberAlbumCatalog(arg,r);
            if(background&&!saved&&!r.contains("error")){emit response(token,err("Album details could not be saved"));return;}
            emit response(token,r);
        },!background,background?&datePool_:&browsePool_);return token;
    }
    if(kind=="favoritePodcasts"||kind=="editorialList"||kind=="editorialSelection"||kind=="editorialReleases"||kind=="artistInfo"||kind=="albumInfo"||kind=="radioSearch"||kind=="discover"||kind=="favoriteDates"||kind=="flowConfigs"||kind=="madeForMe"||kind=="flowConfig"||kind=="smartTracklist"||kind=="syncedLyrics"||kind=="playlistDetails"||kind=="artistTours"||kind=="albumCredits"){
        const auto path=sessionPath(), uid=account_.value("userId").toString();
        run([this,kind,arg,path,uid]{return pipeRequest(kind,arg,uid,path);},[this,token,kind](const QVariantMap&r){if(kind=="favoritePodcasts")finishLibraryRequest(kind,token,r);else emit response(token,r);},kind!="favoriteDates",kind=="favoriteDates"?&datePool_:&browsePool_);return token;
    }
    if(kind=="profileArtists" || kind=="profileAlbums"){
        const QString path=sessionPath();
        const QString userId=account_.value("userId").toString();
        run([kind,path,userId]{
            QFile f(path);
            if(userId.isEmpty()||QFileInfo(path).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()<1||f.size()>4096)
                return err("Saved account session unavailable");
            QByteArray session=f.read(4096), tab=kind=="profileArtists"?QByteArray("artists"):QByteArray("albums"), uid=userId.toUtf8();
            auto r=json(SFProfileLibrary(session.data(),tab.data(),uid.data()));
            session.fill('\0');
            if(r.contains("error"))return err("Could not load your saved Deezer collection. Check the connection and retry.");
            return r;
        },[this,token,kind](const QVariantMap&r){finishLibraryRequest(kind,token,r);});
        return token;
    }
    run([kind,arg]{QByteArray a=arg.toUtf8();
        if(kind=="search")return json(DZSearchJSON(a.data()));
        if(kind=="favorites")return json(DZFavoritesJSON());
        if(kind=="playlists")return json(DZPlaylistsJSON());
        if(kind=="playlist")return json(DZPlaylistTracksJSON(a.data()));
        if(kind=="artist")return json(DZArtistProfileJSON(a.data()));
        if(kind=="flow")return json(DZFlowJSON());
        if(kind=="charts")return json(DZChartsJSON());
        if(kind=="radio")return json(DZTrackMixJSON(a.data()));
        if(kind=="artistRadio")return json(DZArtistMixJSON(a.data()));
        if(kind=="podcasts")return json(DZSearchPodcastsJSON(a.data()));
        if(kind=="episodes")return json(DZPodcastEpisodesJSON(a.data()));
        if(kind=="lyrics")return json(DZLyricsJSON(a.data()));
        if(kind=="trackLinks")return json(SFTrackLinks(a.data()));
        if(kind=="favoriteIds")return json(DZFavoriteIDsJSON());
        return err("Unsupported request");
    },[this,token,kind](const QVariantMap &r){if(!libraryType(kind).isEmpty())finishLibraryRequest(kind,token,r);else emit response(token,r);});return token;
}
QVariantList Engine::queue() const {
    if(queueOrder_.isEmpty())return queue_;
    QVariantList displayed;
    displayed.reserve(queueOrder_.size());
    for(int row:queueOrder_)displayed.append(queue_[row]);
    return displayed;
}

int Engine::queueRow(int displayedRow) const {
    return queueOrder_.isEmpty()?displayedRow:queueOrder_.value(displayedRow,-1);
}

void Engine::updateQueueOrder() {
    queueOrder_.clear();
    if(!shuffle_||offlineMode_||radioActive_||episode_)return;
    const auto rows=QJsonDocument::fromJson(take(SFQueueOrderJSON()).toUtf8()).array();
    if(rows.size()!=queue_.size())return;
    QList<int> order;
    QSet<int> seen;
    order.reserve(rows.size());
    for(const auto &value:rows){
        const int row=value.toInt(-1);
        if(row<0||row>=queue_.size()||seen.contains(row))return;
        order.append(row);
        seen.insert(row);
    }
    queueOrder_.swap(order);
}

void Engine::playList(const QVariantList &tracks,int i,bool flow){
    playCollection(tracks,i,flow,false);
}

bool Engine::playCollection(const QVariantList &tracks,int row,bool flow,bool shuffled) {
    if(casting()){setMessage("Disconnect Cast before changing the local queue");return false;}
    if(!connected_||!premium()){setMessage("Sign in with an eligible paid Deezer account first");return false;}
    if(switching_){setMessage("Wait for the current queue change to finish");return false;}
    if(!ready()||row<0||row>=tracks.size())return false;
    if(tracks.size()>10000){setMessage("Queue is full");return false;}
    for(const auto &item:tracks)if(idOf(item.toMap()).isEmpty()){setMessage("Invalid track metadata");return false;}
    startMusic(tracks,row,shuffled,flow);
    return true;
}

void Engine::playOffline(const QVariantList &tracks,int i){
    playOfflineCollection(tracks,i,false);
}

bool Engine::playOfflineCollection(const QVariantList &tracks,int row,bool shuffled) {
    if(casting()){setMessage("Disconnect Cast before changing the local queue");return false;}
    if(!offlineStorageAvailable()){setMessage("Reconnect the microSD card to play downloads");return false;}
    if(!ready()||!premium()){setMessage("Connect to Deezer once to verify offline access");return false;}
    if(switching_||row<0||row>=tracks.size())return false;
    const auto cache=cacheIndex();
    for(const auto &item:tracks){
        const auto track=item.toMap();
        if(cacheKey(cache,idOf(track),track.value("cacheKey").toString()).isEmpty()){
            setMessage("One or more tracks were evicted; refresh downloads");
            return false;
        }
    }
    offlineMode_=true;DZSetGapless(0);episode_=false;flow_=false;queue_=tracks;queueOrder_.clear();queueEdits_.clear();
    index_=row;shuffle_=shuffled;DZSetShuffle(0);
    emit settingsChanged();emit accountChanged();emit queueChanged();
    startAt(row);
    return true;
}

void Engine::startMusic(const QVariantList &replacement,int row,bool shuffled,bool flow,
                        qlonglong resumeMs,bool automatic,int step) {
    if(!automatic)cancelRecovery();
    interruptBuffer();
    if(radioActive_)stopRadio();
    const bool replacing=!replacement.isEmpty();
    const bool wasOffline=offlineMode_;
    if(replacing){DZSetQuality(quality_);DZSetGapless(gapless_?1:0);}
    switching_=true;
    run([replacement,row,shuffled,step,replacing]{
        bool ok;
        if(replacing){
            auto data=QJsonDocument::fromVariant(replacement).toJson(QJsonDocument::Compact);
            ok=SFStartQueue(data.data(),row,shuffled?1:0)!=0;
        }else{
            ok=(step?SFStepQueue(step):SFPlayQueueRow(row))!=0;
        }
        if(!ok)return err("Could not start track. Check connection, subscription, or cache.");
        return QVariantMap{{"row",DZQueueIndex()}};
    },[this,replacement,row,shuffled,flow,resumeMs,automatic,step,replacing,wasOffline](const QVariantMap &result){
        switching_=false;
        if(result.contains("error")){
            if(wasOffline)DZSetGapless(0);
            setMessage(result.value("error").toString());
            if(!replacing&&!step&&(DZState()==0||DZState()==4)&&
               (!networkAvailable()||automatic||(lastNetworkLoss_>0&&nowSeconds()-lastNetworkLoss_<=120)))
                scheduleRecovery(row,resumeMs);
            poll();
            return;
        }
        if(replacing){
            queue_=replacement;queueEdits_.clear();shuffle_=shuffled;flow_=flow;
            offlineMode_=false;episode_=false;
        }
        index_=result.value("row").toInt();
        current_=queue_.value(index_).toMap();
        lastFinished_=DZFinishedCount();
        recoveryRow_=-1;recoveryTrack_.clear();pendingSeek_=resumeMs;pendingSeekId_=idOf(current_);
        updateQueueOrder();
        if(replacing){emit accountChanged();emit settingsChanged();}
        emit currentChanged();emit queueChanged();emit playbackChanged();
        poll();
    },true,&playbackPool_);
}

void Engine::playIndex(int row){
    const int i=queueRow(row);
    if(!switching_&&i>=0&&i<queue_.size())startAt(i);
}

void Engine::startAt(int i, qlonglong resumeMs, bool automatic){
    if(casting()){castPlayIndex(i);return;}
    if(!ready()||switching_||i<0||i>=queue_.size())return;
    const auto track=queue_[i].toMap();
    if(track.value("isLiveRadio").toBool()){playRadio(track);return;}
    if(!episode_&&!premium())return;
    if(!offlineMode_&&!episode_){startMusic({},i,shuffle_,flow_,resumeMs,automatic);return;}
    if(!automatic)cancelRecovery();
    interruptBuffer();
    const bool localOnly=offlineMode_;
    if(localOnly&&!offlineStorageAvailable()){setMessage("Reconnect offline storage to play downloads");return;}
    const QString key=localOnly?cacheKey(cacheIndex(),idOf(track),track.value("cacheKey").toString()):QString();
    if(localOnly&&key.isEmpty()){setMessage("Track no longer retained in the cache");return;}
    if(radioActive_)stopRadio();
    switching_=true;
    run([track,localOnly,key]{
        QByteArray empty("[]");DZQueueSet(empty.data());
        QByteArray id=idBytes(track);const auto ms=track.value("durationMs").toLongLong();
        if(localOnly){
            DZClearPreload();
            auto k=key.toUtf8();
            if(!SFPlayCached(id.data(),k.data(),ms))return err("Could not play the retained download");
        }else if(!DZPlayEpisode(id.data(),ms)){
            return err("Could not start podcast episode");
        }
        return QVariantMap{{"ok",true}};
    },[this,i,track,resumeMs](const QVariantMap &r){
        switching_=false;
        if(offlineMode_&&!premium()){DZStop();status_="Stopped";emit playbackChanged();return;}
        if(r.contains("error")){setMessage(r.value("error").toString());return;}
        index_=i;current_=track;lastFinished_=DZFinishedCount();
        recoveryRow_=-1;recoveryTrack_.clear();pendingSeek_=resumeMs;pendingSeekId_=idOf(track);
        emit currentChanged();emit queueChanged();emit playbackChanged();poll();
    },true,&playbackPool_);
}
void Engine::playEpisode(const QVariantMap &episode) {
    if(linkedProfile()){setMessage("Podcast playback is not yet supported for linked profiles");return;}
    if(casting()){setMessage("Disconnect Cast before changing the local queue");return;}
    if(!connected_||switching_)return;
    if(idOf(episode).isEmpty())return;
    offlineMode_=false;emit accountChanged();auto item=episode;item["isEpisode"]=true;queue_=QVariantList{item};queueOrder_.clear();queueEdits_.clear();shuffle_=false;index_=0;episode_=true;flow_=false;emit settingsChanged();emit queueChanged();startAt(0);
}
void Engine::preloadNext() {
    if (profileSelecting_ || signingOut_ || !connected_ || !premium() ||
        offlineMode_ || episode_ || index_ < 0 || status_ != "Playing")
        return;
    if (gapless_ || (bufferMode_ && bufferNetworkAllowed()))
        SFPrepareNext();
}
void Engine::poll() {
    if(signingOut_||casting())return;
    if(!ready())return;
    if(switching_)return;
    if(radioActive_){pollRadio();return;}
    if(offlineMode_&&!premium()){DZStop();status_="Stopped";revokeOfflineAccess();emit accountChanged();emit playbackChanged();setMessage("Offline verification expired; connect to Deezer");return;}
    const QVariantMap previousTrack=current_;
    const QString previousStatus=status_, previousFormat=format_;
    const double previousPosition=position_, previousDuration=duration_, previousVolume=volume_;
    const bool previousPreview=preview_;
    int state=DZState();
    status_=state==2?"Playing":state==3?"Paused":state==1?"Buffering":state==4?"Error":"Stopped";
    position_=DZPositionMS();duration_=DZDurationMS();format_=take(DZFormat());preview_=DZIsPreview()!=0;volume_=DZVolume();
    bool indexChanged=false;
    int i=DZQueueIndex();auto now=json(DZNowPlayingJSON());
    if(connected_&&!offlineMode_&&!switching_&&!episode_&&i>=0&&i<queue_.size()&&i!=index_){index_=i;current_=queue_[i].toMap();indexChanged=true;}
    if(connected_&&!offlineMode_&&!switching_&&!episode_&&!idOf(now).isEmpty()){
        if(idOf(now)!=idOf(current_))current_=now;
        else for(auto it=now.begin();it!=now.end();++it)if(it.value().isValid()&&!it.value().toString().isEmpty())current_.insert(it.key(),it.value());
    }
    if(status_=="Playing"&&pendingSeek_>0&&idOf(current_)==pendingSeekId_){
        const auto ms=qBound<qlonglong>(0,pendingSeek_,qlonglong(qMax(0.0,duration_-1000)));pendingSeek_=0;pendingSeekId_.clear();if(ms>0)DZSeek(ms);
    }
    if(status_=="Error"&&previousStatus=="Playing"&&!offlineMode_&&!episode_&&index_>=0&&index_<queue_.size()&&idOf(previousTrack)==idOf(queue_[index_].toMap())&&(!networkAvailable()||(lastNetworkLoss_>0&&nowSeconds()-lastNetworkLoss_<=120)))scheduleRecovery(index_,qlonglong(previousPosition));
    if(previousTrack!=current_)emit currentChanged();
    if(status_=="Playing" && !episode_){recordRecent();if(indexChanged || (position_>previousPosition+50 && position_>recoveryPosition_+30000))recoveryAttempts_=0;}
    if(indexChanged){updateQueueOrder();emit queueChanged();}
    if(previousPosition!=position_)emit positionChanged();
    if(previousStatus!=status_ || previousFormat!=format_ || previousDuration!=duration_ || previousVolume!=volume_ || previousPreview!=preview_)emit playbackChanged();
    preloadNext();
    int f=DZFinishedCount();if(f!=lastFinished_){lastFinished_=f;if(!switching_&&status_=="Stopped")finishPlayback();}
}
void Engine::finishPlayback() {
    if(offlineMode_){if(repeat_==2)startAt(index_);else if(index_+1<queue_.size())startAt(index_+1);else if(repeat_==1&&!queue_.isEmpty())startAt(0);return;}
    if(!flow_)return;
    if(queueIndex()+1<queue_.size())return;
    run([]{return json(DZFlowJSON());},[this](const QVariantMap &r){auto tracks=r.value("tracks").toList();if(flow_&&!tracks.isEmpty()&&!switching_)playList(tracks,0,true);});
}
void Engine::togglePause(){cancelRecovery();interruptBuffer();if(casting()){if(status_=="Playing")pause();else resume();return;}if(radioActive_){if(status_=="Playing"||status_=="Buffering")pause();else resume();return;}if(ready()&&!switching_){if(status_=="Stopped"||status_=="Error")resume();else DZTogglePause();}}
void Engine::pause(){cancelRecovery();interruptBuffer();if(casting()){castCommand("PAUSE");return;}if(radioActive_){if(radioPlayer_)radioPlayer_->pause();return;}if(ready()&&!switching_)DZPause();}
void Engine::resume(){cancelRecovery();if(casting()){castCommand("PLAY");return;}if(!ready()||switching_)return;if(radioActive_){if(radioPlayer_)radioPlayer_->play();return;}if((status_=="Stopped"||status_=="Error")&&index_>=0)startAt(index_);else DZResume();}
void Engine::stop(){cancelRecovery();interruptBuffer();if(casting()){stopCast();return;}if(radioActive_){if(radioPlayer_)radioPlayer_->stop();pollRadio();return;}if(ready()&&!switching_){flow_=false;DZStop();lastFinished_=DZFinishedCount();poll();}}
void Engine::seek(double ms){cancelRecovery();if(casting()){castCommand("SEEK",qBound(0.0,ms,duration_)/1000.0);return;}if(ready()&&!switching_&&duration_>0){auto v=qBound(0.0,ms,duration_);DZSeek(qlonglong(v));emit seeked(qlonglong(v*1000));}}
void Engine::next(){
    cancelRecovery();
    if(casting()){castAdvance(false);return;}
    if(!ready()||switching_||radioActive_||episode_||index_<0)return;
    const bool hasNext=queueIndex()+1<queue_.size()||repeat_==1;
    if(!hasNext){finishPlayback();return;}
    if(offlineMode_){startAt((index_+1)%queue_.size());return;}
    startMusic({},index_,shuffle_,flow_,0,false,1);
}
bool Engine::canSkipNext() const {
    return ready()&&!radioActive_&&!episode_&&index_>=0&&index_<queue_.size()&&
        (queueIndex()+1<queue_.size()||repeat_==1||(!casting()&&!offlineMode_&&connected_&&flow_));
}
bool Engine::canSkipPrevious() const {
    return ready()&&!radioActive_&&index_>=0&&index_<queue_.size()&&(queueIndex()>0||duration_>0);
}
void Engine::previous(){
    cancelRecovery();
    if(casting()){const int row=queueIndex();if(position_>3000||row==0)seek(0);else if(row>0)castPlayIndex(queueRow(row-1));return;}
    if(!ready()||switching_||radioActive_)return;
    if(position_>3000||queueIndex()==0){seek(0);return;}
    if(index_>0&&offlineMode_){startAt(index_-1);return;}
    if(queueIndex()>0&&!episode_)startMusic({},index_,shuffle_,flow_,0,false,-1);
}
void Engine::setVolume(double v){if(casting()){if(!castDLNA_)castCommand("VOLUME",qBound(0.0,v,1.0));return;}if(radioActive_){if(radioPlayer_)radioPlayer_->setVolume(qRound(qBound(0.0,v,1.0)*100));return;}if(ready()&&!switching_)DZSetVolume(qBound(0.0,v,1.0));}
void Engine::setQuality(int v){if(!configured_||switching_||busy())return;interruptBuffer();bufferedKeys_.clear();bufferRetryAfter_.clear();quality_=qBound(0,v,2);if(ready()){DZSetQuality(quality_);DZClearPreload();}QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("quality",quality_);emit settingsChanged();}
void Engine::setGapless(bool v){if(casting())return;if(!configured_||switching_)return;gapless_=v;if(ready())DZSetGapless(connected_&&!offlineMode_&&v?1:0);QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("gapless",v);emit settingsChanged();}
void Engine::setCacheMB(int mb){if(!configured_)return;cacheMB_=qBound(256,mb,32768);QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("cacheMB",cacheMB_);setMessage("Cache size will take effect after restarting");emit settingsChanged();}
void Engine::setShuffle(bool value) {
    if(casting()||radioActive_||episode_||!ready()||switching_||queue_.isEmpty()||shuffle_==value)return;
    if(offlineMode_){setMessage("Start Shuffle Play from your saved tracks");return;}
    cancelRecovery();
    interruptBuffer();
    DZSetShuffle(value?1:0);
    shuffle_=value;
    updateQueueOrder();
    emit settingsChanged();
    emit queueChanged();
}
void Engine::setRepeat(int v){cancelRecovery();interruptBuffer();if(casting())return;if(!ready()||switching_||radioActive_)return;repeat_=qBound(0,v,2);DZSetRepeat(repeat_);emit settingsChanged();}
void Engine::like(const QString &id,bool on){setFavorite("track",id,on);}
void Engine::favoriteArtist(const QVariantMap &artist,bool on){if(!configured_||!localDataUnlocked_)return;auto id=idOf(artist);if(id.isEmpty())return;for(int i=artists_.size()-1;i>=0;--i)if(idOf(artists_[i].toMap())==id)artists_.removeAt(i);if(on)artists_.append(artist);storeLocal();emit artistsChanged();}
void Engine::editPlaylist(const QString &action,const QString &playlist,const QString &arg){
    if(!connected_)return;
    if(action=="create"){editPlaylistTracks("create","",arg,{});return;}
    run([action,playlist,arg]{auto p=playlist.toUtf8(),a=arg.toUtf8();
        if(action=="rename")return success(DZRenamePlaylist(p.data(),a.data()),"Rename failed");
        if(action=="delete")return success(DZDeletePlaylist(p.data()),"Delete failed");
        if(action=="add")return success(DZAddToPlaylist(p.data(),a.data()),"Add failed");
        if(action=="remove")return success(DZRemoveFromPlaylist(p.data(),a.data()),"Remove failed");return err("Unsupported playlist operation");
    },[this](const QVariantMap&r){setMessage(r.contains("error")?r.value("error").toString():"Playlist updated");if(!r.contains("error")){knownFavourites_.remove("playlist");++libraryRevision_;emit libraryStateChanged();emit libraryChanged();}});
}
// Queue records remain track maps in the original account-bound file.  A
// repeated request merges collection membership; the first queued quality wins.
namespace {
int downloadRow(const QVariantList &list,const QString &id){
    for(int i=0;i<list.size();++i)if(idOf(list[i].toMap())==id)return i;
    return -1;
}
QVariantMap mergeDownloadMetadata(QVariantMap base,const QVariantMap &extra){
    auto memberships=base.value("offlinePlaylists").toList();QSet<QString> seen;
    for(const auto &m:memberships)seen.insert(idOf(m.toMap()));
    for(const auto &m:extra.value("offlinePlaylists").toList()){
        auto id=idOf(m.toMap());if(validID(id)&&!seen.contains(id)){memberships.append(m);seen.insert(id);}
    }
    if(!memberships.isEmpty())base["offlinePlaylists"]=memberships;
    for(const auto &k:QStringList{"albumId","albumName","artistId","artistName","artistLine","artworkUrl","name","durationMs"})
        if(base.value(k).toString().isEmpty()&&extra.contains(k))base[k]=extra.value(k);
    return base;
}
}
QVariantList Engine::downloadQueue()const{
    if(!localDataUnlocked_)return {};
    QVariantList result;
    for(const auto &v:pendingDownloads_){auto t=v.toMap();
        t["active"]=downloadInFlight_&&idOf(t)==activeDownloadId_;
        result.append(t);
    }return result;
}
QString Engine::downloadEstimate()const{
    if(!localDataUnlocked_||pendingDownloads_.isEmpty())return {};
    double bytes=0;int unknown=0;
    for(const auto &v:pendingDownloads_){auto t=v.toMap();const double ms=t.value("durationMs").toDouble();
        if(!(ms>0&&ms<=24.0*60*60*1000)){++unknown;continue;}
        const int q=qBound(0,t.value("requestedQuality",quality_).toInt(),2);
        bytes+=ms*(q==0?128.0:q==1?320.0:1000.0)/8.0;
    }
    QString estimate=bytes>=1024.0*1024*1024?QString::number(bytes/(1024.0*1024*1024),'f',2)+" GiB":QString::number(bytes/(1024.0*1024),'f',1)+" MiB";
    if(unknown==pendingDownloads_.size())return "Size unavailable";
    return "Approx. "+estimate+(unknown?" + "+QString::number(unknown)+" unknown":"");
}
bool Engine::isDownloadQueued(const QString &id)const{return localDataUnlocked_&&downloadRow(pendingDownloads_,id)>=0;}
bool Engine::replaceDownloads(const QVariantList &next){
    if(!localDataUnlocked_||next.size()>10000)return false;
    const auto data=QJsonDocument::fromVariant(next).toJson(QJsonDocument::Compact);
    if(data.size()>32*1024*1024||!privateWrite(dir_+"/download-queue.json",data))return false;
    pendingDownloads_=next;return true;
}
void Engine::saveOffline(const QVariantList &tracks){
    if(!localDataUnlocked_||!connected_||!premium()||signingOut_||loginPending_){setMessage("A confirmed paid Deezer account is required for offline music");return;}
    if(removingDownloads_||cancel_){setMessage("Wait for the current download removal or cancellation");return;}
    if(tracks.size()>10000){setMessage("Download selection is too large");return;}
    auto next=pendingDownloads_,saved=offline_;int added=0,already=0,cancelling=0;bool savedChanged=false;
    const int requested=downloadQuality_<0?quality_:downloadQuality_;
    const bool wasDownloading=downloading_;
    const auto index=cacheIndex();
    QHash<QString,int> queuedRows,savedRows;
    for(int i=0;i<next.size();++i)queuedRows.insert(idOf(next[i].toMap()),i);
    for(int i=0;i<saved.size();++i)savedRows.insert(idOf(saved[i].toMap()),i);
    for(const auto &x:tracks){auto t=x.toMap();const auto id=idOf(t);
        if(!validID(id)||t.value("isEpisode").toBool()||t.value("isLiveRadio").toBool())continue;
        // Cancellation removed the active row. Do not reuse its identifier
        // until the previous worker's completion has been handled.
        if(downloadInFlight_&&id==activeDownloadId_&&!queuedRows.contains(id)){++cancelling;continue;}
        int row=queuedRows.value(id,-1);
        if(row>=0){next[row]=mergeDownloadMetadata(next[row].toMap(),t);++already;continue;}
        row=savedRows.value(id,-1);
        if(row>=0){auto old=saved[row].toMap();auto merged=mergeDownloadMetadata(old,t);
            if(old!=merged){saved[row]=merged;savedChanged=true;}
            if(!index.contains("entries")||!cacheKey(index,id,old.value("cacheKey").toString()).isEmpty()){++already;continue;}
            t=mergeDownloadMetadata(t,old);}
        t.remove("downloadPaused");t.remove("downloadFailed");t.remove("active");t["requestedQuality"]=requested;
        queuedRows.insert(id,next.size());next.append(t);++added;
    }
    if(next.size()>10000){setMessage("Download queue limit is 10,000 tracks");return;}
    // Commit saved membership before queue state: a crash can repeat a
    // request, but cannot discard an unsaved pending track.
    if(savedChanged){if(!writeList(dir_+"/offline.json",saved)){setMessage("Could not save collection membership");return;}offline_=saved;emit offlineChanged();}
    if(next!=pendingDownloads_&&!replaceDownloads(next)){setMessage("Could not save download queue");return;}
    if(!wasDownloading&&!pendingDownloads_.isEmpty()){
        manuallyPaused_=false;networkInterrupted_=false;cancel_=false;
        QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("downloadsPaused",false);
        downloadDone_=0;downloadFailed_=0;
    }
    downloading_=downloadInFlight_||!pendingDownloads_.isEmpty();
    downloadTotal_=downloadDone_+pendingDownloads_.size();
    if(manuallyPaused_)downloadStatus_="Paused · "+QString::number(pendingDownloads_.size())+" remaining";
    if(downloadInFlight_&&!manuallyPaused_&&!networkInterrupted_){int row=downloadRow(pendingDownloads_,activeDownloadId_);if(row>=0)downloadStatus_=QString("%1 / %2 · %3").arg(downloadDone_+1).arg(downloadTotal_).arg(pendingDownloads_[row].toMap().value("name").toString());}
    if(added)setMessage(QString("%1 track(s) added to downloads").arg(added));
    else if(cancelling)setMessage("Cancellation in progress; retry that song after it stops");
    else if(already)setMessage("Already downloaded or queued");
    emit offlineChanged();if(downloading_)updateDownloadNetwork();
}
bool Engine::persistDownloads(){return localDataUnlocked_&&replaceDownloads(pendingDownloads_);}
void Engine::updateDownloadNetwork(){
    if(profileSelecting_||signingOut_)return;
    if(!configured_||!localDataUnlocked_||signingOut_)return;
    const bool available=offlineStorageAvailable();
    if(storageWasAvailable_!=available){
        storageWasAvailable_=available;
        bufferedKeys_.clear();
        if(!available&&offlineMode_&&!switching_)stop();
        emit offlineStorageChanged();
    }
    if(!available){
        if(downloadInFlight_&&!networkInterrupted_){networkInterrupted_=true;SFInterruptDownload();}
        interruptBuffer();
        if(downloading_&&!manuallyPaused_&&downloadStatus_!="Waiting for offline storage"){
            downloadStatus_="Waiting for offline storage";emit offlineChanged();
        }
        return;
    }
    if(downloading_){
        if(!downloadNetworkAllowed()||!connected_||!premium()){
            if(downloadInFlight_&&!networkInterrupted_){networkInterrupted_=true;SFInterruptDownload();}
            QString msg="Paused: waiting for "+QString(wifiOnly_?"Wi-Fi and Deezer":"connection to Deezer");
            if(!manuallyPaused_&&downloadStatus_!=msg){downloadStatus_=msg;emit offlineChanged();}
        }else if(!downloadInFlight_&&!manuallyPaused_)downloadNext();
    }else if(!playlistPending_.isEmpty()&&downloadNetworkAllowed()&&connected_)syncNextPlaylist();
}
void Engine::downloadNext(){
    if(profileSelecting_||signingOut_)return;
    if(!localDataUnlocked_||downloadInFlight_)return;
    if(cancel_||pendingDownloads_.isEmpty()){
        downloading_=false;activeDownloadId_.clear();syncPins();downloadStatus_=QString("%1 saved%2").arg(downloadDone_).arg(cancel_?" (cancelled)":"");cancel_=false;refreshOffline();cacheOfflineArtwork();emit offlineChanged();return;
    }
    if(manuallyPaused_||!connected_||!premium()||!downloadNetworkAllowed()||removingDownloads_||!offlineStorageAvailable())return;
    int row=0;while(row<pendingDownloads_.size()&&pendingDownloads_[row].toMap().value("downloadPaused").toBool())++row;
    if(row==pendingDownloads_.size()){
        bool hasFailures=false;for(const auto &v:pendingDownloads_)if(v.toMap().value("downloadFailed").toBool()){hasFailures=true;break;}
        const QString msg=hasFailures?"All remaining downloads paused or failed; retry individual songs":"All remaining downloads paused";if(downloadStatus_!=msg){downloadStatus_=msg;emit offlineChanged();}return;
    }
    if(bufferInFlight_){interruptBuffer();return;}
    if(QStorageInfo(cacheDirectory_).bytesAvailable()<512LL*1024*1024){pauseDownloads();setMessage("Download queue paused: insufficient free storage");return;}
    auto t=pendingDownloads_[row].toMap();activeDownloadId_=idOf(t);syncPins();
    if(!validID(activeDownloadId_)||!SFBeginDownload()){activeDownloadId_.clear();syncPins();pauseDownloads();return;}
    networkInterrupted_=false;downloadInFlight_=true;downloadStatus_=QString("%1 / %2 · %3").arg(downloadDone_+1).arg(downloadTotal_).arg(t.value("name").toString());emit offlineChanged();
    const auto path=sessionPath(),uid=account_.value("userId").toString();
    const int q=qBound(0,t.value("requestedQuality",quality_).toInt(),2);
    run([t,path,uid,q]{QFile f(path);if(QFileInfo(path).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()<1||f.size()>4096){auto failure=err("Saved session unavailable");failure["queueBlocked"]=true;return failure;}auto secret=f.read(4096),u=uid.toUtf8(),id=idBytes(t);auto r=json(SFDownloadEncrypted(secret.data(),u.data(),id.data(),t.value("durationMs").toLongLong(),q));secret.fill('\0');return r;},[this,t](const QVariantMap&r){
        SFEndDownload();downloadInFlight_=false;
        const auto id=idOf(t);const int row=downloadRow(pendingDownloads_,id);
        const bool itemPaused=row>=0&&pendingDownloads_[row].toMap().value("downloadPaused").toBool();
        bool failed=false;
        // A cancelled row may have completed just before interruption. Do
        // not retain it or pop a different row. Read latest queued metadata
        // so playlists appended during the transfer are recorded as well.
        if(row>=0&&!cancel_){
            const auto key=r.contains("error")?QString():cacheKey(cacheIndex(),id,r.value("key").toString());
            if(!key.isEmpty()){
                auto record=pendingDownloads_[row].toMap();record.remove("requestedQuality");record.remove("downloadPaused");record.remove("downloadFailed");record.remove("active");
                record["cacheKey"]=key;record["downloadFormat"]=r.value("format");record["addedAt"]=QDateTime::currentMSecsSinceEpoch();
                auto saved=offline_;int oldRow=downloadRow(saved,id);
                if(oldRow>=0){auto old=saved[oldRow].toMap();record=mergeDownloadMetadata(record,old);if(old.contains("addedAt"))record["addedAt"]=old["addedAt"];saved.removeAt(oldRow);}
                saved.append(record);
                if(!writeList(dir_+"/offline.json",saved)){pauseDownloads();setMessage("Could not save downloaded track metadata");}
                else{
                    offline_=saved;downloadExclusions_.removeAll(idOf(t));writeList(dir_+"/download-exclusions.json",downloadExclusions_);
                    auto next=pendingDownloads_;next.removeAt(row);
                    if(!replaceDownloads(next)){pauseDownloads();setMessage("Could not update download queue");}
                    else ++downloadDone_;
                }
            }else failed=true;
        }
        activeDownloadId_.clear();syncPins();
        if(cancel_||pendingDownloads_.isEmpty()){downloadNext();return;}
        if(failed){
            const auto action=DownloadFailure::classify(itemPaused||networkInterrupted_||manuallyPaused_||!offlineStorageAvailable(),
                downloadNetworkAllowed()&&connected_&&premium(),r.value("queueBlocked").toBool());
            if(action==DownloadFailure::Action::PauseQueue){
                pauseDownloads();setMessage("Download queue paused: check account or cache availability");
            }else if(action==DownloadFailure::Action::PauseTrack){
                // Retain failed track, quality and collection membership. Persist
                // the pause before scheduling another worker; never spin on a failure.
                auto next=pendingDownloads_;auto failedTrack=next[row].toMap();
                failedTrack["downloadPaused"]=true;failedTrack["downloadFailed"]=true;next[row]=failedTrack;
                if(!replaceDownloads(next)){pauseDownloads();setMessage("Could not save failed track state; queue paused");}
                else {++downloadFailed_;setMessage("Song download failed; continuing with the next available song");}
            }
        }
        if(manuallyPaused_)downloadStatus_="Paused · "+QString::number(pendingDownloads_.size())+" remaining";
        emit offlineChanged();cacheOfflineArtwork();updateDownloadNetwork();
    },false,&downloadPool_);
}
void Engine::pauseDownloads(){if(!localDataUnlocked_||!downloading_)return;manuallyPaused_=true;QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("downloadsPaused",true);if(downloadInFlight_){networkInterrupted_=true;SFInterruptDownload();}downloadStatus_="Paused · "+QString::number(pendingDownloads_.size())+" remaining";emit offlineChanged();}
void Engine::resumeDownloads(){if(!localDataUnlocked_||!downloading_)return;manuallyPaused_=false;QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("downloadsPaused",false);emit offlineChanged();updateDownloadNetwork();}
void Engine::cancelDownload(){if(!localDataUnlocked_||!downloading_)return;if(!replaceDownloads({})){setMessage("Could not save cancellation");return;}cancel_=true;if(downloadInFlight_)SFInterruptDownload();downloadStatus_="Cancelling";emit offlineChanged();if(!downloadInFlight_)downloadNext();}
void Engine::moveDownload(const QString &id,int direction){
    if(!localDataUnlocked_||cancel_||(direction!=1&&direction!=-1))return;
    auto next=pendingDownloads_;const int row=downloadRow(next,id),target=row+direction;
    if(row<0||target<0||target>=next.size()||(downloadInFlight_&&(id==activeDownloadId_||idOf(next[target].toMap())==activeDownloadId_)))return;
    next.move(row,target);if(!replaceDownloads(next)){setMessage("Could not save download order");return;}emit offlineChanged();
}
void Engine::setDownloadItemPaused(const QString &id,bool paused){
    if(!localDataUnlocked_||cancel_)return;
    auto next=pendingDownloads_;const int row=downloadRow(next,id);if(row<0)return;
    auto t=next[row].toMap();t["downloadPaused"]=paused;if(!paused)t.remove("downloadFailed");next[row]=t;
    if(!replaceDownloads(next)){setMessage("Could not save download pause state");return;}
    if(paused&&downloadInFlight_&&id==activeDownloadId_){networkInterrupted_=true;SFInterruptDownload();}
    emit offlineChanged();updateDownloadNetwork();
}
void Engine::cancelDownloadItem(const QString &id){
    if(!localDataUnlocked_||cancel_)return;
    auto next=pendingDownloads_;const int row=downloadRow(next,id);if(row<0)return;
    next.removeAt(row);if(!replaceDownloads(next)){setMessage("Could not save cancellation");return;}
    downloadTotal_=downloadDone_+pendingDownloads_.size();
    if(downloadInFlight_&&id==activeDownloadId_){SFInterruptDownload();downloadStatus_="Cancelling track";}
    emit offlineChanged();if(!downloadInFlight_){if(pendingDownloads_.isEmpty())downloadNext();else updateDownloadNetwork();}
}
void Engine::setDownloadQuality(int v){downloadQuality_=qBound(-1,v,2);QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("downloadQuality",downloadQuality_);emit settingsChanged();}
static QVariantMap readCacheIndex(const QString &path)
{
    const int fd = ::open(QFile::encodeName(path+"/index.json").constData(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if(fd<0)return {};
    struct stat info;
    QFile file;
    const qint64 maxSize=32*1024*1024;
    if(::fstat(fd,&info)!=0 || !S_ISREG(info.st_mode) || info.st_uid!=::getuid() || info.st_size>maxSize ||
       !file.open(fd,QIODevice::ReadOnly,QFileDevice::AutoCloseHandle)){
        ::close(fd);
        return {};
    }
    const auto data=file.read(maxSize+1);
    return data.size()>maxSize ? QVariantMap() : QJsonDocument::fromJson(data).object().toVariantMap();
}
QVariantMap Engine::cacheIndex()const{
    return offlineStorageAvailable()?readCacheIndex(cachePath_):QVariantMap();
}
QString Engine::cacheKey(const QVariantMap&idx,const QString&id,const QString&hint)const{
    return cacheKey(idx,id,hint,cachePath_);
}
QString Engine::cacheKey(const QVariantMap&idx,const QString&id,const QString&hint,const QString&path){
    if(!validID(id))return {};
    const auto entries=idx.value("entries").toMap(), metas=idx.value("metas").toMap();
    QStringList keys{hint};
    if(hint.isEmpty()){
        const QString prefix=id+".";
        keys=QStringList{id+".FLAC",id+".MP3_128",id+".MP3_320"};
        // Replacement keys carry both IDs. Search only this track's entries.
        for(auto it=entries.lowerBound(prefix);it!=entries.cend()&&it.key().startsWith(prefix);++it){
            if(it.key().count('.')==2)keys.append(it.key());
        }
    }
    for(const auto &key:keys){
        const auto it=entries.constFind(key);if(it==entries.cend())continue;
        auto meta=metas.value(it.key()).toMap();if(!meta.value("Encrypted").toBool()||meta.value("Preview").toBool())continue;
        const QString fmt=meta.value("Format").toString();
        if(fmt!="MP3_128"&&fmt!="MP3_320"&&fmt!="FLAC")continue;
        const auto parts=key.split('.');
        if(parts.size()<2||parts.size()>3||parts[0]!=id||parts[1]!=fmt)continue;
        if(parts.size()==3&&(!validID(parts[2])||parts[2]==id))continue;
        auto entry=it.value().toMap();QString name=entry.value("file").toString();
        if(name.isEmpty()||name=="."||name==".."||name.contains('/')||name.contains('\\'))continue;
        QFileInfo f(path+"/"+name);auto size=entry.value("size").toLongLong();
        if(f.isFile()&&!f.isSymLink()&&size>0&&f.size()==size)return it.key();
    }return {};
}
void Engine::refreshOffline(){
    if(!configured_||!localDataUnlocked_)return;auto idx=cacheIndex();
    // Do not discard records when index is absent, unreadable or being replaced.
    offlineCacheVerified_=idx.contains("entries")&&(idx.contains("metas")||idx.value("entries").toMap().isEmpty());
    // The removable volume can begin returning I/O errors before Sailfish
    // reports its removal. Only an explicit successful deletion changes the
    // retained library for that volume.
    if(offlineCacheVerified_&&!storageOnCard_){
        auto retained=offline_;
        for(int i=retained.size()-1;i>=0;--i){
            const auto t=retained[i].toMap();
            if(cacheKey(idx,idOf(t),t.value("cacheKey").toString()).isEmpty())retained.removeAt(i);
        }
        if(retained!=offline_&&offlineStorageAvailable()){offline_=retained;savedIdsDirty_=true;storeLocal();}
    }syncPins();emit offlineChanged();
}
void Engine::clearOffline(){resetCacheOnNextLaunch();}
bool Engine::offlineStorageAvailable()const{return OfflineStorage::stillAttached(cacheDirectory_,cacheFd_);}
int Engine::requestOfflineStorageChoices(){
    const int token=++token_;
    const auto cache=cacheDirectory_,folder=storageFolder_;
    const bool onCard=storageOnCard_;
    run([cache,folder,onCard]{
        auto choices=OfflineStorage::choices();
        for(auto &entry:choices){
            auto choice=entry.toMap();
            const auto path=choice.value("path").toString();
            const bool selected=path.isEmpty()?!onCard:onCard&&cache.startsWith(path+"/");
            choice["selected"]=selected;
            if(selected)choice["folder"]=folder;
            entry=choice;
        }
        return QVariantMap{{"locations",choices}};
    },[this,token](const QVariantMap &result){emit response(token,result);},false,&datePool_);
    return token;
}
int Engine::requestOfflineStorageFolders(const QString &card,const QString &folder){
    const int token=++token_;
    run([card,folder]{return OfflineStorage::folders(card,folder);},
        [this,token](const QVariantMap &result){emit response(token,result);},false,&datePool_);
    return token;
}
bool Engine::cancelOfflineStorageMove(){
    if(!storageMoving_||storageWorkerProgress_.load()==-2)return false;
    storageCancel_=true;
    return true;
}
void Engine::moveOfflineStorage(const QString &card,const QString &folder){
    if(!configured_||!localDataUnlocked_||!profileIdle()||(status_!="Stopped"&&status_!="Error")){
        setMessage("Stop playback and pause active downloads before moving offline music");return;
    }
    if(!offlineStorageAvailable()){setMessage("Reconnect the current storage before moving offline music");return;}
    if(card.isEmpty()?!storageOnCard_:storageOnCard_&&cacheDirectory_.startsWith(card+"/")&&folder==storageFolder_)return;
    if(!OfflineStorage::scheduleMove(dir_,card,folder)){setMessage("Could not select offline music storage");return;}
    signingOut_=true; // suppress old workers until re-exec releases the cache
    cancelRecovery();if(ready())DZStop();
    restartApplication();
}
void Engine::reconnectOfflineStorage(){
    if(!configured_||!storageOnCard_||offlineStorageAvailable())return;
    if(!profileIdle()||(status_!="Stopped"&&status_!="Error")){setMessage("Stop playback before reconnecting offline storage");return;}
    if(OfflineStorage::resolve(configDir_,OfflineStorage::selected(dir_)).isEmpty()){setMessage("The selected microSD card is unavailable");return;}
    signingOut_=true;cancelRecovery();if(ready())DZStop();
    restartApplication();
}
bool Engine::isSaved(const QString &id)const{
    if(!localDataUnlocked_)return false;
    if(savedIdsDirty_){savedIds_.clear();for(const auto &x:offline_)savedIds_.insert(idOf(x.toMap()));savedIdsDirty_=false;}
    return savedIds_.contains(id);
}
bool Engine::isArtistSaved(const QString &id)const{if(!localDataUnlocked_)return false;for(auto &x:artists_)if(idOf(x.toMap())==id)return true;return false;}
QString Engine::timeLabel(double ms)const{auto s=qMax(0, int(ms/1000));return QString("%1:%2").arg(s/60).arg(s%60,2,10,QChar('0'));}
void Engine::openLoginWebsite(){QDesktopServices::openUrl(QUrl("https://account.deezer.com/en/login/"));}
void Engine::raiseWindow(){if(raiseHandler_)raiseHandler_();}

void Engine::setAlbumGrid(bool v){if(!configured_||albumGrid_==v)return;albumGrid_=v;QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("albumGrid",v);emit settingsChanged();}
void Engine::setUiLanguage(const QString &code){
    const QStringList supported={QStringLiteral("en"),QStringLiteral("ar"),QStringLiteral("eu"),QStringLiteral("bn"),QStringLiteral("bg"),QStringLiteral("ca"),QStringLiteral("zh-Hans"),QStringLiteral("zh-Hant"),QStringLiteral("zh-HK"),QStringLiteral("yue"),QStringLiteral("hr"),QStringLiteral("cs"),QStringLiteral("da"),QStringLiteral("nl"),QStringLiteral("et"),QStringLiteral("fi"),QStringLiteral("fr"),QStringLiteral("gl"),QStringLiteral("de"),QStringLiteral("el"),QStringLiteral("he"),QStringLiteral("hi"),QStringLiteral("hu"),QStringLiteral("id"),QStringLiteral("it"),QStringLiteral("ja"),QStringLiteral("ko"),QStringLiteral("lv"),QStringLiteral("lt"),QStringLiteral("ms"),QStringLiteral("nb"),QStringLiteral("fa"),QStringLiteral("pl"),QStringLiteral("pt"),QStringLiteral("ro"),QStringLiteral("ru"),QStringLiteral("sr"),QStringLiteral("sk"),QStringLiteral("sl"),QStringLiteral("es"),QStringLiteral("sw"),QStringLiteral("sv"),QStringLiteral("th"),QStringLiteral("tr"),QStringLiteral("uk"),QStringLiteral("ur"),QStringLiteral("vi"),QStringLiteral("system")};
    if(!configured_||code==uiLanguage_||!supported.contains(code))return;
    QSettings prefs(rootDir_+"/settings.ini",QSettings::IniFormat);
    prefs.setValue("uiLanguage",code);prefs.sync();
    if(prefs.status()!=QSettings::NoError){setMessage("Could not save language preference");return;}
    uiLanguage_=code;emit settingsChanged();
}
void Engine::setAppearance(const QString &key,int value){
    if(!configured_||value<0||value>2)return;
    if(key=="uiPlainBackground"&&value>1)return;
    int *setting=key=="uiTextSize"?&uiTextSize_:key=="uiDensity"?&uiDensity_:key=="uiIconSize"?&uiIconSize_:key=="uiPlainBackground"?&uiPlainBackground_:nullptr;
    if(!setting||*setting==value)return;
    QSettings prefs(rootDir_+"/settings.ini",QSettings::IniFormat);
    prefs.setValue(key,value);prefs.sync();
    if(prefs.status()!=QSettings::NoError){setMessage("Could not save appearance preference");return;}
    *setting=value;emit settingsChanged();
}
void Engine::setPurpleAccent(bool v){if(!configured_||purpleAccent_==v)return;purpleAccent_=v;QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("purpleAccent",v);emit settingsChanged();}
void Engine::clearLocalHistory(){
    if(!localDataUnlocked_||signingOut_||profileSelecting_)return;
    if(!writeList(dir_+"/recent.json",{})){setMessage("Could not clear local history");return;}
    recent_.clear();historySuppressedTrack_=idOf(current_);emit recentChanged();
}
void Engine::recordRecent(){
    if(!localDataUnlocked_||!historyEnabled_)return;auto id=idOf(current_);if(!validID(id)||current_.value("isEpisode").toBool())return;
    if(!historySuppressedTrack_.isEmpty()){if(id==historySuppressedTrack_)return;historySuppressedTrack_.clear();}
    if(!recent_.isEmpty()&&idOf(recent_.first().toMap())==id&&recent_.first().toMap().value("homePlaylistId")==current_.value("homePlaylistId"))return;
    for(int i=recent_.size()-1;i>=0;--i)if(idOf(recent_[i].toMap())==id)recent_.removeAt(i);
    recent_.prepend(current_);while(recent_.size()>50)recent_.removeLast();
    if(!writeList(dir_+"/recent.json",recent_))setMessage("Could not save recent history");emit recentChanged();
}
int Engine::favoriteState(const QString &kind,const QString &id)const{
    if(!localDataUnlocked_||!validID(id))return -1;
    const auto owner=changeOwner();
    for(int i=pendingChanges_.size()-1;i>=0;--i){auto p=pendingChanges_[i].toMap();if(!owner.isEmpty()&&p.value("owner").toString()==owner&&p.value("action").toString()=="favorite"&&p.value("kind").toString()==kind&&p.value("id").toString()==id)return p.value("uncertain").toBool()?-1:(p.value("on").toBool()?1:0);}
    if(!knownFavourites_.contains(kind))return -1;
    return favouriteIds_.value(kind).contains(id)?1:0;
}
bool Engine::acceptLibrary(const QString &requestKind,const QVariantMap &r){
    auto kind=libraryType(requestKind);if(kind.isEmpty())return false;
    loadingFavourites_.remove(kind);
    if(r.contains("error"))return false;
    QString field=kind=="track"?"tracks":kind=="artist"?"artists":kind=="album"?"albums":kind=="podcast"?"podcasts":"playlists";
    if(!r.contains(field)&&!r.contains("items"))return false;
    auto rows=r.value(field,r.value("items")).toList();QSet<QString> ids;
    for(const auto &row:rows){auto id=idOf(row.toMap());if(validID(id))ids.insert(id);}
    const bool saved=rememberLibrarySnapshot(kind,rows);
    if(saved)libraryRefreshTimes_[kind]=nowSeconds();
    const bool changed=!knownFavourites_.contains(kind)||favouriteIds_.value(kind)!=ids;
    favouriteIds_[kind]=ids;knownFavourites_.insert(kind);if(changed){++libraryRevision_;emit libraryStateChanged();}
    return saved;
}
void Engine::refreshFavorites(const QString &kind){
    if(!connected_||knownFavourites_.contains(kind)||loadingFavourites_.contains(kind))return;
    QString requestKind=kind=="track"?"favorites":kind=="artist"?"profileArtists":kind=="album"?"profileAlbums":kind=="playlist"?"playlists":kind=="podcast"?"favoritePodcasts":"";
    if(requestKind.isEmpty())return;loadingFavourites_.insert(kind);request(requestKind);
}
void Engine::mutateLibrary(const QVariantMap &payload,Done done){
    if(!connected_){setMessage("Sign in to update your Deezer library");return;}
    QString path=sessionPath(),userId=account_.value("userId").toString();
    run([payload,path,userId]{QFile f(path);if(userId.isEmpty()||QFileInfo(path).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()<1||f.size()>4096)return err("Saved account session unavailable");
        QByteArray session=f.read(4096),uid=userId.toUtf8(),body=QJsonDocument::fromVariant(payload).toJson(QJsonDocument::Compact);
        auto r=json(SFMutateLibrary(session.data(),uid.data(),body.data()));session.fill('\0');return r;
    },done);
}
void Engine::setFavorite(const QString &kind,const QString &id,bool on){
    if(!validID(id)||(kind!="track"&&kind!="artist"&&kind!="album"&&kind!="playlist"&&kind!="podcast"))return;
    if(!connected_||!networkAvailable()||!pendingChanges_.isEmpty()){stageChange({{"action","favorite"},{"kind",kind},{"id",id},{"on",on}});return;}
    if(busy()){setMessage("Finish the current operation and retry the favourite change");return;}
    mutateLibrary({{"action","favorite"},{"kind",kind},{"id",id},{"on",on}},[this,kind,id,on](const QVariantMap&r){
        if(r.contains("error")){setMessage("Deezer could not update this favourite");return;}
        if(knownFavourites_.contains(kind)){if(on)favouriteIds_[kind].insert(id);else favouriteIds_[kind].remove(id);}
        if(kind=="playlist"||kind=="podcast"){knownFavourites_.remove(kind);refreshFavorites(kind);}
        ++libraryRevision_;emit libraryStateChanged();emit libraryChanged();setMessage(on?"Added to your Deezer library":"Removed from your Deezer library");
    });
}
void Engine::editPlaylistTracks(const QString &action,const QString &id,const QString &title,const QVariantList &tracks){
    auto ids=trackIDs(tracks);if((!tracks.isEmpty()&&ids.isEmpty())||(action!="create"&&(!validID(id)||ids.isEmpty()))){setMessage("Invalid playlist selection");return;}
    if(action!="create"&&action!="add"&&action!="remove")return;
    if(action=="create"&&(title.trimmed().isEmpty()||title.toUtf8().size()>512)){setMessage("Enter a valid playlist name");return;}
    if(!connected_||!networkAvailable()||!pendingChanges_.isEmpty()){stageChange({{"action",action},{"id",id},{"title",title.trimmed()},{"ids",ids},{"reconcile",true}});return;}
    if(busy()){setMessage("Finish the current operation and retry the playlist change");return;}
    mutateLibrary({{"action",action},{"id",id},{"title",title.trimmed()},{"ids",ids}},[this,action](const QVariantMap&r){
        if(r.contains("error")){setMessage("Deezer could not update the playlist");return;}
        knownFavourites_.remove("playlist");++libraryRevision_;emit libraryStateChanged();emit libraryChanged();setMessage(action=="create"?"Private playlist created":"Playlist updated");
    });
}
void Engine::shareLink(const QString &kind,const QString &id){
    if(!(kind=="radio"?validStationID(id):validID(id))||(kind!="radio"&&kind!="track"&&kind!="album"&&kind!="artist"&&kind!="playlist"&&kind!="episode"&&kind!="podcast"))return;
    QGuiApplication::clipboard()->setText("https://www.deezer.com/"+kind+"/"+id);setMessage("Deezer link copied to clipboard");
}
bool Engine::shufflePlay(const QVariantList &tracks,bool offline){
    QVariantList playable;
    playable.reserve(tracks.size());
    for(const auto &item:tracks){
        const auto track=item.toMap();
        if(validID(idOf(track))&&!track.value("isEpisode").toBool())playable.append(item);
    }
    if(playable.isEmpty()){setMessage("No playable songs in this collection");return false;}
    std::mt19937 rng(std::random_device{}());
    if(offline){
        std::shuffle(playable.begin(),playable.end(),rng);
        return playOfflineCollection(playable,0,true);
    }
    const int first=std::uniform_int_distribution<int>(0,playable.size()-1)(rng);
    return playCollection(playable,first,false,true);
}
void Engine::enqueue(const QVariantList &tracks,bool playNext,bool offline){
    if(casting()){setMessage("Disconnect Cast before changing the local queue");return;}
    if(!ready()||!premium()||tracks.isEmpty()||trackIDs(tracks).isEmpty())return;
    if(radioActive_){setMessage("Select a music track to leave live radio");return;}
    if(episode_&&status_!="Stopped"){setMessage("Finish the podcast before queueing music");return;}
    if(queue_.isEmpty()||index_<0||episode_){
        if(!switching_){if(offline)playOffline(tracks,0);else playList(tracks,0,false);}
        return;
    }
    if(tracks.size()>10000){setMessage("Queue is full");return;}
    QueueEdit edit(playNext?QueueEdit::PlayNext:QueueEdit::Append);
    edit.tracks=tracks;
    stageQueueEdit(edit);
}

bool Engine::canEditQueue() const {
    return ready()&&!casting()&&!radioActive_&&!episode_&&
        !signingOut_&&!profileSelecting_&&index_>=0&&index_<queue_.size();
}

void Engine::stageQueueEdit(const QueueEdit &edit){
    if(!canEditQueue()){setMessage("Queue is unavailable for editing");return;}
    queueEdits_.append(edit);
    if(queueEdits_.size()==1)processQueueEdits();
}

void Engine::stageQueueRowEdit(QueueEdit::Kind kind,int row,int destination,const QVariantMap &expected){
    const int source=queueRow(row);
    const int target=destination<0?-1:queueRow(destination);
    if(source<0||source>=queue_.size()||source==index_||queue_.at(source).toMap()!=expected||
       (kind==QueueEdit::Move&&(target<0||target>=queue_.size()||target==source))){
        setMessage("Queue changed; select the song again");
        return;
    }
    QueueEdit edit(kind);
    edit.original=queue_;
    edit.source=source;
    edit.target=target;
    edit.afterTarget=row<destination;
    stageQueueEdit(edit);
}

void Engine::removeQueueItem(int row,const QVariantMap &expected){
    stageQueueRowEdit(QueueEdit::Remove,row,-1,expected);
}
void Engine::moveQueueItem(int row,int destination,const QVariantMap &expected){
    stageQueueRowEdit(QueueEdit::Move,row,destination,expected);
}
void Engine::moveQueueItemNext(int row,const QVariantMap &expected){
    stageQueueRowEdit(QueueEdit::MoveNext,row,-1,expected);
}
void Engine::clearQueue(){
    stageQueueEdit(QueueEdit(QueueEdit::Clear));
}

void Engine::processQueueEdits(){
    if(queueEdits_.isEmpty()||switching_)return;
    if(!canEditQueue()){
        queueEdits_.clear();
        setMessage("Queue is unavailable for editing");
        return;
    }
    const auto edit=queueEdits_.first();
    const int playingIndex=index_;
    const bool add=edit.kind==QueueEdit::Append||edit.kind==QueueEdit::PlayNext;
    const bool playNext=edit.kind==QueueEdit::PlayNext;
    const bool stopFlow=edit.kind==QueueEdit::Clear;
    const bool remove=edit.kind==QueueEdit::Remove;
    const bool moveNext=edit.kind==QueueEdit::MoveNext;
    const bool displayedOrder=shuffle_&&!offlineMode_&&!add&&!stopFlow;
    if(!add&&!stopFlow&&(edit.original!=queue_||edit.source==playingIndex)){
        queueEdits_.removeFirst();
        setMessage(edit.original==queue_?"The selected song is now playing":"Queue changed; select the song again");
        return;
    }
    auto updated=queue_;
    int newIndex=playingIndex;
    int from=-1,to=-1,target=-1;
    QString confirmation;
    if(add){
        if(!premium()){
            queueEdits_.removeFirst();setMessage("Connect to Deezer to verify playback access");return;
        }
        if(queue_.size()+edit.tracks.size()>10000){
            queueEdits_.removeFirst();setMessage("Queue is full");return;
        }
        if(offlineMode_){
            const auto cache=cacheIndex();
            for(const auto &track:edit.tracks){
                if(cacheKey(cache,idOf(track.toMap())).isEmpty()){
                    queueEdits_.removeFirst();setMessage("Only downloaded songs can be added to an offline queue");return;
                }
            }
        }
        int at=playNext?playingIndex+1:updated.size();
        for(const auto &track:edit.tracks)updated.insert(at++,track);
        confirmation=playNext?"Added to play next":"Added to queue";
    }else if(stopFlow){
        updated=QVariantList{queue_.at(playingIndex)};
        newIndex=0;
        confirmation="Queue cleared; current track retained";
    }else{
        from=displayedOrder?queueOrder_.indexOf(edit.source):edit.source;
        if(from<0){queueEdits_.removeFirst();setMessage("Queue changed; select the song again");return;}
        if(remove){
            updated.removeAt(edit.source);
            newIndex=playingIndex-(edit.source<playingIndex?1:0);
            confirmation="Removed from queue";
        }else{
            if(moveNext){
                const int current=queueIndex();
                to=from<current?current:current+1;
            }else{
                const int anchor=displayedOrder?queueOrder_.indexOf(edit.target):edit.target;
                if(anchor>=0)to=anchor-(from<anchor?1:0)+(edit.afterTarget?1:0);
            }
            if(to==from){queueEdits_.removeFirst();return;}
            if(to<0||to>=queue_.size()){
                queueEdits_.removeFirst();setMessage("Queue changed; select the song again");return;
            }
            if(displayedOrder){
                target=queueRow(to);
            }else{
                newIndex=QueueMove::activeAfter(playingIndex,from,to,queue_.size());
                if(newIndex<0){queueEdits_.removeFirst();return;}
                updated.move(from,to);
            }
            confirmation="Queue reordered";
        }
    }
    if(offlineMode_){
        queueEdits_.removeFirst();
        if(moveNext)emit queueMoveNextAboutToChange(from,to);
        queue_=updated;index_=newIndex;if(stopFlow)flow_=false;
        emit queueChanged();setMessage(confirmation);
        return;
    }
    switching_=true;
    run([edit,add,playNext,displayedOrder,updated,from,to,target,playingIndex,newIndex]{
        int result;
        if(add){
            auto q=QJsonDocument::fromVariant(edit.tracks).toJson(QJsonDocument::Compact);
            result=SFEnqueue(q.data(),playingIndex,playNext?1:0);
        }else if(displayedOrder){
            result=SFEditShuffledQueue(from,to,playingIndex,edit.source,target);
        }else{
            auto q=QJsonDocument::fromVariant(updated).toJson(QJsonDocument::Compact);
            result=SFReplaceQueue(q.data(),newIndex,playingIndex);
        }
        return QVariantMap{{"queueEditResult",result}};
    },[this,updated,newIndex,stopFlow,confirmation,moveNext,from,to](const QVariantMap &result){
        switching_=false;
        if(queueEdits_.isEmpty()){poll();return;}
        const int outcome=result.value("queueEditResult").toInt();
        if(outcome==2){
            if(!queueEdits_.first().waiting){
                queueEdits_.first().waiting=true;
                setMessage("Queue edit will apply after the track changes");
            }
            poll();
            return;
        }
        queueEdits_.removeFirst();
        if(outcome!=1){poll();setMessage("Could not update the queue");return;}
        if(stopFlow)cancelRecovery();
        if(moveNext)emit queueMoveNextAboutToChange(from,to);
        queue_=updated;index_=newIndex;if(stopFlow)flow_=false;
        updateQueueOrder();emit queueChanged();poll();setMessage(confirmation);
    },true,&playbackPool_);
}
void Engine::removeOffline(const QVariantList &tracks){
    if(!offlineStorageAvailable()){setMessage("Reconnect offline storage before removing downloads");return;}
    if(!configured_||!ready()||downloading_||removingDownloads_||switching_){setMessage("Finish other operations before removing downloads");return;}
    auto ids=trackIDs(tracks);if(ids.isEmpty())return;
    if(status_!="Stopped"&&status_!="Error"&&ids.contains(idOf(current_))){setMessage("Stop this track before removing its download");return;}
    if(offlineMode_&&status_!="Stopped"&&status_!="Error"){setMessage("Stop offline playback before removing downloads");return;}
    removingDownloads_=true;const QString dir=cachePath_;
    run([ids,dir]{auto path=dir.toUtf8();auto data=QJsonDocument::fromVariant(ids).toJson(QJsonDocument::Compact);return json(SFRemoveDownloads(path.data(),data.data()));},[this,ids](const QVariantMap&r){
        removingDownloads_=false;
        if(storageOnCard_&&!r.contains("error")&&offlineStorageAvailable()){
            auto retained=offline_;
            for(int i=retained.size()-1;i>=0;--i)if(ids.contains(idOf(retained[i].toMap())))retained.removeAt(i);
            if(writeList(dir_+"/offline.json",retained)){offline_=retained;savedIdsDirty_=true;}
        }
        refreshOffline();bool remaining=false;for(const auto &id:ids)if(isSaved(id.toString()))remaining=true;else if(!downloadExclusions_.contains(id))downloadExclusions_.append(id);
        if(!writeList(dir_+"/download-exclusions.json",downloadExclusions_)){autoUpdatePlaylists_=false;QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("autoUpdatePlaylists",false);emit settingsChanged();}
        setMessage(r.contains("error")||remaining?"Some downloads could not be removed; check the offline library":"Selected downloads removed");
    },true,&downloadPool_);
}

// Live radio uses Sailfish's native multimedia service. No Deezer credentials are
// attached to the station's request. Music and radio never run concurrently.
bool Engine::radioSaved(const QString &id)const{if(!localDataUnlocked_)return false;for(const auto &r:radios_)if(idOf(r.toMap())==id)return true;return false;}
void Engine::toggleRadioFavorite(const QVariantMap &station){
    auto id=idOf(station);if(!validStationID(id)||!configured_||!localDataUnlocked_)return;bool was=radioSaved(id);
    auto next=radios_;for(int i=next.size()-1;i>=0;--i)if(idOf(next[i].toMap())==id)next.removeAt(i);
    if(!was)next.append(QVariantMap{{"id",id},{"name",station.value("name").toString()},{"artworkUrl",station.value("artworkUrl").toString()}});
    if(!writeList(dir_+"/radios.json",next)){setMessage("Could not save radio favourite");return;}radios_=next;emit radiosChanged();
}
void Engine::playRadio(const QVariantMap &station){
    if(linkedProfile()){setMessage("Radio playback is not yet supported for linked profiles");return;}
    cancelRecovery();interruptBuffer();
    if(casting()){setMessage("Disconnect Cast before changing the local queue");return;}
    const auto id=station.value("stationId",station.value("id")).toString();if(!connected_||switching_||!validStationID(id))return;
    const auto uid=account_.value("userId").toString(),path=sessionPath();switching_=true;
    run([this,id,uid,path]{return pipeRequest("radioStream",id,uid,path);},[this,id](const QVariantMap&r){
        switching_=false;if(r.contains("error")){setMessage("Live station unavailable; try another station");return;}
        const QUrl url(r.value("streamUrl").toString());
        if(!url.isValid()||url.scheme()!="https"||url.host().isEmpty()||!url.userInfo().isEmpty()){setMessage("No secure stream available");return;}
        DZStop();DZClearPreload();QByteArray empty("[]");DZQueueSet(empty.data());lastFinished_=DZFinishedCount();
        stopRadio();if(!radioPlayer_)radioPlayer_.reset(new QMediaPlayer(this));
        radioActive_=true;offlineMode_=false;episode_=false;flow_=false;shuffle_=false;repeat_=0;
        current_={{"id","radio:"+id},{"stationId",id},{"name",r.value("name")},{"artistLine",QString("Live radio")},{"artworkUrl",r.value("artworkUrl")},{"isLiveRadio",true}};
        queue_=QVariantList{current_};queueOrder_.clear();queueEdits_.clear();index_=0;position_=duration_=0;format_.clear();preview_=false;status_="Buffering";
        radioPlayer_->setVolume(qRound(volume_*100));radioPlayer_->setMedia(QMediaContent(url));radioPlayer_->play();
        setMessage(QString());emit accountChanged();emit currentChanged();emit queueChanged();emit settingsChanged();emit playbackChanged();emit positionChanged();
    },true,&playbackPool_);
}
void Engine::stopRadio(){if(radioPlayer_){radioPlayer_->stop();radioPlayer_->setMedia(QMediaContent());}radioActive_=false;}
void Engine::pollRadio(){
    if(!radioPlayer_)return;const QString old=status_;const double oldVol=volume_;volume_=radioPlayer_->volume()/100.0;
    if(radioPlayer_->error()!=QMediaPlayer::NoError||radioPlayer_->mediaStatus()==QMediaPlayer::InvalidMedia){status_="Error";if(old!=status_)setMessage("This live stream could not be played");}
    else if(radioPlayer_->state()==QMediaPlayer::PausedState)status_="Paused";
    else if(radioPlayer_->state()==QMediaPlayer::PlayingState)status_=radioPlayer_->mediaStatus()==QMediaPlayer::BufferingMedia?"Buffering":"Playing";
    else status_="Stopped";
    if(old!=status_||oldVol!=volume_)emit playbackChanged();
}

QString Engine::plainBiography(const QString &html)const{return QTextDocumentFragment::fromHtml(html.left(200000)).toPlainText();}
static bool coverHost(const QUrl &u){const auto h=u.host().toLower();return u.isValid()&&u.scheme()=="https"&&u.userInfo().isEmpty()&&(u.port()==-1||u.port()==443)&&(h=="deezer.com"||h.endsWith(".deezer.com")||h=="dzcdn.net"||h.endsWith(".dzcdn.net"));}
QString Engine::artworkSource(const QString &url,bool networkAllowed)const{
    if(!configured_||!localDataUnlocked_||url.isEmpty()||!coverHost(QUrl(url)))return {};
    const auto path=configDir_+"/artwork/"+QString::fromLatin1(QCryptographicHash::hash(url.toUtf8(),QCryptographicHash::Sha256).toHex());
    QFileInfo file(path);if(file.isFile()&&!file.isSymLink()&&file.size()>0&&file.size()<=4*1024*1024)return QUrl::fromLocalFile(path).toString();
    return networkAllowed&&connected_?url:QString();
}
void Engine::cacheOfflineArtwork(){
    if(!connected_||!configured_||!downloadNetworkAllowed())return;
    // Save cover references from the retained metadata; no account cookies or extra provider.
    QSet<QString> seen;for(const auto &url:artworkPending_)seen.insert(url);
    for(const auto &x:offline_){auto url=x.toMap().value("artworkUrl").toString();if(seen.contains(url)||artworkResolved_.contains(url))continue;seen.insert(url);if(coverHost(QUrl(url))&&!artworkSource(url,false).startsWith("file:"))artworkPending_.append(url);}
    cacheNextArtwork();
}
void Engine::cacheNextArtwork(){
    if(artworkActive_||!connected_||!downloadNetworkAllowed()||QStorageInfo(dir_).bytesAvailable()<512LL*1024*1024)return;
    if(artworkPending_.isEmpty()){
        // Older downloads may have omitted album links or cover URLs. Resolve
        // only missing metadata, once per track per session, using the existing
        // public track-link request. No connection is attempted when offline.
        for(const auto &v:offline_){auto t=v.toMap();const auto id=idOf(t);if(!validID(id)||artworkResolved_.contains(id)||coverHost(QUrl(t.value("artworkUrl").toString())))continue;
            artworkResolved_.insert(id);artworkActive_=true;
            run([id]{auto a=id.toUtf8();return json(SFTrackLinks(a.data()));},[this,id](const QVariantMap&r){artworkActive_=false;
                if(!r.contains("error")){
                    const auto album=r.value("albumId").toString(),cover=r.value("artworkUrl").toString();bool changed=false;
                    for(int i=0;i<offline_.size();++i){auto old=offline_[i].toMap();if(idOf(old)!=id&&(!validID(album)||old.value("albumId").toString()!=album))continue;
                        for(const auto &k:QStringList{"albumId","albumName","artistId","artistName","artworkUrl"})if((old.value(k).toString().isEmpty()||(k=="artworkUrl"&&!coverHost(QUrl(old.value(k).toString()))))&&!r.value(k).toString().isEmpty()){old[k]=r[k];changed=true;}offline_[i]=old;
                        if(idOf(current_)==idOf(old)&&current_.value("artworkUrl").toString().isEmpty()&&coverHost(QUrl(cover))){current_["artworkUrl"]=cover;emit currentChanged();}
                    }
                    if(changed){storeLocal();emit offlineChanged();}
                }cacheOfflineArtwork();},false,&artworkPool_);return;
        }return;
    }
    const auto url=artworkPending_.takeFirst(),dir=configDir_;artworkResolved_.insert(url);artworkActive_=true;
    run([url,dir]{auto u=url.toUtf8(),d=dir.toUtf8();return success(SFCacheArtwork(d.data(),u.data()),"Cover unavailable");},[this,url](const QVariantMap&r){artworkActive_=false;if(!r.contains("error")){++artworkRevision_;emit artworkCached(url);emit artworkChanged();}cacheNextArtwork();},false,&artworkPool_);
}
void Engine::syncPins(){if(!configured_||!localDataUnlocked_||cachePath_.isEmpty())return;QVariantList ids;for(const auto &x:offline_)if(validID(idOf(x.toMap())))ids.append(idOf(x.toMap()));if(validID(activeDownloadId_))ids.append(activeDownloadId_);auto d=cachePath_.toUtf8(),j=QJsonDocument::fromVariant(ids).toJson(QJsonDocument::Compact);if(!SFSetPins(d.data(),j.data()))setMessage("Could not protect downloaded music from eviction");}
void Engine::toggleCurrentFavourite(){if(radioActive_){auto t=current_;t["id"]=t["stationId"];toggleRadioFavorite(t);return;}if(!canStageChanges()||!validID(idOf(current_)))return;int state=favoriteState("track",idOf(current_));if(state<0){if(!networkAvailable()||!connected_){setMessage("Unknown favourite status offline; use Actions to choose Save or Remove");return;}refreshFavorites("track");setMessage("Loading favourite status; try again shortly");return;}setFavorite("track",idOf(current_),state==0);}
bool Engine::downloadNetworkAllowed()const{if(!wifiOnly_)return network_.isOnline();auto c=network_.defaultConfiguration();return network_.isOnline()&&c.state().testFlag(QNetworkConfiguration::Active)&&c.bearerType()==QNetworkConfiguration::BearerWLAN;}
void Engine::setWifiOnly(bool v){wifiOnly_=v;updateDownloadNetwork();QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("wifiOnly",v);emit settingsChanged();}
void Engine::setAutoUpdatePlaylists(bool v){autoUpdatePlaylists_=v;QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("autoUpdatePlaylists",v);emit settingsChanged();if(v)updateDownloadedPlaylists();else playlistPending_.clear();}
void Engine::updateDownloadedPlaylists(){
    if(profileSelecting_||signingOut_)return;
    if(!autoUpdatePlaylists_||!connected_||!premium()||!downloadNetworkAllowed()||busy()||downloading_||playlistSyncActive_||!playlistPending_.isEmpty())return;
    watchedPlaylists_.clear();for(const auto &x:offline_)for(const auto &v:x.toMap().value("offlinePlaylists").toList()){const auto m=v.toMap();if(validID(idOf(m)))watchedPlaylists_.insert(idOf(m),m.value("name").toString());}
    playlistPending_=watchedPlaylists_.keys();syncNextPlaylist();
}
void Engine::syncNextPlaylist(){
    if(profileSelecting_||signingOut_)return;
    if(!autoUpdatePlaylists_){playlistPending_.clear();return;}if(!connected_||!premium()||!downloadNetworkAllowed())return;
    if(playlistSyncActive_||downloading_||playlistPending_.isEmpty())return;
    if(busy()||switching_||removingDownloads_){QTimer::singleShot(5000,this,[this]{syncNextPlaylist();});return;}
    const auto id=playlistPending_.takeFirst(),name=watchedPlaylists_.value(id);playlistSyncActive_=true;
    run([id]{auto a=id.toUtf8();return json(DZPlaylistTracksJSON(a.data()));},[this,id,name](const QVariantMap&r){
        playlistSyncActive_=false;QVariantList missing;
        if(autoUpdatePlaylists_&&connected_&&premium()&&downloadNetworkAllowed()&&!r.contains("error")){
            const QVariantMap membership{{"id",id},{"name",name}};
            for(const auto &v:r.value("tracks",r.value("items")).toList()){
                auto t=v.toMap();if(!validID(idOf(t))||downloadExclusions_.contains(idOf(t)))continue;bool found=false;
                for(int i=0;i<offline_.size();++i){auto old=offline_[i].toMap();if(idOf(old)!=idOf(t))continue;found=true;auto m=old.value("offlinePlaylists").toList();bool exists=false;for(const auto &x:m)if(idOf(x.toMap())==id)exists=true;if(!exists){m.append(membership);old["offlinePlaylists"]=m;offline_[i]=old;}break;}
                if(!found){t["offlinePlaylists"]=QVariantList{membership};missing.append(t);}
            }
            storeLocal();emit offlineChanged();if(!missing.isEmpty())saveOffline(missing);
        }
        if(!downloading_&&!playlistPending_.isEmpty())QTimer::singleShot(1000,this,[this]{syncNextPlaylist();});
    });
}

int Engine::sleepSeconds()const{return sleepDeadline_>0?int(qMax<qlonglong>(0,sleepDeadline_-nowSeconds())):0;}
void Engine::setSleepTimer(int minutes){
    if(minutes<0||minutes>180)return;
    sleepDeadline_=minutes?nowSeconds()+minutes*60:0;
    if(minutes)sleepTimer_.start(1000);else sleepTimer_.stop();emit sleepChanged();
}
void Engine::checkSleep(){
    if(!sleepDeadline_){sleepTimer_.stop();return;}
    if(nowSeconds()>=sleepDeadline_&&!switching_){sleepDeadline_=0;sleepTimer_.stop();pause();setMessage("Sleep timer ended");}
    emit sleepChanged();
}
int Engine::requestOfflineStorageUsage(){
    const int token=++token_;
    const auto cache=cacheDirectory_,path=cachePath_;
    const int fd=cacheFd_;
    const auto tracks=localDataUnlocked_?offline_:QVariantList();
    run([cache,path,fd,tracks]{
        if(!OfflineStorage::stillAttached(cache,fd))return err("Offline storage unavailable");
        const auto index=readCacheIndex(path),entries=index.value("entries").toMap();
        QVariantMap sizes;
        QSet<QString> keys;
        qlonglong retained=0;
        double total=0;
        for(const auto &item:tracks){
            const auto track=item.toMap();
            const auto id=idOf(track),key=cacheKey(index,id,track.value("cacheKey").toString(),path);
            if(key.isEmpty())continue;
            const auto bytes=entries.value(key).toMap().value("size").toLongLong();
            sizes[id]=bytes;
            if(!keys.contains(key)){keys.insert(key);retained+=bytes;}
        }
        for(const auto &entry:entries)
            total+=qMax<qlonglong>(0,entry.toMap().value("size").toLongLong());
        const auto gib=[](double bytes){return QString::number(bytes/(1024.0*1024*1024),'f',2)+" GiB";};
        const auto summary=QString("Downloads %1 · Other cached audio %2 · Free space %3")
            .arg(gib(retained),gib(qMax(0.0,total-retained)),gib(qMax<qlonglong>(0,QStorageInfo(cache).bytesAvailable())));
        return QVariantMap{{"summary",summary},{"sizes",sizes}};
    },[this,token](const QVariantMap &result){
        emit response(token,localDataUnlocked_?result:QVariantMap());
    },false,&datePool_);
    return token;
}
bool Engine::isPinned(const QString &kind,const QString &id)const{if(!localDataUnlocked_)return false;for(const auto &v:pinned_){auto t=v.toMap();if(t.value("kind").toString()==kind&&idOf(t)==id)return true;}return false;}
void Engine::togglePin(const QString &kind,const QVariantMap &item){
    const auto id=idOf(item);if(!configured_||!localDataUnlocked_||(kind!="album"&&kind!="artist"&&kind!="playlist"&&kind!="radio")||!(kind=="radio"?validStationID(id):validID(id)))return;
    auto next=pinned_;for(int i=next.size()-1;i>=0;--i){auto t=next[i].toMap();if(t.value("kind").toString()==kind&&idOf(t)==id)next.removeAt(i);}
    if(next.size()==pinned_.size()){if(next.size()>=24){setMessage("Home has room for 24 pinned items");return;}const QUrl art(item.value("artworkUrl").toString());const QString host=art.host().toLower();const bool validArt=art.scheme()=="https"&&art.userInfo().isEmpty()&&(art.port(-1)==-1||art.port(-1)==443)&&(host=="dzcdn.net"||host.endsWith(".dzcdn.net")||host=="deezer.com"||host.endsWith(".deezer.com"));QVariantMap pin{{"kind",kind},{"id",id},{"name",item.value("name",item.value("title")).toString().left(512)},{"artworkUrl",validArt?art.toString().left(2048):QString()},{"artistLine",item.value("artistLine",item.value("artistName")).toString().left(512)}};next.append(pin);}
    if(!writeList(dir_+"/pinned.json",next)){setMessage("Could not save Home shortcuts");return;}pinned_=next;emit pinsChanged();
}
void Engine::playlistEdit(const QString &kind,const QVariantMap &payload){
    if(!connected_||busy()||!networkAvailable()){emit playlistEditFinished(false);return;}
    const auto uid=account_.value("userId").toString(),path=sessionPath();
    const auto arg=QString::fromUtf8(QJsonDocument::fromVariant(payload).toJson(QJsonDocument::Compact));
    run([this,kind,arg,uid,path]{return pipeRequest(kind,arg,uid,path);},[this](const QVariantMap&r){bool ok=r.value("ok").toBool()&&!r.contains("error");if(ok){++libraryRevision_;emit libraryStateChanged();emit libraryChanged();setMessage("Playlist updated");}else setMessage("Playlist edit could not be verified; refresh before retrying");emit playlistEditFinished(ok);});
}
void Engine::movePlaylistTrack(const QString &id,const QString &track,int direction,const QVariantList &tracks){
    QVariantList ids;for(const auto &v:tracks){auto k=idOf(v.toMap());if(!validID(k)){emit playlistEditFinished(false);return;}ids.append(k);}if(!validID(id)||!validID(track)||ids.size()>1000||(direction!=-1&&direction!=1)){emit playlistEditFinished(false);return;}playlistEdit("playlistMove",{{"id",id},{"track",track},{"direction",direction},{"order",ids}});
}
void Engine::updatePlaylistDetails(const QString &id,const QString &title,const QString &description,bool privacy){
    if(!validID(id)||title.trimmed().isEmpty()||title.toUtf8().size()>512||description.toUtf8().size()>4096){emit playlistEditFinished(false);return;}playlistEdit("playlistUpdate",{{"id",id},{"title",title.trimmed()},{"description",description},{"private",privacy}});
}

// Opt-in single-track Cast sender. All socket operations run in the dedicated
// worker pool; the GUI may synchronously revoke media and interrupt reads.
bool Engine::castNetworkAllowed()const{auto c=network_.defaultConfiguration();return network_.isOnline()&&c.state().testFlag(QNetworkConfiguration::Active)&&c.bearerType()==QNetworkConfiguration::BearerWLAN;}
void Engine::setCastEnabled(bool on){if(!configured_)return;castEnabled_=on;QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("castEnabled",on);if(!on){stopCast();castFingerprint_.clear();}emit castChanged();}
void Engine::probeCast(const QString &address){
    if(!castEnabled_||casting()||castBusy_||!castNetworkAllowed())return;
    castFingerprint_.clear();castStatus_="Reading receiver certificate (no media sent)";castBusy_=true;emit castChanged();
    run([address]{auto a=address.trimmed().toUtf8();return json(SFCastProbe(a.data()));},[this](const QVariantMap&r){castBusy_=false;if(castEnabled_)castFingerprint_=r.value("fingerprint").toString();castStatus_=castFingerprint_.isEmpty()?"Receiver certificate unavailable":"Verify fingerprint independently before casting";emit castChanged();},false,&castPool_);
}
void Engine::startCast(const QString &address,const QString &fingerprint){startReceiver(address,fingerprint,false);}
void Engine::startDLNA(const QString &controlUrl){startReceiver(controlUrl,QString(),true);}
void Engine::startReceiver(const QString &address,const QString &fingerprint,bool dlna){
    if(!castEnabled_||casting()||castBusy_||!castNetworkAllowed()||!connected_||!premium()||episode_||radioActive_||preview_||switching_||!validID(idOf(current_))||!savedSession()){castStatus_="Select an eligible music track and connect to Deezer on trusted Wi-Fi first";emit castChanged();return;}
    auto pin=fingerprint.trimmed();pin.remove(':');if(!dlna&&!QRegularExpression("^[A-Fa-f0-9]{64}$").match(pin).hasMatch()){castStatus_="Enter the independently verified SHA-256 certificate fingerprint";emit castChanged();return;}
    if(!SFCastBegin())return;
    const bool wasPlaying=status_=="Playing";DZPause();DZClearPreload();castLocalIndex_=index_;castLocalTrack_=current_;castDLNA_=dlna;
    const auto path=sessionPath(),uid=account_.value("userId").toString(),id=idOf(current_);const int q=quality_;const double seconds=position_/1000.0;
    castNetworkId_=network_.defaultConfiguration().identifier();castStarting_=true;castBusy_=true;castStopping_=false;castStatus_="Preparing this track for the receiver";status_="Buffering";castTimer_.start(2000);emit castChanged();emit playbackChanged();
    run([path,uid,id,address,pin,q,seconds,dlna]{QFile f(path);if(QFileInfo(path).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()<1||f.size()>4096){SFCastStop();return err("Saved session unavailable");}auto secret=f.read(4096),u=uid.toUtf8(),i=id.toUtf8(),a=address.trimmed().toUtf8(),p=pin.toUtf8();auto r=json(dlna?SFDLNAStart(secret.data(),u.data(),i.data(),a.data(),q,seconds):SFCastStart(secret.data(),u.data(),i.data(),a.data(),p.data(),q,seconds));secret.fill('\0');if(r.contains("error"))SFCastStop();return r;},[this,wasPlaying](const QVariantMap&r){castBusy_=false;castStarting_=false;if(castStopping_||!castNetworkAllowed()||network_.defaultConfiguration().identifier()!=castNetworkId_||r.contains("error")){SFCastAbort();castStatus_="Cast did not start or was interrupted";const bool resumeLocal=wasPlaying&&!castStopping_;casting_=true;stopCast();if(resumeLocal)setMessage("Cast failed; resume on your phone after disconnecting");return;}casting_=true;castStatus_=castDLNA_?"Playing on DLNA receiver":"Playing on Chromecast";castState(r);emit castChanged();},false,&castPool_);
}
void Engine::castState(const QVariantMap&r){
    auto s=r.value("state").toString();QString prev=status_;status_=s=="PLAYING"?"Playing":s=="PAUSED"?"Paused":s=="BUFFERING"?"Buffering":"Stopped";
    const double d=r.value("duration").toDouble()*1000.0;if(d>0&&d<=86400000&&d!=duration_){duration_=d;emit playbackChanged();}position_=qBound(0.0,r.value("position").toDouble()*1000.0,qMax(duration_,0.0));emit positionChanged();if(prev!=status_)emit playbackChanged();
    if(s=="IDLE"&&r.value("idleReason").toString()=="FINISHED"){castAdvance(true);return;}
    if(s=="IDLE"||s.isEmpty())stopCast();
}
void Engine::castCommand(const QString &action,double seconds){
    if(!casting_||castBusy_||castStopping_)return;castBusy_=true;emit castChanged();
    run([action,seconds]{auto a=action.toUtf8();return json(SFCastCommand(a.data(),seconds));},[this](const QVariantMap&r){castBusy_=false;if(castStopping_||r.contains("error")){stopCast();return;}castState(r);emit castChanged();},false,&castPool_);
}
// Only the existing, verified online queue is available to the receiver.
// A replacement queue still requires an explicit disconnect.
void Engine::castAdvance(bool automatic){
    if(!casting_||castBusy_||castStopping_)return;
    if(automatic&&repeat_==2&&index_>=0){castPlayIndex(index_);return;}
    const int row=queueIndex();
    if(row+1<queue_.size()){castPlayIndex(queueRow(row+1));return;}
    if(repeat_==1&&!queue_.isEmpty()){castPlayIndex(queueRow(0));return;}
    if(automatic)stopCast();
}
void Engine::castPlayIndex(int i){
    if(!casting_||castBusy_||castStopping_||!castNetworkAllowed()||!connected_||!premium()||i<0||i>=queue_.size())return;
    const auto track=queue_[i].toMap();const auto id=idOf(track);
    if(!validID(id)||track.value("isEpisode").toBool()||track.value("isLiveRadio").toBool()){setMessage("Only eligible online music can be cast");stopCast();return;}
    const auto path=sessionPath(),uid=account_.value("userId").toString();const int q=quality_;
    castBusy_=true;status_="Buffering";castStatus_="Preparing next track";emit playbackChanged();emit castChanged();
    run([path,uid,id,q]{QFile f(path);if(QFileInfo(path).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()<1||f.size()>4096){auto failure=err("Saved session unavailable");failure["queueBlocked"]=true;return failure;}auto secret=f.read(4096),u=uid.toUtf8(),t=id.toUtf8();auto r=json(SFCastNext(secret.data(),u.data(),t.data(),q));secret.fill('\0');return r;},[this,i,track](const QVariantMap&r){castBusy_=false;if(castStopping_||!castNetworkAllowed()||r.contains("error")){stopCast();return;}current_=track;index_=i;duration_=track.value("durationMs").toDouble();position_=0;emit currentChanged();emit queueChanged();castStatus_=castDLNA_?"Playing on DLNA receiver":"Playing on Chromecast";castState(r);emit castChanged();},false,&castPool_);
}
void Engine::castNetworkChanged(){if(casting()&&(!castNetworkAllowed()||network_.defaultConfiguration().identifier()!=castNetworkId_)){SFCastAbort();stopCast();}}
void Engine::stopCast(){
    if(!casting())return;castTimer_.stop();castStopping_=true;castStatus_="Disconnecting";emit castChanged();
    if(castBusy_){SFCastAbort();return;}
    castBusy_=true;emit castChanged();run([]{SFCastStop();return QVariantMap{};},[this](const QVariantMap&){casting_=false;castStarting_=false;castBusy_=false;castStopping_=false;castNetworkId_.clear();castDLNA_=false;index_=castLocalIndex_;current_=castLocalTrack_;castLocalIndex_=-1;castLocalTrack_.clear();castStatus_="Disconnected; original local track remains paused";emit currentChanged();emit queueChanged();poll();emit castChanged();emit playbackChanged();},false,&castPool_);
}

QString Engine::changeOwner()const{
    if(!localDataUnlocked_)return {};
    const auto uid=account_.value("userId").toString();if(connected_&&validID(uid)&&savedSession())return uid;
    if(!premium()||!savedSession())return {};
    QFile f(dir_+"/offline-access.json");if(QFileInfo(f.fileName()).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()>4096)return {};
    auto id=QJsonDocument::fromJson(f.readAll()).object().value("userId").toString();return validID(id)?id:QString();
}
bool Engine::canStageChanges()const{return !changeOwner().isEmpty();}
bool Engine::rememberLibrarySnapshot(const QString &kind,const QVariantList &rows){
    const auto uid=changeOwner();if(uid.isEmpty()||!connected_||rows.size()>10000)return false;
    for(const auto &v:librarySnapshots_){const auto row=v.toMap();if(row.value("owner").toString()==uid&&row.value("kind").toString()==kind&&row.value("rows").toList()==rows)return true;}
    auto next=librarySnapshots_;for(int i=next.size()-1;i>=0;--i)if(next[i].toMap().value("kind").toString()==kind)next.removeAt(i);
    next.append(QVariantMap{{"owner",uid},{"kind",kind},{"rows",rows}});if(!writeList(dir_+"/library-snapshots.json",next))return false;librarySnapshots_=next;librarySnapshotVersions_[kind]=librarySnapshotVersions_.value(kind,1)+1;return true;
}
void Engine::loadLibrarySnapshots(){const auto owner=changeOwner();if(owner.isEmpty())return;for(const auto &v:librarySnapshots_){auto p=v.toMap();if(p.value("owner").toString()!=owner)continue;const auto kind=p.value("kind").toString();QSet<QString> ids;for(const auto &r:p.value("rows").toList())if(validID(idOf(r.toMap())))ids.insert(idOf(r.toMap()));favouriteIds_[kind]=ids;knownFavourites_.insert(kind);}}
bool Engine::stageChange(QVariantMap p){
    const auto uid=changeOwner();if(uid.isEmpty()||syncingChanges_||pendingChanges_.size()>=200){setMessage("A verified saved account and available change queue are required");return false;}
    p["owner"]=uid;p["queuedAt"]=QDateTime::currentMSecsSinceEpoch();p["uncertain"]=false;
    auto next=pendingChanges_;
    if(p.value("action").toString()=="favorite")for(int i=next.size()-1;i>=0;--i){auto x=next[i].toMap();if(!x.value("uncertain").toBool()&&x.value("owner")==p.value("owner")&&x.value("action")==p.value("action")&&x.value("kind")==p.value("kind")&&x.value("id")==p.value("id"))next.removeAt(i);}
    next.append(p);if(!writeList(dir_+"/pending-changes.json",next)){setMessage("Could not save offline change");return false;}
    pendingChanges_=next;++libraryRevision_;emit libraryStateChanged();emit pendingChangesChanged();setMessage("Saved change; will synchronise when connected");return true;
}
void Engine::syncPendingChanges(){
    if(profileSelecting_||signingOut_)return;
    if(!connected_||!networkAvailable()||!savedSession()||busy()||syncingChanges_||pendingChanges_.isEmpty())return;
    auto p=pendingChanges_.first().toMap();if(p.value("uncertain").toBool()||p.value("owner").toString()!=account_.value("userId").toString())return;
    // Persist the in-flight marker before sending a non-idempotent request.
    // On failure or process death never replay a possibly applied mutation.
    auto next=pendingChanges_;auto marked=p;marked["uncertain"]=true;next[0]=marked;if(!writeList(dir_+"/pending-changes.json",next)){setMessage("Unable to persist synchronisation checkpoint");return;}pendingChanges_=next;syncingChanges_=true;emit pendingChangesChanged();
    mutateLibrary(p,[this,p](const QVariantMap&r){syncingChanges_=false;if(!r.contains("error")&&r.value("ok").toBool()){
        auto next=pendingChanges_;if(!next.isEmpty())next.removeFirst();if(writeList(dir_+"/pending-changes.json",next))pendingChanges_=next;
        const auto kind=p.value("action").toString()=="favorite"?p.value("kind").toString():QString("playlist");knownFavourites_.remove(kind);refreshFavorites(kind);++libraryRevision_;emit libraryStateChanged();emit libraryChanged();setMessage("Queued library change synchronised");
    }else setMessage("Queued change needs review: server outcome is uncertain");emit pendingChangesChanged();});
}
void Engine::discardPendingChange(int i){if(!localDataUnlocked_||syncingChanges_||i<0||i>=pendingChanges_.size())return;auto next=pendingChanges_;next.removeAt(i);if(!writeList(dir_+"/pending-changes.json",next))return;pendingChanges_=next;++libraryRevision_;emit libraryStateChanged();emit pendingChangesChanged();}

bool Engine::bufferNetworkAllowed() const {
    return networkAvailable()&&(!bufferWifiOnly_||castNetworkAllowed());
}
void Engine::interruptBuffer(){if(bufferInFlight_)SFInterruptDownload();}
void Engine::setBufferMode(int mode){
    if(!configured_||mode<0||mode>3)return;bufferMode_=mode;interruptBuffer();
    if(!mode&&!gapless_&&ready())DZClearPreload();
    QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("bufferMode",mode);emit settingsChanged();
}
void Engine::setBufferWifiOnly(bool on){
    if(!configured_)return;bufferWifiOnly_=on;if(!bufferNetworkAllowed()){interruptBuffer();if(!gapless_&&ready())DZClearPreload();}
    QSettings(dir_+"/settings.ini",QSettings::IniFormat).setValue("bufferWifiOnly",on);emit settingsChanged();
}
void Engine::updateBuffer(){
    if(profileSelecting_||signingOut_)return;
    auto report=[this](const QString &s){if(bufferStatus_!=s){bufferStatus_=s;emit bufferChanged();}};
    if(!offlineStorageAvailable()){interruptBuffer();report("Offline storage unavailable");return;}
    if(!bufferMode_||!connected_||!premium()||offlineMode_||episode_||radioActive_||casting()||shuffle_||repeat_==2||status_!="Playing"||switching_||index_<0){interruptBuffer();report(bufferMode_?"Inactive":"Off");return;}
    if(!bufferNetworkAllowed()){interruptBuffer();report("Waiting for allowed connection");return;}
    if(downloading_||downloadInFlight_||removingDownloads_){interruptBuffer();report("Downloads take priority");return;}
    if(bufferInFlight_||busy())return;
    if(QStorageInfo(cacheDirectory_).bytesAvailable()<1024LL*1024*1024){report("Low storage; look-ahead paused");return;}
    const int limit=bufferMode_==1?1:bufferMode_==2?3:6;
    const auto idx=cacheIndex();const auto now=nowSeconds();
    // Cache entries are checked again every pass, so eviction is never reported as a hit.
    // A lower-quality service fallback is remembered only for this session and quality.
    const QString format=quality_==2?"FLAC":quality_==1?"MP3_320":"MP3_128";
    QVariantMap wanted;int count=0,total=0;qlonglong ahead=0;QSet<QString> seen;
    for(int offset=1;offset<=limit&&offset<queue_.size();++offset){
        int row=index_+offset;if(row>=queue_.size()){if(repeat_!=1)break;row%=queue_.size();}
        auto t=queue_[row].toMap();const auto id=idOf(t);if(!validID(id)||seen.contains(id))continue;seen.insert(id);
        if(bufferMode_==3&&ahead>=15*60*1000)break;
        ahead+=qMax<qlonglong>(0,t.value("durationMs").toLongLong());++total;
        const auto exact=cacheKey(idx,id,id+"."+format);
        const auto known=bufferedKeys_.value(id);
        if(!exact.isEmpty()||(!known.isEmpty()&&!cacheKey(idx,id,known).isEmpty())){++count;continue;}
        if(wanted.isEmpty()&&bufferRetryAfter_.value(id)<=now)wanted=t;
    }
    report(QString("%1 of %2 upcoming tracks cached").arg(count).arg(total));
    if(wanted.isEmpty()||!SFBeginDownload())return;
    bufferInFlight_=true;bufferTrack_=idOf(wanted);const auto trackId=bufferTrack_;
    const auto path=sessionPath(),uid=account_.value("userId").toString();const int q=quality_;
    report(QString("%1 of %2 cached · buffering next songs").arg(count).arg(total));
    run([wanted,path,uid,q]{QFile f(path);if(QFileInfo(path).isSymLink()||!f.open(QIODevice::ReadOnly)||f.size()<1||f.size()>4096){auto failure=err("Saved session unavailable");failure["queueBlocked"]=true;return failure;}auto secret=f.read(4096),u=uid.toUtf8(),id=idBytes(wanted);auto r=json(SFDownloadEncrypted(secret.data(),u.data(),id.data(),wanted.value("durationMs").toLongLong(),q));secret.fill('\0');return r;},[this,trackId,q](const QVariantMap&r){
        SFEndDownload();bufferInFlight_=false;bufferTrack_.clear();
        if(bufferRetryAfter_.size()>1000)bufferRetryAfter_.clear();if(bufferedKeys_.size()>1000)bufferedKeys_.clear();
        const auto k=r.value("key").toString();if(q==quality_&&!r.contains("error")&&!cacheKey(cacheIndex(),trackId,k).isEmpty())bufferedKeys_[trackId]=k;
        else bufferRetryAfter_[trackId]=nowSeconds()+60;
        if(downloading_)updateDownloadNetwork();
    },false,&downloadPool_);
}
void Engine::cancelRecovery(){recoveryRow_=-1;recoveryTrack_.clear();recoveryAt_=0;recoveryAttempts_=0;recoveryPosition_=0;pendingSeek_=0;pendingSeekId_.clear();}
void Engine::scheduleRecovery(int row,qlonglong ms){
    if(!connected_||!premium()||offlineMode_||episode_||casting()||radioActive_||row<0||row>=queue_.size())return;
    if(recoveryAttempts_>=3){setMessage("Playback recovery stopped; tap Play to retry");return;}
    recoveryRow_=row;recoveryTrack_=queue_[row].toMap();recoveryPosition_=qMax<qlonglong>(0,ms);recoveryAt_=nowSeconds()+10*(recoveryAttempts_+1);
    setMessage("Playback interrupted; will retry when the connection returns");
}
void Engine::retryRecovery(){
    if(profileSelecting_||signingOut_)return;
    if(recoveryRow_<0)return;
    if(recoveryRow_>=queue_.size()||queue_[recoveryRow_].toMap()!=recoveryTrack_||casting()||radioActive_||offlineMode_||episode_||!premium()||status_=="Playing"||status_=="Paused"){cancelRecovery();return;}
    if(!networkAvailable()||!connected_||switching_||nowSeconds()<recoveryAt_)return;
    if(recoveryAttempts_>=3){cancelRecovery();setMessage("Playback recovery stopped; tap Play to retry");return;}
    const int row=recoveryRow_;const auto ms=recoveryPosition_;recoveryRow_=-1;++recoveryAttempts_;startAt(row,ms,true);
}

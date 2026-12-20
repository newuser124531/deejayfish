// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: home
    property bool storageCancelRequested: false
    objectName: "musicHome"
    // Account-owned snapshots are held separately from the bounded presentation models.
    property var albums: []
    property var playlists: []
    property var artists: []
    property var albumShelf: []
    property var playlistShelf: []
    property var artistShelf: []
    property int albumToken: -1
    property int playlistToken: -1
    property int artistToken: -1
    property bool albumDirty: true
    property bool playlistDirty: true
    property bool artistDirty: true
    property bool shelfDirty: true
    property bool forceShelfRefresh: false
    property bool wasConnected: false
    property bool wasConnecting: false
    property bool initialLoginShown: false

    function refreshShelves() {
        if (!engine.connected) return;
        var day = Math.floor(Date.now() / 86400000);
        var a = Browse.homeShelf(albums, engine.recent, "album", day);
        var p = Browse.homeShelf(playlists, engine.recent, "playlist", day + 31);
        var r = Browse.homeShelf(artists, engine.recent, "artist", day + 62);
        // Compare only the 12-card outputs, not the entire library. Preserve
        // ListView delegates and scroll position when the shelf is unchanged.
        if (JSON.stringify(albumShelf) !== JSON.stringify(a)) albumShelf = a;
        if (JSON.stringify(playlistShelf) !== JSON.stringify(p)) playlistShelf = p;
        if (JSON.stringify(artistShelf) !== JSON.stringify(r)) artistShelf = r;
        shelfDirty = false;
    }
    function browse(k, t, a) {
        pageStack.push(Qt.resolvedUrl("BrowsePage.qml"), {kind:k, titleText:t, argument:a || ""});
    }
    function openSaved(type, item) {
        pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),
                       {kind:type, titleText:Browse.title(item), argument:String(item.id), detailItem:item});
    }
    function showPlayer() { pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")); }
    function actions(type, item) {
        pageStack.push(Qt.resolvedUrl("TrackActions.qml"), {entityType:type, entity:item});
    }
    function loadShelvesFromCache() {
        var a = engine.cachedLibrary("profileAlbums");
        var p = engine.cachedLibrary("playlists");
        var r = engine.cachedLibrary("profileArtists");
        if (a.cached) albums = Browse.valid(a.items);
        if (p.cached) playlists = Browse.valid(p.items);
        if (r.cached) artists = Browse.valid(r.items);
        refreshShelves();
    }
    function resetShelves() {
        albums = []; playlists = []; artists = [];
        albumShelf = []; playlistShelf = []; artistShelf = [];
        albumToken = -1; playlistToken = -1; artistToken = -1;
        albumDirty = true; playlistDirty = true; artistDirty = true;
        shelfDirty = true;
        forceShelfRefresh = false;
        shelfTimer.stop();
    }
    function refreshLibraryShelves(force) {
        if (force) {
            albumDirty = true; playlistDirty = true; artistDirty = true;
            forceShelfRefresh = true;
        }
        if (engine.connected && status === PageStatus.Active && (albumDirty || playlistDirty || artistDirty))
            shelfTimer.restart();
    }
    function fetchNextShelf() {
        // Never enqueue several background library requests ahead of browsing.
        if (!engine.connected || status !== PageStatus.Active || engine.busy ||
                albumToken >= 0 || playlistToken >= 0 || artistToken >= 0) return;
        if (homeScroll.moving || homeScroll.dragging) { shelfTimer.restart(); return; }
        if (albumDirty) {
            albumDirty = false;
            albumToken = engine.requestLibrary("profileAlbums", forceShelfRefresh);
        } else if (playlistDirty) {
            playlistDirty = false;
            playlistToken = engine.requestLibrary("playlists", forceShelfRefresh);
        } else if (artistDirty) {
            artistDirty = false;
            artistToken = engine.requestLibrary("profileArtists", forceShelfRefresh);
        } else {
            forceShelfRefresh = false;
        }
    }
    function receiveShelf(token, result) {
        // Failed refreshes leave the previous snapshot intact. Replies after a
        // disconnect cannot match a live token and must not repopulate Home.
        if (token === albumToken && albumToken >= 0) {
            albumToken = -1;
            if (!result.error && engine.connected) albums = Browse.valid(result.items || result.albums || []);
        } else if (token === playlistToken && playlistToken >= 0) {
            playlistToken = -1;
            if (!result.error && engine.connected) playlists = Browse.valid(result.items || result.playlists || []);
        } else if (token === artistToken && artistToken >= 0) {
            artistToken = -1;
            if (!result.error && engine.connected) artists = Browse.valid(result.items || result.artists || []);
        } else return;
        if (!engine.connected) return;
        shelfDirty = true;
        if (status === PageStatus.Active) refreshShelves();
        if (albumToken < 0 && playlistToken < 0 && artistToken < 0) {
            if (!albumDirty && !playlistDirty && !artistDirty) forceShelfRefresh = false;
            else refreshLibraryShelves();
        }
    }
    Timer { id: shelfTimer; interval: 1600; repeat: false; onTriggered: home.fetchNextShelf() }
    Component.onCompleted: {
        wasConnected = engine.connected;
        if (engine.connected) loadShelvesFromCache();
        refreshLibraryShelves();
        startup.start();
    }
    Timer {
        id: startup; interval: 300
        onTriggered: {
            if (engine.savedSession && !engine.connected) {
                if (engine.ready && !engine.networkAvailable()) {
                    if (home.status === PageStatus.Active) home.browse("offline", "Downloads", "");
                }
                else engine.restoreSession();
            } else if (!home.initialLoginShown && home.status === PageStatus.Active && engine.configured &&
                       !engine.savedSession && !engine.connected && !engine.connecting && !engine.linkedProfile) {
                home.initialLoginShown = true;
                pageStack.push(Qt.resolvedUrl("LoginPage.qml"));
            }
        }
    }
    onStatusChanged: {
        if (status === PageStatus.Active) {
            if (engine.connected) {
                refreshLibraryShelves();
                if (shelfDirty) refreshShelves();
            }
            if (!initialLoginShown && !engine.savedSession && !engine.connected && !engine.linkedProfile && engine.configured)
                startup.restart();
        } else shelfTimer.stop();
    }
    Connections {
        target: engine
        onAccountChanged: {
            var failed = home.wasConnecting && !engine.connecting && !engine.connected;
            home.wasConnecting = engine.connecting;
            if (failed && engine.ready && home.status === PageStatus.Active && !engine.current.id)
                home.browse("offline", "Downloads", "");
            if (engine.connected && !home.wasConnected) {
                home.wasConnected = true;
                home.resetShelves();
                home.loadShelvesFromCache();
                home.refreshLibraryShelves();
            } else if (!engine.connected) {
                home.wasConnected = false;
                home.resetShelves();
            }
        }
        onLibraryChanged: home.refreshLibraryShelves(true)
        onBusyChanged: if (!engine.busy) home.refreshLibraryShelves()
        onRecentChanged: home.shelfDirty = true
        onResponse: home.receiveShelf(token, result)
    }
    MiniPlayer { id: mini; anchors.bottom: parent.bottom; width: parent.width; onOpenPlayer: home.showPlayer() }
    SilicaFlickable {
        id: homeScroll
        anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(0, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall/2) : 0; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mini.top
        contentHeight: content.height+Theme.paddingMedium; clip: true
        MusicMenu { homePage: true; canRefresh: engine.connected || engine.savedSession; onRefreshRequested: {if(engine.connected)home.refreshLibraryShelves(true);else engine.restoreSession()} onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml")) }
        Column {
            id: content; width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale*0.65
            PageHeader {
                title: I18n.t(engine.uiLanguage,"Music")
                // Reuse the subtitle rather than reserving a second full row.
                description: engine.connected ? (String(engine.account.name || "Account").replace(/[<>&]/g, "") + " · Profiles  ›") : (engine.linkedProfile ? "Linked profile · Profiles  ›" : appDisplayName)
                MouseArea {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    height: Math.min(parent.height, Theme.itemSizeSmall)
                    enabled: engine.connected||engine.linkedProfile
                    onClicked: pageStack.push(Qt.resolvedUrl("FamilyProfilesPage.qml"))
                }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; color: Theme.secondaryColor; visible: !engine.connected && !engine.offlineStorageMoving && text.length>0 && text!==engine.offlineStorageMoveResult; text: engine.message }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width-2*x
                wrapMode: Text.Wrap; color: Theme.secondaryColor
                visible: text.length > 0
                text: !engine.offlineStorageMoving ? engine.offlineStorageMoveResult
                      : home.storageCancelRequested ? I18n.t(engine.uiLanguage, "Canceling move…")
                      : engine.offlineStorageProgress === -2 ? I18n.t(engine.uiLanguage, "Finishing move…")
                      : I18n.t(engine.uiLanguage, "Moving offline music…") +
                        (engine.offlineStorageProgress >= 0 ? " " + engine.offlineStorageProgress + "%" : "")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: I18n.t(engine.uiLanguage, "Cancel move")
                visible: engine.offlineStorageMoving && engine.offlineStorageProgress !== -2
                enabled: !home.storageCancelRequested
                onClicked: home.storageCancelRequested = engine.cancelOfflineStorageMove()
            }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: engine.connecting || (engine.offlineStorageMoving && engine.offlineStorageProgress < 0); visible: running; size: BusyIndicatorSize.Medium }
            Button { anchors.horizontalCenter: parent.horizontalCenter; visible: !engine.connected && (!engine.linkedProfile||engine.savedSession); text: I18n.t(engine.uiLanguage,engine.savedSession?"Connect to Deezer":"Sign in to Deezer"); enabled: engine.configured&&!engine.connecting; onClicked: { if(engine.savedSession) engine.restoreSession(); else pageStack.push(Qt.resolvedUrl("LoginPage.qml")) } }
            BackgroundItem {
                id: searchTile; x: Theme.horizontalPageMargin; width: parent.width-2*x; height: Math.max(Theme.itemSizeSmall,Theme.itemSizeMedium*0.86*engine.uiDensityScale); visible: engine.connected
                Rectangle { anchors.fill: parent; radius: Theme.paddingMedium; color: Theme.highlightBackgroundColor; opacity: searchTile.highlighted?0.35:0.12; border.width: 0 }
                Image { id: searchIcon; x: Theme.paddingMedium; anchors.verticalCenter: parent.verticalCenter; source: "image://theme/icon-m-search"; width: Theme.iconSizeMedium; height: width }
                Label { anchors.left: searchIcon.right; anchors.leftMargin: Theme.paddingSmall; anchors.right: parent.right; anchors.rightMargin: Theme.paddingMedium; anchors.verticalCenter: parent.verticalCenter; text: I18n.t(engine.uiLanguage,"Search music"); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; truncationMode: TruncationMode.Fade }
                onClicked: home.browse("search","Search","")
            }
            SectionHeader { text: I18n.t(engine.uiLanguage,"Your library"); visible: engine.localDataUnlocked }
            SectionHeader { text: I18n.t(engine.uiLanguage,"Pinned to Home"); visible: engine.connected&&engine.pinned.length>0 }
            Grid {x:Theme.horizontalPageMargin;width:parent.width-2*x;columns:2;spacing:Theme.paddingSmall*engine.uiDensityScale;visible:engine.connected&&engine.pinned.length>0
                Repeater {model:engine.connected?engine.pinned:[];LibraryTile {width:(parent.width-parent.spacing)/2;title:Browse.title(modelData);subtitle:modelData.kind==="radio"?I18n.t(engine.uiLanguage,"Live radio"):modelData.artistLine||modelData.kind;glyph:modelData.kind==="radio"?"icon-m-media-radio":modelData.kind==="artist"?"icon-m-media-artists":modelData.kind==="playlist"?"icon-m-media-playlists":"icon-m-media-albums";onClicked:{if(modelData.kind==="radio")engine.playRadio(modelData);else pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:modelData.kind,titleText:Browse.title(modelData),argument:String(modelData.id),detailItem:modelData})}}}
            }
            ActionRow { visible:engine.connected&&engine.pinned.length>0; title:I18n.t(engine.uiLanguage,"Manage pinned items"); glyph:"icon-m-pin";onClicked:pageStack.push(Qt.resolvedUrl("PinsPage.qml"))}

            Grid {
                x: Theme.horizontalPageMargin; width: parent.width-2*x; columns: 2; spacing: Theme.paddingSmall*engine.uiDensityScale; visible: engine.connected
                Repeater { model: [
                    {k:"favorites",t:"Songs",s:"",g:"icon-m-like"},
                    {k:"profileAlbums",t:"Albums",s:"",g:"icon-m-media-albums"},
                    {k:"profileArtists",t:"Artists",s:"",g:"icon-m-media-artists"},
                    {k:"playlists",t:"Playlists",s:"",g:"icon-m-media-playlists"}]
                    LibraryTile { width: (parent.width-parent.spacing)/2; title: I18n.t(engine.uiLanguage,modelData.t); subtitle: modelData.s; glyph: modelData.g; onClicked: home.browse(modelData.k,modelData.t,"") }
                }
            }
            LibraryTile { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: engine.localDataUnlocked; title: I18n.t(engine.uiLanguage,"Downloads"); glyph: "icon-m-storage"; onClicked: home.browse("offline","Downloads","") }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: engine.downloading; text: engine.downloadStatus; wrapMode: Text.Wrap; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
            ActionRow { visible: engine.localDataUnlocked&&engine.downloadQueue.length>0; title: I18n.t(engine.uiLanguage,"Download queue"); subtitle: engine.downloadQueue.length+" remaining"; glyph: "icon-m-transfer"; onClicked: pageStack.push(Qt.resolvedUrl("DownloadQueuePage.qml")) }
            Row { x: Theme.horizontalPageMargin; width: parent.width-2*x; spacing: Theme.paddingSmall*engine.uiDensityScale; visible: engine.connected
                LibraryTile { width: (parent.width-parent.spacing)/2; title: I18n.t(engine.uiLanguage,"Podcasts"); glyph: "icon-m-mic"; onClicked: home.browse("podcasts","Podcasts","") }
                LibraryTile { width: (parent.width-parent.spacing)/2; title: I18n.t(engine.uiLanguage,"Radio"); glyph: "icon-m-media"; onClicked: pageStack.push(Qt.resolvedUrl("RadioPage.qml")) }
            }
            HomeShelf { topGap: Theme.paddingMedium*engine.uiDensityScale; heading: I18n.t(engine.uiLanguage,"Saved albums"); type: "album"; items: engine.connected?home.albumShelf:[]; onOpenItem: home.openSaved("album",item); onOpenActions: home.actions("album",item); onOpenAll: home.browse("profileAlbums","Albums","") }
            HomeShelf { topGap: Theme.paddingSmall/3; heading: I18n.t(engine.uiLanguage,"Saved playlists"); type: "playlist"; items: engine.connected?home.playlistShelf:[]; onOpenItem: home.openSaved("playlist",item); onOpenActions: home.actions("playlist",item); onOpenAll: home.browse("playlists","Playlists","") }
            HomeShelf { topGap: Theme.paddingSmall/3; heading: I18n.t(engine.uiLanguage,"Saved artists"); type: "artist"; showSubtitle: false; titleLines: 2; items: engine.connected?home.artistShelf:[]; onOpenItem: home.openSaved("artist",item); onOpenActions: home.actions("artist",item); onOpenAll: home.browse("profileArtists","Artists","") }
            SectionHeading { text: I18n.t(engine.uiLanguage,"Discover"); visible: engine.connected }
            LibraryTile { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: engine.connected; title: "Flow"; glyph: "icon-m-play"; featured: true; onClicked: home.browse("flow","Flow","") }
            Row { x: Theme.horizontalPageMargin; width: parent.width-2*x; spacing: Theme.paddingSmall*engine.uiDensityScale; visible: engine.connected
                LibraryTile { width: (parent.width-parent.spacing)/2; title: I18n.t(engine.uiLanguage,"Discover"); glyph: "icon-m-music"; onClicked: pageStack.push(Qt.resolvedUrl("DiscoverPage.qml")) }
                LibraryTile { width: (parent.width-parent.spacing)/2; title: I18n.t(engine.uiLanguage,"Charts"); glyph: "icon-m-levels"; onClicked: home.browse("charts","Charts","") }
            }
            BackgroundItem { width: parent.width; height: Theme.itemSizeSmall*0.86+Theme.paddingMedium*engine.uiDensityScale; visible: engine.connected && engine.recent.length>0; onClicked: home.browse("recent","Recently played","")
                Label { x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: Theme.paddingMedium*engine.uiDensityScale/2; text: I18n.t(engine.uiLanguage,"History"); font.pixelSize: Theme.fontSizeLarge*engine.uiTextScale }
                Label { anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: Theme.paddingMedium*engine.uiDensityScale/2; text: I18n.t(engine.uiLanguage,"See all  ›"); font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; color: engine.purpleAccent?"#c5a0ff":Theme.highlightColor }
            }
            Repeater { model: engine.connected?engine.recent.slice(0,5):[]
                ListItem { id: recentRow; width: content.width; contentHeight: Math.max(Theme.itemSizeSmall*0.85,recentWords.implicitHeight+Theme.paddingSmall*engine.uiDensityScale,recentArt.height+Theme.paddingSmall*engine.uiDensityScale); onClicked: {if(engine.connected)engine.playList(engine.recent,index,false);else if(engine.isSaved(String(modelData.id)))engine.playOffline([modelData],0)}
                    Artwork { id: recentArt; x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; width: Math.min(Theme.itemSizeSmall*1.15,Theme.itemSizeSmall*engine.uiDensityScale); height: width; artworkUrl: modelData.artworkUrl || "" }
                    OverflowButton { id: recentMore; anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; onClicked: home.actions("track",modelData) }
                    Column { id: recentWords; anchors.left: recentArt.right; anchors.leftMargin: Theme.paddingMedium; anchors.right: recentMore.left; anchors.verticalCenter: parent.verticalCenter
                        Label { width: parent.width; text: Browse.title(modelData); textFormat: Text.PlainText; truncationMode: TruncationMode.Fade; font.pixelSize: Theme.fontSizeMedium*engine.uiTextScale }
                        Label { width: parent.width; text: Browse.subtitle(modelData,"track"); textFormat: Text.PlainText; color: Theme.secondaryColor; truncationMode: TruncationMode.Fade; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
                    }
                }
            }
            Item { width: parent.width; height: Theme.paddingMedium*engine.uiDensityScale }
            ActionRow { title: I18n.t(engine.uiLanguage,"Settings"); glyph: "icon-m-setting"; onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml")) }
        }
        VerticalScrollDecorator {}
    }
}

// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property var track: ({}) // compatible with the previous player and links
    property var entity: ({})
    property string entityType: "track"
    property var selection: []
    property string playlistId: ""
    property bool offlineSource: false
    property int sourceQueueRow: -1
    property bool linkedSong: false
    property var itemData: entity.id || entity.name ? entity : track
    property var music: []
    property int collectionToken: -1
    property int navigationToken: -1
    property int radioToken: -1
    property string pendingNavigation: ""
    property string errorText: ""
    property string notice: ""
    property bool collection: entityType==="album" || entityType==="artist" || entityType==="playlist"
    property bool musical: entityType==="track" || entityType==="selection" || collection
    property bool readyTracks: music.length>0 && collectionToken<0
    property bool canFavorite: entityType==="track"||entityType==="podcast"||collection
    property int favorite: {var revision=engine.libraryRevision;return canFavorite?engine.favoriteState(entityType,String(itemData.id)):-1}
    property bool saved: {var count=engine.offlineCount;return Browse.allSaved(music,function(id){return engine.isSaved(id)})}
    property bool anySaved: {var count=engine.offlineCount;for(var i=0;i<music.length;i++)if(engine.isSaved(String(music[i].id)))return true;return false}
    property bool canDownload: musical && entityType!=="artist" && readyTracks
    function load() {
        if(collectionToken>=0)return
        errorText=""
        if(selection.length)music=Browse.valid(selection)
        else if(entityType==="track" && itemData.id)music=[itemData]
        else if(collection)collectionToken=engine.request(entityType,String(itemData.id))
        if(canFavorite)engine.refreshFavorites(entityType)
    }
    function play(shuffled) {
        if(entityType==="episode") {engine.playEpisode(itemData);pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"));return}
        if(!readyTracks)return
        var playable=entityType==="playlist"?Browse.playlistPlaybackTracks(music,String(itemData.id)):music;
        if(shuffled){if(!engine.shufflePlay(playable,offlineSource))return}
        else if(offlineSource)engine.playOffline(playable,0)
        else engine.playList(playable,0,false)
        pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"))
    }
    function startMix() {
        if(radioToken>=0)return
        if(entityType==="artist")radioToken=engine.request("artistRadio",String(itemData.id))
        else if(music.length)radioToken=engine.request("radio",String(music[0].id))
    }
    function go(kind) {
        var source=entityType==="track"?itemData:music.length?music[0]:itemData
        var id=kind==="artist"?(Browse.artistID(itemData)||Browse.artistID(source)):Browse.albumID(source)
        var name=kind==="artist"?(itemData.artistName || itemData.artistLine || source.artistName || source.artistLine || "Artist"):(source.albumName || "Album")
        if(id){openRelated(kind,id,name,kind==="album"?source.artworkUrl || "":"");return}
        if((entityType!=="track"&&!readyTracks)||!source.id || navigationToken>=0)return
        pendingNavigation=kind;navigationToken=engine.request("trackLinks",String(source.id))
    }
    function openRelated(kind,id,name,artwork) {
        pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:kind,titleText:name,argument:String(id),detailItem:{id:String(id),name:name,artworkUrl:artwork || ""}})
    }
    function askRemove() {
        var selected=[];for(var i=0;i<music.length;i++)if(engine.isSaved(String(music[i].id)))selected.push(music[i]);
        if(selected.length)pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"removeDownloads",selection:selected})
    }
    function perform(action) {
        if(action==="play")play(false)
        else if(action==="shuffle")play(true)
        else if(action==="next") {
            if(sourceQueueRow>=0)engine.moveQueueItemNext(sourceQueueRow,track)
            else engine.enqueue(music,true,offlineSource)
        }
        else if(action==="queue")engine.enqueue(music,false,offlineSource)
        else if(action==="radio")startMix()
        else if(action==="like")engine.setFavorite(entityType,String(itemData.id),true)
        else if(action==="unlike")engine.setFavorite(entityType,String(itemData.id),false)
        else if(action==="download")engine.saveOffline(Browse.downloadSelection(music,entityType,itemData))
        else if(action==="removeDownload")askRemove()
        else if(action==="playlist")pageStack.push(Qt.resolvedUrl("PlaylistPicker.qml"),{selection:music})
        else if(action==="removePlaylist")engine.editPlaylistTracks("remove",playlistId,"",music)
        else if(action==="create")pageStack.push(Qt.resolvedUrl("PlaylistEdit.qml"),{action:"create",selection:music})
        else if(action==="pin")engine.togglePin(entityType,itemData)
        else if(action==="share")engine.shareLink(entityType,String(itemData.id))
        else if(action==="artist"||action==="album")go(action)
    }
    function menuItems() {
        var result=[];
        if(musical||entityType==="episode")result.push({a:"play",t:"Play",g:"icon-m-play",ok:engine.ready&&(readyTracks||entityType==="episode")});
        if(musical&&entityType!=="artist") {
            var canPlayNext=engine.ready&&readyTracks&&(sourceQueueRow<0||
                (!engine.casting&&sourceQueueRow!==engine.queueIndex&&sourceQueueRow!==engine.queueIndex+1))
            result.push({a:"next",t:sourceQueueRow>=0?"Move to play next":"Play next",g:"icon-m-next",ok:canPlayNext});
            result.push({a:"queue",t:"Add to queue",g:"icon-m-media-playlists",ok:engine.ready&&readyTracks});
        }
        if(entityType==="track"||entityType==="album"||entityType==="artist")result.push({a:"radio",t:"Start radio / mix",g:"icon-m-media-radio",ok:engine.connected&&radioToken<0&&(readyTracks||entityType==="artist")});
        if(collection||entityType==="selection")result.push({a:"shuffle",t:"Shuffle play",g:"icon-m-shuffle",ok:engine.ready&&readyTracks});
        if(canFavorite) {
            if(favorite!==1)result.push({a:"like",t:"Add to favourites",g:"icon-m-outline-like",ok:engine.canStageChanges&&!engine.busy});
            if(favorite!==0)result.push({a:"unlike",t:"Remove from favourites",g:"icon-m-like",ok:engine.canStageChanges&&!engine.busy});
        }
        if(canDownload) {
            if(!saved||entityType==="playlist")result.push({a:"download",t:engine.downloading?"Add to download queue":"Download for offline listening",g:"icon-m-transfer",ok:engine.connected&&engine.premium});
            if(anySaved)result.push({a:"removeDownload",t:"Remove download",g:"icon-m-delete",ok:engine.ready&&!engine.downloading});
        }
        if(musical&&entityType!=="artist") {
            result.push({a:"playlist",t:"Add to playlist",g:"icon-m-media-playlists",ok:engine.canStageChanges&&readyTracks});
            if(playlistId.length>0&&(entityType==="track"||entityType==="selection"))result.push({a:"removePlaylist",t:"Remove from this playlist",g:"icon-m-delete",ok:engine.canStageChanges&&readyTracks&&!engine.busy});
            result.push({a:"create",t:"Create playlist",g:"icon-m-add",ok:engine.canStageChanges&&readyTracks&&!engine.busy});
        }
        if(collection&&itemData.id){var pn=engine.pinned.length;result.push({a:"pin",t:engine.isPinned(entityType,String(itemData.id))?"Unpin from Home":"Pin to Home",g:"icon-m-add",ok:engine.connected})}
        if(entityType!=="selection"&&itemData.id)result.push({a:"share",t:"Share Deezer link",g:"icon-m-share",ok:true});
        if(entityType==="track"||entityType==="album")result.push({a:"artist",t:"Go to artist",g:"icon-m-media-artists",ok:engine.connected&&navigationToken<0&&(entityType==="track"||readyTracks||!!Browse.artistID(itemData))});
        if(entityType==="track")result.push({a:"album",t:"Go to album",g:"icon-m-media-albums",ok:engine.connected&&navigationToken<0});
        return result;
    }
    Component.onCompleted: load()
    Timer { id: noticeTimer; interval: 6500; onTriggered: page.notice="" }
    Connections { target: engine
        onMessageChanged: if(page.status===PageStatus.Active&&engine.message.length){page.notice=engine.message;noticeTimer.restart()}
        onResponse: {
            if(token===page.collectionToken) {
                page.collectionToken=-1;page.errorText=result.error || "";
                if(!page.errorText)page.music=Browse.valid(result.tracks || result.top || result.items || [])
            } else if(token===page.navigationToken) {
                page.navigationToken=-1;var k=page.pendingNavigation;var id=k==="artist"?result.artistId:result.albumId;
                if(result.error||!id){page.errorText="Could not find the related "+k;return}
                page.openRelated(k,id,k==="artist"?result.artistName || "Artist":result.albumName || "Album",k==="album"?result.artworkUrl || "":"")
            } else if(token===page.radioToken) {
                page.radioToken=-1;var songs=Browse.valid(result.tracks||result.items||[]);
                if(result.error||!songs.length){page.errorText="Could not start radio; retry when connected";return}
                engine.playList(songs,0,false);pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"))
            }
        }
    }
    MiniPlayer { id: mini; width: parent.width; anchors.bottom: parent.bottom; onOpenPlayer: pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")) }
    SilicaFlickable {
        anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mini.top; clip: true; contentHeight: col.height+Theme.paddingLarge
        MusicMenu { onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml")) }
        Column {
            id: col; width: parent.width; spacing: Theme.paddingSmall
            PageHeader { title: I18n.t(engine.uiLanguage,page.linkedSong?"Song":"Actions") }
            Row {
                x: Theme.horizontalPageMargin; width: parent.width-2*x; spacing: Theme.paddingMedium
                Artwork { id: cover; width: Theme.itemSizeLarge*1.2; height: width; artworkUrl: page.itemData.artworkUrl || ""; placeholderIcon: page.entityType==="artist"?"icon-m-media-artists":page.entityType==="album"?"icon-m-media-albums":"icon-m-music" }
                Column { width: parent.width-parent.spacing-cover.width; anchors.verticalCenter: parent.verticalCenter; spacing: Theme.paddingSmall
                    Label { width: parent.width; text: Browse.title(page.itemData); textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; font.pixelSize: Theme.fontSizeLarge }
                    Label { width: parent.width; text: page.entityType==="selection"?page.music.length+" songs":Browse.subtitle(page.itemData,page.entityType); textFormat: Text.PlainText; truncationMode: TruncationMode.Fade; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall }
                }
            }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: page.collectionToken>=0||page.radioToken>=0||page.navigationToken>=0; visible: running; size: BusyIndicatorSize.Medium }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.errorText.length>0; wrapMode: Text.Wrap; text: page.errorText; color: Theme.highlightColor }
            Button { anchors.horizontalCenter: parent.horizontalCenter; text: I18n.t(engine.uiLanguage,"Retry collection"); visible: page.collection&&!page.music.length&&page.collectionToken<0&&page.errorText.length>0; onClicked: page.load() }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.notice.length>0; wrapMode: Text.Wrap; text: page.notice; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
            SectionHeader { text: I18n.t(engine.uiLanguage,"Music and library") }
            Repeater {
                model: page.menuItems()
                ActionRow { width: col.width; title:I18n.t(engine.uiLanguage,modelData.t); glyph:modelData.g; navigate:false; enabled:modelData.ok; onClicked:page.perform(modelData.a) }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: engine.downloading; wrapMode: Text.Wrap; text: engine.downloadStatus; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
        }
        VerticalScrollDecorator {}
    }
}

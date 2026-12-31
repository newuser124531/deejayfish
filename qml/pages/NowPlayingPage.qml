// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property string notice: ""
    Timer { id: noticeTimer; interval: 6500; onTriggered: page.notice="" }
    Connections { target: engine; onMessageChanged: if(page.status===PageStatus.Active&&engine.message.length){page.notice=engine.message;noticeTimer.restart()} }
    property bool hasTrack: !!engine.current.id
    property bool music: hasTrack&&!engine.current.isEpisode&&!engine.liveRadio
    property bool canLyrics: engine.connected&&music
    property int favorite: {var rev=engine.libraryRevision;var n=engine.favoriteRadios.length;return engine.liveRadio?(engine.radioSaved(String(engine.current.stationId))?1:0):music?engine.favoriteState("track",String(engine.current.id)):-1}
    property bool saved: {var n=engine.offlineCount;return music&&engine.isSaved(String(engine.current.id))}
    property color accent: engine.purpleAccent?"#c5a0ff":Theme.highlightColor
    property int linkToken: -1
    property string linkType: ""
    property string linkTrack: ""
    function lyrics(){if(canLyrics)pageStack.push(Qt.resolvedUrl("LyricsPage.qml"),{trackId:String(engine.current.id)})}
    function more(){if(engine.liveRadio){pageStack.push(Qt.resolvedUrl("RadioPage.qml"));return}if(hasTrack)pageStack.push(Qt.resolvedUrl("TrackActions.qml"),{track:engine.current,entityType:music?"track":"episode",offlineSource:engine.offlineMode})}
    function favoriteToggle(){if(favorite<0){engine.refreshFavorites("track");return}engine.setFavorite("track",String(engine.current.id),favorite===0)}
    function downloadToggle(){if(saved)pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"removeDownloads",selection:[engine.current]});else engine.saveOffline([engine.current])}
    function openLinked(kind,id,name,art) {
        pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:kind,argument:String(id),titleText:name|| (kind==="album"?"Album":"Artist"),detailItem:{id:String(id),name:name||"",artworkUrl:art||"",artistLine:kind==="album"?engine.current.artistLine||"":"",artistId:kind==="album"?Browse.artistID(engine.current):""}})
    }
    function link(kind){
        if(!music||!engine.connected)return;
        var t=engine.current,id=kind==="artist"?Browse.artistID(t):Browse.albumID(t);
        if(id){openLinked(kind,id,kind==="artist"?t.artistLine:t.albumName,kind==="album"?t.artworkUrl:"");return}
        if(linkToken<0){linkType=kind;linkTrack=String(t.id);linkToken=engine.request("trackLinks",linkTrack)}
    }
    function artist(){link("artist")}
    function album(){link("album")}
    Component.onCompleted: if(music)engine.refreshFavorites("track")
    Connections { target:engine
        onCurrentChanged: if(page.music)engine.refreshFavorites("track")
        onResponse: if(token===page.linkToken){page.linkToken=-1;if(page.status!==PageStatus.Active||page.linkTrack!==String(engine.current.id))return;var id=page.linkType==="artist"?result.artistId:result.albumId;if(id)page.openLinked(page.linkType,id,page.linkType==="artist"?result.artistName:result.albumName,result.artworkUrl)}
    }
    SilicaFlickable {
        anchors.fill: parent; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; clip: true; contentHeight: Math.max(height,col.height+Theme.paddingLarge)
        MusicMenu { playerPage: true; canRefresh: page.music && engine.connected; onRefreshRequested: engine.refreshFavorites("track"); onActionsRequested: {if(page.hasTrack)page.more();else pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"))} }
        Column {
            id: col; width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale
            Item { width: parent.width; height: Theme.itemSizeMedium
                BackgroundItem { id: back; x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; width: Theme.itemSizeSmall; height: width; onClicked: pageStack.pop()
                    Label { anchors.centerIn: parent; text: "⌄"; font.pixelSize: Theme.fontSizeExtraLarge*engine.uiTextScale; color: Theme.primaryColor }
                }
                Item { id: rightSpace; width: back.width; height: back.height; anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin }
                Column { anchors.left: back.right; anchors.right: rightSpace.left; anchors.verticalCenter: parent.verticalCenter; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                    Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: I18n.t(engine.uiLanguage,engine.casting?"Casting":engine.liveRadio?"Live radio":engine.offlineMode?"Offline":engine.current.albumName?"Album":"Now Playing").toUpperCase(); font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: Theme.secondaryColor; truncationMode: TruncationMode.Fade }
                    BackgroundItem { width: parent.width; height: albumLabel.implicitHeight+Theme.paddingSmall; enabled: page.music&&engine.connected&&!!engine.current.albumName; onClicked: page.album()
                        Label { id: albumLabel; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: (engine.current.albumName || (engine.liveRadio?engine.current.name:engine.playbackStatus))+(parent.enabled?"  ›":""); font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; truncationMode: TruncationMode.Fade }
                    }
                }
            }
            Artwork { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(parent.width-2*Theme.horizontalPageMargin,page.height*0.43); height: width; retryOnReconnect: true; artworkUrl: engine.current.artworkUrl || ""; networkAllowed: engine.connected }
            Item { width: 1; height: Theme.paddingSmall }
            Item { x: Theme.horizontalPageMargin; width: parent.width-2*x; height: Math.max(titleColumn.height,moreButton.height)
                OverflowButton { id: moreButton; prominent: true; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; enabled: page.hasTrack; onClicked: page.more() }
                IconButton { id: downloaded; anchors.right: moreButton.left; anchors.verticalCenter: parent.verticalCenter; width: Theme.itemSizeSmall; height: width; visible: page.music; enabled: page.music&&engine.premium&&(page.saved?!engine.downloading:engine.connected); icon.source: "image://theme/"+(page.saved?"icon-m-acknowledge":"icon-m-transfer")+"?"+(page.saved?page.accent:Theme.primaryColor); onClicked: page.downloadToggle() }
                IconButton { id: heart; anchors.right: page.music?downloaded.left:moreButton.left; anchors.verticalCenter: parent.verticalCenter; width: Theme.itemSizeSmall; height: width; visible: page.music||engine.liveRadio; enabled: (page.music&&engine.canStageChanges&&!engine.busy)||engine.liveRadio; icon.source: "image://theme/"+(page.favorite===1?"icon-m-like":"icon-m-outline-like")+"?"+(page.favorite===1?page.accent:Theme.primaryColor); onClicked: {if(engine.liveRadio)engine.toggleRadioFavorite({id:engine.current.stationId,name:engine.current.name,artworkUrl:engine.current.artworkUrl});else page.favoriteToggle()} }
                Column { id: titleColumn; anchors.left: parent.left; anchors.right: page.music?heart.left:engine.liveRadio?heart.left:moreButton.left; anchors.rightMargin: Theme.paddingSmall; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                    Label { width: parent.width; text: engine.current.name || I18n.t(engine.uiLanguage,"Nothing playing"); font.pixelSize: Theme.fontSizeLarge*engine.uiTextScale; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                    BackgroundItem { width: parent.width; height: artistText.implicitHeight+Theme.paddingSmall; enabled: page.music&&engine.connected; onClicked: page.artist()
                        Label { id: artistText; width: parent.width; text: (engine.current.artistLine||"")+(page.music?"  ›":""); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeMedium*engine.uiTextScale; truncationMode: TruncationMode.Fade }
                    }
                }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: engine.liveRadio?I18n.t(engine.uiLanguage,"Live radio"):(engine.preview?I18n.t(engine.uiLanguage,"Preview"):(engine.format.indexOf("FLAC")===0?I18n.t(engine.uiLanguage,"Lossless FLAC"):""))+(page.saved?((engine.preview||engine.format.indexOf("FLAC")===0)?"  ·  ":"")+I18n.t(engine.uiLanguage,"Downloaded"):"")+(engine.offlineMode?(page.saved||engine.preview||engine.format.indexOf("FLAC")===0?"  ·  ":"")+I18n.t(engine.uiLanguage,"Offline"):""); visible: text.length>0; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
            Slider { id: seekBar; visible: !engine.liveRadio; width: parent.width; minimumValue: 0; maximumValue: Math.max(1,engine.duration); enabled: engine.ready&&engine.duration>0&&engine.playbackStatus!=="Buffering"
                Component.onCompleted: value=engine.position
                Connections { target: engine; onPositionChanged: if(!seekBar.pressed)seekBar.value=engine.position }
                onReleased: engine.seek(sliderValue)
            }
            Row { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: !engine.liveRadio
                Label { width: parent.width/2; text: engine.timeLabel(seekBar.pressed?seekBar.sliderValue:engine.position); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
                Label { width: parent.width/2; horizontalAlignment: Text.AlignRight; text: engine.timeLabel(engine.duration); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
            }
            Row { x: Theme.horizontalPageMargin; width: parent.width-2*x; height: Theme.itemSizeLarge*1.15
                IconButton { width: parent.width/5; height: parent.height; enabled: engine.ready&&!engine.offlineMode&&!engine.liveRadio&&!engine.casting; icon.source: "image://theme/icon-m-shuffle?"+(engine.shuffle?page.accent:Theme.primaryColor); onClicked: engine.setShuffle(!engine.shuffle) }
                IconButton { width: parent.width/5; height: parent.height; enabled: page.hasTrack&&!engine.liveRadio&&!engine.castBusy; icon.source: "image://theme/icon-m-previous"; onClicked: engine.previous() }
                BackgroundItem { id: primary; width: parent.width/5; height: parent.height; enabled: page.hasTrack; onClicked: engine.togglePause()
                    Rectangle { anchors.centerIn: parent; width: Math.min(parent.width-Theme.paddingSmall,Theme.itemSizeLarge); height: width; radius: width/2; color: page.accent; opacity: primary.enabled?(primary.highlighted?0.75:1):0.35 }
                    Image { anchors.centerIn: parent; width: Theme.iconSizeLarge; height: width; source: (engine.playbackStatus==="Playing"?"image://theme/icon-l-pause":"image://theme/icon-l-play")+"?"+(engine.purpleAccent?"#211533":(Theme.colorScheme===Theme.LightOnDark?Theme.darkPrimaryColor:Theme.lightPrimaryColor)); fillMode: Image.PreserveAspectFit }
                }
                IconButton { width: parent.width/5; height: parent.height; enabled: page.hasTrack&&!engine.liveRadio&&!engine.castBusy; icon.source: "image://theme/icon-m-next"; onClicked: engine.next() }
                IconButton { width: parent.width/5; height: parent.height; enabled: page.hasTrack&&!engine.liveRadio; icon.source: (engine.repeat===2?"image://theme/icon-m-repeat-single":"image://theme/icon-m-repeat")+"?"+(engine.repeat>0?page.accent:Theme.primaryColor); onClicked: engine.setRepeat((engine.repeat+1)%3) }
            }
            Rectangle { x: Theme.horizontalPageMargin; width: parent.width-2*x; height: 1; color: Theme.secondaryColor; opacity: 0.25 }
            Row { x: Theme.horizontalPageMargin; width: parent.width-2*x
                MusicAction { width: parent.width/4; label: I18n.t(engine.uiLanguage,"Playlist"); glyph: "icon-m-media-playlists"; enabled: page.music&&engine.canStageChanges; onClicked: pageStack.push(Qt.resolvedUrl("PlaylistPicker.qml"),{selection:[engine.current]}) }
                MusicAction { width: parent.width/4; label: I18n.t(engine.uiLanguage,"Lyrics"); glyph: "icon-m-mic"; enabled: page.canLyrics; onClicked: page.lyrics() }
                MusicAction { width: parent.width/4; label: I18n.t(engine.uiLanguage,"Queue"); glyph: "icon-m-media"; enabled: page.hasTrack&&!engine.liveRadio; onClicked: pageStack.push(Qt.resolvedUrl("QueuePage.qml")) }
                MusicAction { width: parent.width/4; label: I18n.t(engine.uiLanguage,"Share link"); glyph: "icon-m-share"; enabled: page.hasTrack; onClicked: engine.shareLink(engine.liveRadio?"radio":page.music?"track":"episode",String(engine.liveRadio?engine.current.stationId:engine.current.id)) }
            }
            ActionRow { title: I18n.t(engine.uiLanguage,engine.casting?"Cast controls":"Casting"); glyph: "icon-m-service-devices"; visible: engine.castEnabled; onClicked: pageStack.push(Qt.resolvedUrl("CastPage.qml")) }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.notice; wrapMode: Text.Wrap; visible: page.notice.length>0; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
        }
        VerticalScrollDecorator {}
    }
}

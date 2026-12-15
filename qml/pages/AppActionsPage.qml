// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
DeejayPage {
    id: page
    property string collectionKind: ""
    property string collectionId: ""
    property string collectionTitle: ""
    property var selection: []
    property var entity: ({})
    property bool offlineSource: false
    MiniPlayer { id: mini; width: parent.width; anchors.bottom: parent.bottom; onOpenPlayer: pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")) }
    SilicaFlickable {
        anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mini.top; contentHeight: col.height+Theme.paddingLarge; clip: true
        Column {
            id: col; width: parent.width; spacing: Theme.paddingSmall
            PageHeader { title: I18n.t(engine.uiLanguage,"Actions"); description: page.collectionTitle }
            SectionHeader { text: "Collection"; visible: page.selection.length>0||page.collectionKind==="artist"||page.collectionKind==="playlist"||page.collectionKind==="playlists" }
            ActionRow { width:parent.width; visible:page.selection.length>0||(page.collectionKind==="artist"&&!!page.entity.id); title:I18n.t(engine.uiLanguage,"Collection actions"); glyph:"icon-m-media-playlists"; onClicked:pageStack.push(Qt.resolvedUrl("TrackActions.qml"),{entityType:page.collectionKind==="album"||page.collectionKind==="playlist"||page.collectionKind==="artist"?page.collectionKind:"selection",entity:page.entity,selection:page.selection,playlistId:page.collectionKind==="playlist"?page.collectionId:"",offlineSource:page.offlineSource}) }
            ActionRow { width:parent.width; visible:engine.canStageChanges&&page.collectionKind==="playlists"; title:I18n.t(engine.uiLanguage,"Create playlist"); glyph:"icon-m-add"; onClicked:pageStack.push(Qt.resolvedUrl("PlaylistEdit.qml"),{action:"create"}) }
            ActionRow { width:parent.width; visible:engine.connected&&page.collectionKind==="playlist"; title:I18n.t(engine.uiLanguage,"Edit details and track order"); glyph:"icon-m-media-playlists"; onClicked:pageStack.push(Qt.resolvedUrl("PlaylistManagerPage.qml"),{playlistId:page.collectionId}) }
            ActionRow { width:parent.width; visible:engine.connected&&page.collectionKind==="playlist"; title:I18n.t(engine.uiLanguage,"Rename playlist"); onClicked:pageStack.push(Qt.resolvedUrl("PlaylistEdit.qml"),{action:"rename",playlistId:page.collectionId}) }
            ActionRow { width:parent.width; visible:engine.connected&&page.collectionKind==="playlist"; title:I18n.t(engine.uiLanguage,"Delete playlist"); glyph:"icon-m-delete"; onClicked:pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"deletePlaylist",playlistId:page.collectionId}) }
            SectionHeader { text: I18n.t(engine.uiLanguage,"Playback") }
            ActionRow { width:parent.width; visible:page.collectionKind==="queue"; title:I18n.t(engine.uiLanguage,"Clear queue"); glyph:"icon-m-delete"; enabled:engine.ready&&!engine.casting&&!engine.liveRadio&&!engine.current.isEpisode&&!engine.busy&&engine.queueIndex>=0; onClicked:pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"clearQueue"}) }
            ActionRow { width:parent.width; title:I18n.t(engine.uiLanguage,"Sleep timer");glyph:"icon-m-timer"; onClicked:pageStack.push(Qt.resolvedUrl("SleepPage.qml")) }
            ActionRow { width:parent.width; visible:!!engine.current.id; title:I18n.t(engine.uiLanguage,"Stop playback"); navigate:false; onClicked:{engine.stop();pageStack.pop()} }
            ActionRow { width:parent.width; title:I18n.t(engine.uiLanguage,"Cast to a receiver");glyph:"icon-m-service-devices"; onClicked:pageStack.push(Qt.resolvedUrl("CastPage.qml")) }
            SectionHeader { text: "Application" }
            ActionRow { width:parent.width; visible:engine.localDataUnlocked; title:I18n.t(engine.uiLanguage,"Pending library changes")+" ("+engine.pendingChanges.length+")"; onClicked:pageStack.push(Qt.resolvedUrl("PendingChangesPage.qml")) }
            ActionRow { width:parent.width; title:I18n.t(engine.uiLanguage,"Settings");glyph:"icon-m-setting"; onClicked:pageStack.push(Qt.resolvedUrl("SettingsPage.qml")) }
            ActionRow { width:parent.width; title:I18n.t(engine.uiLanguage,"Back"); navigate:false; onClicked:pageStack.pop() }
        }
        VerticalScrollDecorator {}
    }
}

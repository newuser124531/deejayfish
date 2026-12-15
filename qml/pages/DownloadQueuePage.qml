// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
DeejayPage {
    id: page
    property var items: engine.downloadQueue
    property string notice: ""
    function quality(q) { return I18n.t(engine.uiLanguage,q===0?"Standard":q===1?"High quality":q===2?"Lossless FLAC":"Default quality") }
    function cancelAll() { pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"cancelDownloads"}) }
    Timer { id: noticeTimer; interval: 6000; onTriggered: page.notice="" }
    Connections { target: engine; onMessageChanged: if(page.status===PageStatus.Active&&engine.message.length){page.notice=engine.message;noticeTimer.restart()} }
    MiniPlayer { id: mini; width: parent.width; anchors.bottom: parent.bottom; onOpenPlayer: pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")) }
    SilicaListView {
        id: list
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mini.top
        anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0
        clip: true
        model: page.items
        header: Column {
            width: list.width; spacing: Theme.paddingMedium*engine.uiDensityScale
            PageHeader { title: I18n.t(engine.uiLanguage,"Download queue") }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: I18n.t(engine.uiLanguage,"Download queue")+" · "+page.items.length+(engine.downloadEstimate.length?" · "+engine.downloadEstimate:""); color: Theme.secondaryColor; wrapMode: Text.Wrap }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: engine.downloadStatus; visible: page.items.length>0 && engine.downloadStatus.length>0; color: Theme.highlightColor; wrapMode: Text.Wrap }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.notice; visible: page.notice.length>0; color: Theme.highlightColor; wrapMode: Text.Wrap }
            Row {
                x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.items.length>0; spacing: Theme.paddingSmall*engine.uiDensityScale
                ActionRow { width: (parent.width-parent.spacing)/2; inset: Theme.paddingSmall; title: I18n.t(engine.uiLanguage,engine.downloadPaused?"Resume all":"Pause all"); glyph: engine.downloadPaused?"icon-m-play":"icon-m-pause"; navigate: false; onClicked: {if(engine.downloadPaused)engine.resumeDownloads();else engine.pauseDownloads()} }
                ActionRow { width: (parent.width-parent.spacing)/2; inset: Theme.paddingSmall; title: I18n.t(engine.uiLanguage,"Cancel all"); glyph: "icon-m-delete"; navigate: false; destructive: true; onClicked: page.cancelAll() }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; color: Theme.secondaryColor; text: page.items.length?"Tap a track for actions. Failed tracks are skipped; tap to retry.":I18n.t(engine.uiLanguage,"No pending downloads") }
        }
        delegate: ListItem {
            id: row
            property var entry: modelData
            property string trackId: String(entry.id)
            property bool activeTrack: !!entry.active
            property bool pausedTrack: !!entry.downloadPaused
            property bool failedTrack: !!entry.downloadFailed
            contentHeight: Math.max(Theme.itemSizeSmall,(Theme.itemSizeMedium+Theme.paddingMedium)*engine.uiDensityScale,downloadWords.implicitHeight+2*Theme.paddingSmall)
            onClicked: row.openMenu()
            menu: ContextMenu {
                MenuItem { text: I18n.t(engine.uiLanguage,row.failedTrack?"Retry song":row.pausedTrack?"Resume song":"Pause song"); onClicked: engine.setDownloadItemPaused(row.trackId,!row.pausedTrack) }
                MenuItem { text: I18n.t(engine.uiLanguage,"Move up"); enabled: !row.activeTrack&&index>0&&index<page.items.length&&!page.items[index-1].active; onClicked: engine.moveDownload(row.trackId,-1) }
                MenuItem { text: I18n.t(engine.uiLanguage,"Move down"); enabled: !row.activeTrack&&index>=0&&index<page.items.length-1&&!page.items[index+1].active; onClicked: engine.moveDownload(row.trackId,1) }
                MenuItem { text: I18n.t(engine.uiLanguage,"Cancel song"); onClicked: engine.cancelDownloadItem(row.trackId) }
            }
            Column {
                id: downloadWords
                x: Theme.horizontalPageMargin; width: parent.width-2*x; anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; truncationMode: TruncationMode.Fade; text: row.entry.name||I18n.t(engine.uiLanguage,"Song"); font.pixelSize: Theme.fontSizeMedium*engine.uiTextScale; color: row.activeTrack?Theme.highlightColor:Theme.primaryColor }
                Label { width: parent.width; truncationMode: TruncationMode.Fade; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; color: Theme.secondaryColor; text: (row.entry.artistLine||row.entry.artistName||"")+(row.entry.albumName?" · "+row.entry.albumName:"") }
                Label { width: parent.width; truncationMode: TruncationMode.Fade; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: row.failedTrack?Theme.errorColor:row.activeTrack?Theme.highlightColor:Theme.secondaryColor; text: I18n.t(engine.uiLanguage,row.failedTrack?"Failed - tap to retry":row.pausedTrack?"Paused":row.activeTrack?"Downloading":engine.downloadPaused?"Queue paused":"Queued")+" · "+page.quality(Number(row.entry.requestedQuality)) }
            }
        }
        VerticalScrollDecorator {}
    }
}

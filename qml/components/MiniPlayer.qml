// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
Item {
    id: mini
    signal openPlayer()
    z: 20
    clip: true
    visible: !!engine.current.id
    height: visible ? Math.max(Theme.itemSizeSmall,(Theme.itemSizeMedium+Theme.paddingSmall)*engine.uiDensityScale,miniWords.implicitHeight+2*Theme.paddingSmall,art.height+2*Theme.paddingSmall) : 0
    readonly property color accent: engine.purpleAccent ? "#c5a0ff" : Theme.highlightColor
    readonly property color baseTone: Theme.colorScheme === Theme.LightOnDark ? Theme.darkPrimaryColor : Theme.lightPrimaryColor
    // Opaque surface keeps transport labels legible over artwork, in both ambience schemes.
    readonly property color surfaceTone: Qt.rgba(baseTone.r*0.92+Theme.highlightColor.r*0.08,baseTone.g*0.92+Theme.highlightColor.g*0.08,baseTone.b*0.92+Theme.highlightColor.b*0.08,1)
    Rectangle { anchors.fill: parent; color: mini.surfaceTone }
    Rectangle { anchors.top: parent.top; width: parent.width; height: Math.max(1,Theme.pixelRatio); color: Theme.rgba(Theme.primaryColor,0.15) }
    Rectangle { anchors.top: parent.top; width: parent.width*Math.max(0,Math.min(1,engine.position/Math.max(1,engine.duration))); height: Math.max(2,Theme.pixelRatio*2); color: mini.accent }
    BackgroundItem {
        anchors.left: parent.left; anchors.right: previous.left; height: parent.height
        onClicked: mini.openPlayer()
        Artwork { id: art; x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; width: Theme.itemSizeSmall; height: width; retryOnReconnect: true; artworkUrl: engine.current.artworkUrl || ""; networkAllowed: engine.connected }
        Column {
            id: miniWords
            anchors.left: art.right; anchors.leftMargin: Theme.paddingSmall; anchors.right: parent.right; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; spacing: Theme.paddingSmall*engine.uiDensityScale/2
            Label { width: parent.width; text: engine.current.name || "Now playing"; color: Theme.primaryColor; truncationMode: TruncationMode.Fade; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
            Label { width: parent.width; text: engine.current.artistLine || (engine.playbackStatus==="Playing"?"":engine.playbackStatus); truncationMode: TruncationMode.Fade; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
        }
    }
    property int favourite: {var rev=engine.libraryRevision;var n=engine.favoriteRadios.length;return engine.liveRadio?(engine.radioSaved(String(engine.current.stationId))?1:0):engine.favoriteState("track",String(engine.current.id))}
    property real controlSize: Math.min(Theme.itemSizeSmall,width*0.12)
    IconButton { id: previous; anchors.right: play.left; anchors.verticalCenter: parent.verticalCenter; width: mini.controlSize; height: width; enabled: engine.ready&&!engine.liveRadio&&engine.queue.length>0; icon.source: "image://theme/icon-m-previous?"+Theme.primaryColor; onClicked: engine.previous() }
    IconButton { id: play; anchors.right: next.left; anchors.verticalCenter: parent.verticalCenter; width: mini.controlSize; height: width; enabled: engine.ready; icon.source: (engine.playbackStatus==="Playing" ? "image://theme/icon-m-pause" : "image://theme/icon-m-play")+"?"+Theme.primaryColor; onClicked: engine.togglePause() }
    IconButton { id: next; anchors.right: likeButton.left; anchors.verticalCenter: parent.verticalCenter; width: mini.controlSize; height: width; enabled: engine.ready && !engine.liveRadio && engine.queue.length>0; icon.source: "image://theme/icon-m-next?"+Theme.primaryColor; onClicked: engine.next() }
    IconButton { id: likeButton; anchors.right: parent.right; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; width: mini.controlSize; height: width; enabled: (engine.canStageChanges||engine.liveRadio)&&!engine.busy&&!engine.current.isEpisode; icon.source: "image://theme/"+(mini.favourite===1?"icon-m-like":"icon-m-outline-like")+"?"+(mini.favourite===1?mini.accent:Theme.primaryColor); onClicked: engine.toggleCurrentFavourite() }
}

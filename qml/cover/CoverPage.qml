// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
CoverBackground {
    Column {
        anchors.top: parent.top; anchors.topMargin: Theme.paddingMedium; anchors.horizontalCenter: parent.horizontalCenter; width: parent.width-2*Theme.paddingMedium; spacing: Theme.paddingSmall
        Artwork { visible: !!engine.current.id; anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(parent.width*0.65,parent.parent.height*0.33); height: width; retryOnReconnect: true; artworkUrl: engine.current.artworkUrl || "" }
        Image { visible: !engine.current.id; anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(parent.width*0.65,parent.parent.height*0.33); height: width; source: Qt.resolvedUrl("../assets/deejayfish.png"); fillMode: Image.PreserveAspectFit }
        Label {
            width: parent.width
            text: engine.current.name || appDisplayName
            wrapMode: engine.current.name ? Text.NoWrap : Text.WordWrap
            maximumLineCount: engine.current.name ? 1 : 2
            truncationMode: TruncationMode.Fade
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: Theme.fontSizeSmall
        }
        Label { width: parent.width; text: engine.current.artistLine || I18n.t(engine.uiLanguage,engine.offlineMode?"Offline":"Music"); truncationMode: TruncationMode.Fade; font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor; horizontalAlignment: Text.AlignHCenter }
        Item { width: parent.width; height: Theme.paddingSmall; visible: !!engine.current.id
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 2; color: Theme.secondaryColor; opacity: 0.35 }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width*Math.max(0,Math.min(1,engine.position/Math.max(1,engine.duration))); height: 2; color: Theme.highlightColor }
        }
    }
    CoverActionList {
        enabled: engine.ready
        CoverAction { iconSource: engine.playbackStatus==="Playing"?"image://theme/icon-cover-pause":"image://theme/icon-cover-play"; onTriggered: engine.togglePause() }
        CoverAction { iconSource: "image://theme/icon-cover-next-song"; onTriggered: engine.next() }
    }
}

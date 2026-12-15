// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import OpenDeezer.Diagnostics 1.0
DeejayPage {
    DiagnosticPlayer { id: diagnostic }
    onStatusChanged: if (status===PageStatus.Deactivating) diagnostic.stop()
    SilicaFlickable {
        anchors.fill: parent; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; contentHeight: col.height
        Column { id: col; width: parent.width; spacing: Theme.paddingMedium
            PageHeader { title: I18n.t(engine.uiLanguage,"Local audio test") }
            Button { anchors.horizontalCenter: parent.horizontalCenter; text: diagnostic.playing?"Pause sample":"Play sample"; onClicked: diagnostic.togglePlayback() }
            Button { anchors.horizontalCenter: parent.horizontalCenter; text: I18n.t(engine.uiLanguage,"Stop"); onClicked: diagnostic.stop() }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; text: diagnostic.playbackStatus + " " + diagnostic.audioError }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; text: diagnostic.storageStatus }
        }
    }
}

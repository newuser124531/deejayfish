// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
DeejayPage {
    SilicaFlickable {
        anchors.fill: parent; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; contentHeight: col.height
        Column {
            id: col; width: parent.width; spacing: Theme.paddingLarge
            PageHeader { title: I18n.t(engine.uiLanguage,"Deezer account") }
            Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Sign in on this phone"; enabled: !engine.connecting&&!engine.savedSession; onClicked: pageStack.push(Qt.resolvedUrl("NativeLoginPage.qml")) }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; text: "Other sign-in methods" }
            Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Import Mac sign-in"; enabled: !engine.connecting&&!engine.savedSession; onClicked: engine.importMacSession() }
            Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Open Deezer login"; onClicked: engine.openLoginWebsite() }
            TextField { id: session; width: parent.width; label: "Session token (ARL)"; placeholderText: label; echoMode: TextInput.Password; inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData }
            Button { anchors.horizontalCenter: parent.horizontalCenter; enabled: !engine.connecting && session.text.length > 0; text: I18n.t(engine.uiLanguage,"Sign in"); onClicked: { engine.login(session.text); session.text="" } }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: engine.connecting; visible: running }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; text: engine.message }
        }
    }
    onStatusChanged: if (status===PageStatus.Active && engine.connected) pageStack.pop()
    Connections { target: engine; onAccountChanged: if (engine.connected && status===PageStatus.Active) pageStack.pop() }
}

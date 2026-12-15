// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "./Locale.js" as I18n
import "BrowseModel.js" as Browse
PullDownMenu {
    id: menu
    property bool canRefresh: false
    property bool playerPage: false
    property bool queuePage: false
    property bool homePage: false
    signal refreshRequested()
    signal actionsRequested()
    MenuItem { text: I18n.t(engine.uiLanguage,"Open a Deezer link"); visible: menu.homePage; enabled: engine.connected; onClicked: pageStack.push(Qt.resolvedUrl("../pages/LinkPage.qml")) }
    MenuItem { text: I18n.t(engine.uiLanguage,"Refresh"); enabled: menu.canRefresh; onClicked: menu.refreshRequested() }
    MenuItem { text: I18n.t(engine.uiLanguage,"Queue"); enabled: !menu.queuePage; onClicked: pageStack.push(Qt.resolvedUrl("../pages/QueuePage.qml")) }
    MenuItem { text: I18n.t(engine.uiLanguage,"Now Playing"); enabled: !menu.playerPage && !!engine.current.id; onClicked: pageStack.push(Qt.resolvedUrl("../pages/NowPlayingPage.qml")) }
    MenuItem { text: I18n.t(engine.uiLanguage,"Home"); enabled: !menu.homePage; onClicked: Browse.goHome(pageStack) }
    MenuItem { text: I18n.t(engine.uiLanguage,"Actions"); onClicked: menu.actionsRequested() }
}

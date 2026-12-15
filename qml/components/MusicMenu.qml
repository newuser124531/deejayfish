// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "BrowseModel.js" as Browse
PullDownMenu {
    id: menu
    property bool canRefresh: false
    property bool playerPage: false
    property bool queuePage: false
    property bool homePage: false
    signal refreshRequested()
    signal actionsRequested()
    MenuItem { text: "Refresh"; enabled: menu.canRefresh; onClicked: menu.refreshRequested() }
    MenuItem { text: "Queue"; enabled: !menu.queuePage; onClicked: pageStack.push(Qt.resolvedUrl("../pages/QueuePage.qml")) }
    MenuItem { text: "Now Playing"; enabled: !menu.playerPage && !!engine.current.id; onClicked: pageStack.push(Qt.resolvedUrl("../pages/NowPlayingPage.qml")) }
    MenuItem { text: "Home"; enabled: !menu.homePage; onClicked: Browse.goHome(pageStack) }
    MenuItem { text: "Actions"; onClicked: menu.actionsRequested() }
}

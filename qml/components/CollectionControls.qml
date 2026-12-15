// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "./Locale.js" as I18n
// Native selector with explicit choices; page owns all ordering and layout state.
Row {
    id: controls
    property int sortMode: 0
    property bool playlistOrder: false
    property bool layoutAvailable: false
    property bool gridMode: false
    signal sortRequested(int mode)
    signal layoutRequested(bool grid)
    spacing: Theme.paddingSmall/2
    height: visible ? Math.max(sort.height,Theme.itemSizeSmall) : 0
    ComboBox {
        id: sort
        width: Math.max(0,controls.width-(controls.layoutAvailable ? 2*Theme.itemSizeSmall+2*controls.spacing : 0))
        anchors.verticalCenter: parent.verticalCenter
        label: I18n.t(engine.uiLanguage,"Sort")
        menu: ContextMenu {
            MenuItem { text: I18n.t(engine.uiLanguage,controls.playlistOrder ? "Playlist order" : "Recently added"); onClicked: controls.sortRequested(0) }
            MenuItem { text: I18n.t(engine.uiLanguage,controls.playlistOrder ? "Reverse order" : "Oldest added"); onClicked: controls.sortRequested(1) }
            MenuItem { text: I18n.t(engine.uiLanguage,"Name A–Z"); onClicked: controls.sortRequested(2) }
            MenuItem { text: I18n.t(engine.uiLanguage,"Name Z–A"); onClicked: controls.sortRequested(3) }
        }
    }
    // Keep both views synchronised when the other view changes the shared order.
    Binding { target: sort; property: "currentIndex"; value: controls.sortMode }
    LayoutChoice { anchors.verticalCenter: parent.verticalCenter; visible: controls.layoutAvailable; selected: !controls.gridMode; onClicked: if (!selected) controls.layoutRequested(false) }
    LayoutChoice { anchors.verticalCenter: parent.verticalCenter; visible: controls.layoutAvailable; grid: true; selected: controls.gridMode; onClicked: if (!selected) controls.layoutRequested(true) }
}

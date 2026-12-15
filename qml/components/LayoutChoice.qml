// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
BackgroundItem {
    id: choice
    property bool grid: false
    property bool selected: false
    readonly property color ink: selected || highlighted ? Theme.highlightColor : Theme.secondaryColor
    width: Theme.itemSizeSmall; height: Theme.itemSizeSmall
    Accessible.name: (grid ? "Grid view" : "List view") + (selected ? ", selected" : "")
    Accessible.role: Accessible.Button
    Rectangle {
        anchors.fill: parent; anchors.margins: Theme.paddingSmall/2; radius: Theme.paddingMedium
        color: Theme.highlightBackgroundColor; opacity: choice.highlighted ? 0.22 : choice.selected ? 0.12 : 0
    }
    Grid {
        anchors.centerIn: parent; visible: choice.grid; columns: 2; spacing: Theme.paddingSmall*engine.uiDensityScale/3
        Repeater { model: 4; Rectangle { width: Theme.iconSizeSmall*engine.uiIconScale/2.5; height: width; radius: Math.max(1,Theme.pixelRatio); color: choice.ink } }
    }
    Column {
        anchors.centerIn: parent; visible: !choice.grid; spacing: Theme.paddingSmall*engine.uiDensityScale/2
        Repeater { model: 3; Rectangle { width: Theme.iconSizeSmall*engine.uiIconScale; height: Math.max(2,Theme.pixelRatio*1.5); radius: height/2; color: choice.ink } }
    }
}

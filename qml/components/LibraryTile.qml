// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
BackgroundItem {
    id: tile
    property string title: ""
    property string subtitle: ""
    property string glyph: "icon-m-music"
    property bool featured: false
    property color accent: engine.purpleAccent ? "#c5a0ff" : Theme.highlightColor
    height: Math.max(Theme.itemSizeSmall*0.85,(Theme.itemSizeSmall+Theme.paddingMedium)*engine.uiDensityScale,tileWords.implicitHeight+2*Theme.paddingSmall*engine.uiDensityScale,badge.height+2*Theme.paddingSmall*engine.uiDensityScale)
    Rectangle { anchors.fill: parent; radius: Theme.paddingMedium; color: tile.featured&&engine.purpleAccent?"#7842b4":Theme.highlightBackgroundColor; opacity: tile.featured&&engine.purpleAccent?0.88:tile.featured?0.20:tile.highlighted?0.22:0.09 }
    Rectangle { id: badge; x: Theme.paddingMedium; anchors.verticalCenter: parent.verticalCenter; width: Theme.itemSizeSmall*0.72; height: width; radius: Theme.paddingSmall; color: tile.featured&&engine.purpleAccent?"#d3b5ff":tile.accent; opacity: tile.featured&&engine.purpleAccent?0.85:0.10 }
    Image { anchors.centerIn: badge; width: Math.min(Theme.iconSizeMedium*engine.uiIconScale,badge.width-Theme.paddingSmall); height: width; fillMode: Image.PreserveAspectFit; source: "image://theme/"+tile.glyph+"?"+(tile.featured&&engine.purpleAccent?"#302047":tile.featured?Theme.primaryColor:tile.accent) }
    Column {
        id: tileWords
        anchors.left: badge.right; anchors.leftMargin: Theme.paddingSmall; anchors.right: parent.right; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; spacing: Theme.paddingSmall*engine.uiDensityScale/2
        Label { width: parent.width; text: tile.title; textFormat: Text.PlainText; color: tile.featured&&engine.purpleAccent?"#ffffff":tile.highlighted?Theme.highlightColor:Theme.primaryColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
        Label { width: parent.width; text: tile.subtitle; textFormat: Text.PlainText; visible: text.length>0; color: tile.featured&&engine.purpleAccent?"#f2dfff":Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; truncationMode: TruncationMode.Fade }
    }
}

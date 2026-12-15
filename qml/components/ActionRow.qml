// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
// Shared flat action and navigation row. Existing actions retain their handlers.
BackgroundItem {
    id: action
    property string title: ""
    property string subtitle: ""
    property string glyph: ""
    property url customIcon: ""
    property bool navigate: true
    property bool active: false
    property bool destructive: false
    property real titleSize: Theme.fontSizeMedium*engine.uiTextScale
    property real inset: Theme.horizontalPageMargin
    readonly property color ink: highlighted || active ? Theme.highlightColor : destructive ? Theme.errorColor : Theme.primaryColor
    width: parent ? parent.width : 0
    height: visible ? Math.max(Theme.itemSizeSmall*0.85, Theme.itemSizeSmall*engine.uiDensityScale, words.height+2*Theme.paddingSmall*engine.uiDensityScale, actionIcon.visible ? actionIcon.height+2*Theme.paddingSmall*engine.uiDensityScale : 0) : 0
    Accessible.name: title + (subtitle.length ? ", " + subtitle : "")
    Accessible.role: Accessible.Button
    Rectangle {
        anchors.fill: parent; anchors.leftMargin: action.inset/2; anchors.rightMargin: action.inset/2
        anchors.topMargin: Theme.paddingSmall/4; anchors.bottomMargin: Theme.paddingSmall/4
        radius: Theme.paddingMedium; color: Theme.highlightBackgroundColor
        opacity: action.highlighted ? 0.16 : action.active ? 0.07 : 0
    }
    Image {
        id: actionIcon; x: action.inset; anchors.verticalCenter: parent.verticalCenter
        width: visible ? Theme.iconSizeMedium*engine.uiIconScale : 0; height: width
        visible: action.glyph.length > 0 || String(action.customIcon).length > 0
        source: String(action.customIcon).length > 0 ? action.customIcon : (visible ? "image://theme/" + action.glyph + "?" + action.ink : "")
        fillMode: Image.PreserveAspectFit
    }
    Column {
        id: words; anchors.left: actionIcon.visible ? actionIcon.right : parent.left
        anchors.leftMargin: actionIcon.visible ? Theme.paddingMedium : action.inset
        anchors.right: arrow.left; anchors.rightMargin: arrow.visible ? Theme.paddingMedium : 0
        anchors.verticalCenter: parent.verticalCenter; spacing: Theme.paddingSmall*engine.uiDensityScale/3
        Label {
            width: parent.width; text: action.title; textFormat: Text.PlainText; wrapMode: Text.Wrap
            font.pixelSize: action.titleSize; color: action.ink
        }
        Label {
            width: parent.width; visible: action.subtitle.length > 0; text: action.subtitle
            textFormat: Text.PlainText; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale
            color: action.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
        }
    }
    Image {
        id: arrow; anchors.right: parent.right; anchors.rightMargin: action.inset
        anchors.verticalCenter: parent.verticalCenter; width: visible ? Theme.iconSizeSmall*engine.uiIconScale : 0; height: width
        visible: action.navigate; source: visible ? "image://theme/icon-m-right?" + Theme.secondaryColor : ""
        fillMode: Image.PreserveAspectFit; opacity: Theme.opacityHigh
    }
}

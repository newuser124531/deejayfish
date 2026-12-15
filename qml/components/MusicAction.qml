// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
BackgroundItem {
    id: button
    property string glyph: "icon-m-play"
    property string label: ""
    property bool selected: false
    property bool emphasis: false
    property bool compact: false
    property color accent: engine.purpleAccent ? "#c5a0ff" : Theme.highlightColor
    function linearChannel(v) { return v<=0.04045?v/12.92:Math.pow((v+0.055)/1.055,2.4) }
    readonly property real accentLuminance: 0.2126*linearChannel(accent.r)+0.7152*linearChannel(accent.g)+0.0722*linearChannel(accent.b)
    readonly property color emphasisInk: accentLuminance>0.179 ? "#161219" : "#ffffff"
    height: Math.max(Theme.itemSizeSmall,(compact?Theme.itemSizeSmall+Theme.paddingSmall:Theme.itemSizeMedium+Theme.paddingSmall)*engine.uiDensityScale,(compact?Math.max(Theme.iconSizeSmall*engine.uiIconScale,Theme.fontSizeExtraSmall*engine.uiTextScale)+2*Theme.paddingSmall:Theme.iconSizeMedium*engine.uiIconScale+Theme.fontSizeExtraSmall*engine.uiTextScale+2*Theme.paddingSmall))
    Rectangle { anchors.fill: parent; anchors.margins: Theme.paddingSmall/2; radius: height/2; color: button.accent; opacity: button.emphasis?(button.enabled?0.94:0.3):button.highlighted?0.17:0 }
    Row {
        id: inlineRow
        anchors.centerIn: parent; spacing: Theme.paddingSmall*engine.uiDensityScale/2; visible: button.compact&&Theme.iconSizeSmall*engine.uiIconScale+spacing+inlineLabel.implicitWidth<=button.width-Theme.paddingSmall
        Image { width: Theme.iconSizeSmall*engine.uiIconScale; height: width; source: "image://theme/"+button.glyph+"?"+(button.emphasis?button.emphasisInk:button.selected?button.accent:Theme.primaryColor); fillMode: Image.PreserveAspectFit; opacity: button.enabled?1:0.35 }
        Label { id:inlineLabel; text: button.label; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: button.emphasis?button.emphasisInk:button.selected?button.accent:button.enabled?Theme.primaryColor:Theme.secondaryColor }
    }
    Column { anchors.centerIn: parent; width: parent.width-Theme.paddingSmall; spacing: 1; visible: !button.compact||!inlineRow.visible
        Image { anchors.horizontalCenter: parent.horizontalCenter; width: (button.compact?Theme.iconSizeSmall:Theme.iconSizeMedium)*engine.uiIconScale; height: width; source: "image://theme/"+button.glyph+"?"+(button.emphasis?button.emphasisInk:button.selected?button.accent:Theme.primaryColor); fillMode: Image.PreserveAspectFit; opacity: button.enabled?1:0.35 }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: button.label; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; truncationMode: TruncationMode.Fade; color: button.emphasis?button.emphasisInk:button.selected?button.accent:button.enabled?Theme.primaryColor:Theme.secondaryColor }
    }
}

// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "./Locale.js" as I18n
BackgroundItem {
    id: more
    property bool prominent: false
    width: Theme.itemSizeSmall
    height: Theme.itemSizeSmall
    Accessible.name: I18n.t(engine.uiLanguage,"More actions")
    Accessible.role: Accessible.Button
    Rectangle { anchors.centerIn: parent; width: Math.min(parent.width,parent.height)*0.85; height: width; radius: width/2; color: Theme.highlightBackgroundColor; opacity: more.highlighted?0.3:more.prominent?0.14:0 }
    Row { anchors.centerIn: parent; spacing: Math.max(2,Theme.paddingSmall*0.5)
        Repeater { model: 3; Rectangle { width: Math.max(3,Theme.paddingSmall*0.65*engine.uiIconScale); height: width; radius: width/2; color: more.highlighted?Theme.highlightColor:more.enabled?Theme.primaryColor:Theme.secondaryColor } }
    }
}

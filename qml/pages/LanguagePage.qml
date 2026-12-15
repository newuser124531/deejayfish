// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/Locale.js" as I18n
DeejayPage {
    SilicaFlickable { anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; contentHeight: col.height+Theme.paddingLarge; clip: true
        Column { id: col; width: parent.width
            PageHeader { title: I18n.t(engine.uiLanguage,"Language") }
            ActionRow { title: I18n.t(engine.uiLanguage,"System language"); active: engine.uiLanguage==="system"; navigate: false; glyph: active?"icon-m-accept":""; onClicked: engine.setUiLanguage("system") }
            Repeater { model: I18n.sortedLanguages()
                ActionRow { title: modelData.name; active: engine.uiLanguage===modelData.code; navigate: false; glyph: active?"icon-m-accept":""; onClicked: engine.setUiLanguage(modelData.code) }
            }
        }
        VerticalScrollDecorator {}
    }
}

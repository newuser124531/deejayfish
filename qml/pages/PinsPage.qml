// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    MiniPlayer {id:mini;width:parent.width;anchors.bottom:parent.bottom;onOpenPlayer:pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"))}
    SilicaListView {id:list;anchors.top:parent.top;anchors.topMargin:Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0;anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:mini.top;model:engine.pinned;clip:true
        MusicMenu {onActionsRequested:pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"))}
        header:PageHeader {title:I18n.t(engine.uiLanguage,"Pinned to Home")}
        delegate:ListItem {contentHeight:Theme.itemSizeMedium
            Label {x:Theme.horizontalPageMargin;anchors.verticalCenter:parent.verticalCenter;anchors.right:remove.left;truncationMode:TruncationMode.Fade;text:Browse.title(modelData);textFormat:Text.PlainText}
            IconButton {id:remove;anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;icon.source:"image://theme/icon-m-delete";onClicked:engine.togglePin(modelData.kind,modelData)}
        }
        VerticalScrollDecorator {}
    }
}

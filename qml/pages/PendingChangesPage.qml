// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
DeejayPage {
    SilicaFlickable {
        anchors.fill: parent
        anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0
        contentHeight:col.height+Theme.paddingLarge;clip:true
        MusicMenu {onRefreshRequested:engine.syncPendingChanges();onActionsRequested:pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"))}
        Column {id:col;width:parent.width;spacing:Theme.paddingMedium
            PageHeader {title:I18n.t(engine.uiLanguage,"Pending library changes")}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;text:"Changes made offline are saved for your account and sent when connected. If a request may already have reached Deezer, the queue stops. Verify the result on Deezer before discarding that entry."}
            Button {anchors.horizontalCenter:parent.horizontalCenter;text:"Synchronise now";enabled:engine.connected&&!engine.syncingChanges&&engine.pendingChanges.length>0;onClicked:engine.syncPendingChanges()}
            BusyIndicator {anchors.horizontalCenter:parent.horizontalCenter;running:engine.syncingChanges;visible:running;size:BusyIndicatorSize.Medium}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;text:"No pending changes";visible:engine.pendingChanges.length===0}
            Repeater {model:engine.pendingChanges
                Column {width:col.width;spacing:Theme.paddingSmall
                    Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;text:modelData.action==="favorite"?(modelData.on?"Save ":"Remove favourite ")+modelData.kind+" · "+modelData.id:modelData.action==="create"?"Create private playlist · "+modelData.title:(modelData.action==="add"?"Add to playlist · ":"Remove from playlist · ")+modelData.id}
                    Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:modelData.uncertain?Theme.highlightColor:Theme.secondaryColor;text:modelData.uncertain?"Outcome uncertain — verify on Deezer first":"Waiting to synchronise"}
                    Button {anchors.horizontalCenter:parent.horizontalCenter;enabled:!engine.syncingChanges;text:"Discard pending change";onClicked:engine.discardPendingChange(index)}
                }
            }
        }
        VerticalScrollDecorator {}
    }
}

// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
DeejayPage {
    MiniPlayer {id:mini;anchors.bottom:parent.bottom;width:parent.width;onOpenPlayer:pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"))}
    SilicaFlickable {anchors.top:parent.top;anchors.topMargin:Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0;anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:mini.top;contentHeight:col.height+Theme.paddingLarge;clip:true
        MusicMenu {onActionsRequested:pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"))}
        Column {id:col;width:parent.width;spacing:Theme.paddingMedium
            PageHeader {title:I18n.t(engine.uiLanguage,"Sleep timer")}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;text:engine.sleepSeconds>0?"Pause in "+engine.timeLabel(engine.sleepSeconds*1000):"Choose when to pause playback. The timer runs while Newuser Deejay D remains open, including in the background.";color:Theme.secondaryColor}
            Repeater {model:[15,30,45,60,90,120];ActionRow {title:modelData+" minutes";glyph:"icon-m-timer";navigate:false;onClicked:engine.setSleepTimer(modelData)}}
            ActionRow {title:"Cancel timer";glyph:"icon-m-close";navigate:false;enabled:engine.sleepSeconds>0;onClicked:engine.setSleepTimer(0)}
        }
        VerticalScrollDecorator {}
    }
}

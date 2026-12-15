// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
DeejayPage {
    id:page
    property int requestToken:-1
    property var categories:[]
    property string failure:""
    function load(){if(requestToken<0){failure="";requestToken=engine.request("editorialList")}}
    Component.onCompleted:load()
    Connections {target:engine;onResponse:if(token===page.requestToken){page.requestToken=-1;page.failure=result.error||"";page.categories=result.items||[]}}
    MiniPlayer {id:mini;width:parent.width;anchors.bottom:parent.bottom;onOpenPlayer:pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"))}
    SilicaListView {id:list;anchors.top:parent.top;anchors.topMargin:Screen.hasCutouts&&parent.height>=parent.width?Math.max(Theme.itemSizeSmall/2,Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall):0;anchors.bottom:mini.top;anchors.left:parent.left;anchors.right:parent.right;clip:true;model:page.categories
        MusicMenu {onRefreshRequested:page.load();onActionsRequested:pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"))}
        header:Column {width:list.width;spacing:Theme.paddingSmall
            PageHeader {title:I18n.t(engine.uiLanguage,"Editorial")}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:I18n.t(engine.uiLanguage,"All new releases");subtitle:"Deezer editorial catalogue";glyph:"icon-m-music";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"editorialReleases",argument:"0",titleText:"New releases"})}
            BusyIndicator {anchors.horizontalCenter:parent.horizontalCenter;running:page.requestToken>=0;visible:running;size:BusyIndicatorSize.Medium}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;text:page.failure;visible:!!text}
            SectionHeader {text:"Categories";visible:page.categories.length>0}
        }
        delegate:ListItem {id:row;property var entry:modelData;contentHeight:Theme.itemSizeMedium
            onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"editorialReleases",argument:String(entry.id),titleText:entry.name})
            menu:ContextMenu {MenuItem {text:"Editor's selection";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"editorialSelection",argument:String(row.entry.id),titleText:row.entry.name})}}
            Artwork {id:art;x:Theme.horizontalPageMargin;anchors.verticalCenter:parent.verticalCenter;width:Theme.itemSizeSmall;height:width;artworkUrl:row.entry.artworkUrl||""}
            Label {anchors.left:art.right;anchors.leftMargin:Theme.paddingMedium;anchors.right:parent.right;anchors.rightMargin:Theme.horizontalPageMargin;anchors.verticalCenter:parent.verticalCenter;text:row.entry.name;textFormat:Text.PlainText;truncationMode:TruncationMode.Fade}
        }
        VerticalScrollDecorator {}
    }
}

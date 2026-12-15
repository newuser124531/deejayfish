// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property string artistId: ""
    property string artistName: ""
    property int token: -1
    property var dates: []
    property string errorText: ""
    function load(){if(token<0){errorText="";token=engine.request("artistTours",artistId)}}
    Component.onCompleted: load()
    Connections { target:engine; onResponse: if(token===page.token){page.token=-1;page.errorText=result.error||"";page.dates=result.items||[]} }
    MiniPlayer { id: mini; width:parent.width; anchors.bottom:parent.bottom; onOpenPlayer:pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")) }
    SilicaFlickable {
        anchors.top:parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; anchors.left:parent.left; anchors.right:parent.right; anchors.bottom:mini.top; clip:true; contentHeight:col.height+Theme.paddingLarge
        MusicMenu { canRefresh:page.token<0&&engine.connected; onRefreshRequested:page.load(); onActionsRequested:pageStack.push(Qt.resolvedUrl("AppActionsPage.qml")) }
        Column { id:col; width:parent.width; spacing:Theme.paddingSmall
            PageHeader { title:"Upcoming dates"; description:page.artistName }
            ActionRow { width:parent.width; title:"Back to artist information"; navigate:false; onClicked:pageStack.pop() }
            BusyIndicator { anchors.horizontalCenter:parent.horizontalCenter; running:page.token>=0; visible:running; size:BusyIndicatorSize.Medium }
            Label { x:Theme.horizontalPageMargin; width:parent.width-2*x; visible:page.token<0&&(page.errorText.length>0||page.dates.length===0); text:page.errorText?"Could not load upcoming dates.":"No upcoming dates."; wrapMode:Text.Wrap; color:Theme.secondaryColor }
            Repeater { model:page.dates
                Column { x:Theme.horizontalPageMargin;width:parent.width-2*x;spacing:Theme.paddingSmall
                    Label { width:parent.width;text:Browse.releaseDate(modelData.date);color:Theme.highlightColor;font.pixelSize:Theme.fontSizeSmall }
                    Label { width:parent.width;text:modelData.name;textFormat:Text.PlainText;wrapMode:Text.Wrap }
                    Label { width:parent.width;text:[modelData.venue,modelData.location,modelData.country].filter(function(s){return !!s}).join(" · ");textFormat:Text.PlainText;wrapMode:Text.Wrap;color:Theme.secondaryColor }
                    Item { width:1;height:Theme.paddingMedium }
                }
            }
        }
        VerticalScrollDecorator {}
    }
}

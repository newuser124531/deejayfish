// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property string entityKind: "artist"
    property string entityId: ""
    property string titleText: ""
    property string artworkUrl: ""
    property double runtimeMs: 0
    property int token: -1
    property var info: ({})
    property string errorText: ""
    property int extraToken: -1
    property var extra: ({})
    property bool extraLoaded: false
    property string extraError: ""
    function loadExtra(){if(entityKind==="album"&&extraToken<0){extraError="";extraToken=engine.request("albumCredits",entityId)}}
    function load(){if(token<0){errorText="";token=engine.request(entityKind==="album"?"albumInfo":"artistInfo",entityId)}}
    Component.onCompleted: {load();if(entityKind==="album")loadExtra()}
    Connections { target:engine; onResponse: {if(token===page.token){page.token=-1;page.errorText=result.error||"";page.info=result} if(token===page.extraToken){page.extraToken=-1;page.extraLoaded=true;page.extraError=result.error||"";page.extra=result}} }
    MiniPlayer { id: mini; width: parent.width; anchors.bottom: parent.bottom; onOpenPlayer: pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")) }
    SilicaFlickable {
        anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mini.top; clip: true; contentHeight: col.height+Theme.paddingLarge
        MusicMenu { canRefresh: page.token<0; onRefreshRequested: page.load(); onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml")) }
        Column {
            id: col; width: parent.width; spacing: Theme.paddingMedium
            PageHeader { title: page.entityKind==="artist"?"About the artist":"Album information" }
            ActionRow { width: parent.width; visible: page.entityKind==="artist"; title: "Upcoming dates"; enabled: engine.connected; onClicked: pageStack.push(Qt.resolvedUrl("ArtistToursPage.qml"),{artistId:page.entityId,artistName:page.titleText}) }
            Artwork { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(parent.width-2*Theme.horizontalPageMargin,Theme.itemSizeLarge*2.5); height: width; artworkUrl: page.artworkUrl; visible: page.artworkUrl.length>0 }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.info.name||page.titleText; textFormat: Text.PlainText; font.pixelSize: Theme.fontSizeExtraLarge; wrapMode: Text.Wrap }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: page.token>=0; visible: running; size: BusyIndicatorSize.Medium }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.errorText; visible: text.length>0; wrapMode: Text.Wrap; color: Theme.highlightColor }
            Button { anchors.horizontalCenter: parent.horizontalCenter; visible: page.errorText.length>0; text: I18n.t(engine.uiLanguage,"Retry"); onClicked: page.load() }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.info.fans!==undefined&&page.info.fans!==null?page.info.fans+" fans on Deezer":""; visible: page.entityKind==="artist"&&text.length>0; color: Theme.secondaryColor }
            SectionHeader { text: "Biography"; visible: page.entityKind==="artist"&&!page.errorText&&page.token<0 }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.entityKind==="artist"&&!page.errorText&&page.token<0; text: engine.plainBiography(page.info.biography||"No biography supplied by Deezer."); textFormat: Text.PlainText; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeMedium }
            Repeater {
                model: page.entityKind==="album"&&!page.errorText&&page.token<0?[{key:"Artist",value:page.info.artist},{key:"Release date",value:Browse.releaseDate(page.info.releaseDate)},{key:"Release type",value:page.info.type},{key:"Label",value:page.info.label},{key:"Tracks",value:page.info.tracks},{key:"Total runtime",value:page.extra.durationMs>0?Browse.runtimeLabel(page.extra.durationMs):page.runtimeMs>0?Browse.runtimeLabel(page.runtimeMs):""},{key:"Discs",value:page.info.discs},{key:"Copyright",value:page.info.copyright},{key:"Producer",value:page.extra.producer},{key:"Contributors",value:page.extra.contributors}]:[]
                Column { x: Theme.horizontalPageMargin; width: parent.width-2*x; spacing: Theme.paddingSmall; visible: modelData.value!==undefined&&modelData.value!==null&&String(modelData.value).length>0
                    Label { width: parent.width; text: modelData.key; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall }
                    Label { width: parent.width; text: String(modelData.value); textFormat: Text.PlainText; wrapMode: Text.Wrap }
                }
            }
            BusyIndicator { anchors.horizontalCenter:parent.horizontalCenter;running:page.extraToken>=0;visible:running;size:BusyIndicatorSize.Medium }
            Label { x:Theme.horizontalPageMargin;width:parent.width-2*x;visible:page.entityKind==="album"&&page.extraLoaded&&!!page.extraError;text:"Additional information unavailable from Deezer.";color:Theme.secondaryColor;wrapMode:Text.Wrap }
            ActionRow { width: parent.width; title: I18n.t(engine.uiLanguage,"Back"); navigate: false; onClicked: pageStack.pop() }
        }
        VerticalScrollDecorator {}
    }
}

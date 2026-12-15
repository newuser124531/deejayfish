// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/Locale.js" as I18n
import "../components/DeezerLinks.js" as Links
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    objectName: "deezerLinkPage"
    property string initialUrl: ""
    property bool externalRequest: false
    property int token: -1
    property bool resolvingHere: false
    property bool openingBrowser: false
    property string trackId: ""
    property string errorText: ""
    property string cleanUrl: linkBridge.normalise(linkField.text)
    function presentExternal(url) {
        // Replace a still-open prompt, not the music player or its queue.
        token=-1; trackId=""; errorText="";
        if(resolvingHere){resolvingHere=false;linkBridge.cancelResolution()}
        openingBrowser=false; externalRequest=true; linkField.text=url;
    }
    function showEntity(properties) {
        if(pageStack.busy || page.status!==PageStatus.Active)return;
        if(externalRequest)pageStack.replace(Qt.resolvedUrl("BrowsePage.qml"),properties);
        else pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),properties);
    }
    function openCanonical(url){
        if(!engine.connected)return;
        var link=Links.parse(url);
        if(!link){errorText=I18n.t(engine.uiLanguage,"Enter a full Deezer link.");return;}
        if(link.kind==="track"){trackId=link.id;token=engine.request("trackLinks",link.id);return;}
        var title=({album:"Album",artist:"Artist",playlist:"Playlist",episodes:"Podcast"})[link.kind];
        var kind=({album:"profileAlbums",artist:"profileArtists",playlist:"playlists",episodes:"favoritePodcasts"})[link.kind];
        var snapshot=engine.cachedLibrary(kind),items=snapshot.items||[],item={id:link.id};
        for(var i=0;i<items.length;i++)if(String(items[i].id)===link.id){item=items[i];title=Browse.title(item);break;}
        showEntity({kind:link.kind,argument:link.id,titleText:title,detailItem:item});
    }
    function openLink(){
        if(token>=0||resolvingHere||!engine.connected)return;
        if(!cleanUrl.length){errorText=I18n.t(engine.uiLanguage,"Enter a full Deezer link.");return;}
        errorText="";linkField.focus=false;Qt.inputMethod.hide();
        if(linkBridge.isShort(cleanUrl)){
            resolvingHere=linkBridge.resolveShort(cleanUrl);
            if(!resolvingHere)errorText=I18n.t(engine.uiLanguage,"Could not resolve this link.");
            return;
        }
        openCanonical(cleanUrl);
    }
    function openBrowser(){
        if(!cleanUrl.length||openingBrowser)return;
        errorText="";openingBrowser=linkBridge.openBrowser(cleanUrl);
        if(!openingBrowser)errorText=I18n.t(engine.uiLanguage,"Could not open the browser.");
    }
    onStatusChanged: if(status!==PageStatus.Active && resolvingHere){resolvingHere=false;linkBridge.cancelResolution()}
    Component.onDestruction: if(resolvingHere){resolvingHere=false;linkBridge.cancelResolution()}
    Connections { target: linkBridge
        onResolved: {
            if(!page.resolvingHere)return;
            page.resolvingHere=false;
            if(page.status!==PageStatus.Active||!engine.connected)return;
            if(url.length)page.openCanonical(url);
            else page.errorText=I18n.t(engine.uiLanguage,"Could not resolve this link. Open it in the browser instead.");
        }
        onBrowserOpened: {
            if(!page.openingBrowser)return;
            page.openingBrowser=false;
            if(!ok)page.errorText=I18n.t(engine.uiLanguage,"Could not open the browser.");
            else if(page.externalRequest&&page.status===PageStatus.Active&&!pageStack.busy)pageStack.pop();
        }
    }
    Connections { target: engine; onResponse: {
        if(token!==page.token)return;page.token=-1;
        if(page.status!==PageStatus.Active||!engine.connected)return;
        if(result.error||!/^[1-9][0-9]*$/.test(String(result.albumId||""))){page.errorText=I18n.t(engine.uiLanguage,"Track unavailable.");return;}
        page.showEntity({kind:"album",argument:String(result.albumId),titleText:result.albumName||"Album",linkedTrackId:page.trackId,detailItem:{id:String(result.albumId),name:result.albumName||"Album",artistId:result.artistId||"",artistName:result.artistName||"",artworkUrl:result.artworkUrl||""}});
    } }
    SilicaFlickable { anchors.fill: parent; contentHeight: col.height+Theme.paddingLarge; clip: true
        Column { id: col; width: parent.width; spacing: Theme.paddingSmall
            PageHeader { title: I18n.t(engine.uiLanguage,"Open a Deezer link") }
            TextField { id: linkField; width: parent.width; label: I18n.t(engine.uiLanguage,"Deezer URL"); placeholderText: "https://www.deezer.com/…"; text: page.initialUrl; readOnly: page.externalRequest; inputMethodHints: Qt.ImhUrlCharactersOnly; EnterKey.onClicked: page.openLink() }
            ActionRow { title: I18n.t(engine.uiLanguage,"Open in DeejayFish"); glyph: "icon-m-play"; navigate: false; enabled: engine.connected&&page.token<0&&!page.resolvingHere&&!page.openingBrowser&&page.cleanUrl.length>0; onClicked: page.openLink() }
            ActionRow { title: I18n.t(engine.uiLanguage,"Open in browser"); glyph: "icon-m-link"; navigate: false; enabled: page.token<0&&!page.resolvingHere&&!page.openingBrowser&&page.cleanUrl.length>0; onClicked: page.openBrowser() }
            ActionRow { title: I18n.t(engine.uiLanguage,"Connect to Deezer"); glyph: "icon-m-person"; visible: !engine.connected&&!engine.connecting; enabled: engine.configured; onClicked: {if(engine.savedSession)engine.restoreSession();else pageStack.push(Qt.resolvedUrl("LoginPage.qml"))} }
            ActionRow { title: I18n.t(engine.uiLanguage,"Cancel"); navigate: false; visible: page.externalRequest; onClicked: {if(!pageStack.busy)pageStack.pop()} }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: page.token>=0||page.resolvingHere||page.openingBrowser||engine.connecting; visible: running; size: BusyIndicatorSize.Medium }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.errorText; visible: text.length>0; wrapMode: Text.Wrap; color: Theme.errorColor }
        }
        VerticalScrollDecorator {}
    }
}

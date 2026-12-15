// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/Locale.js" as I18n
import "../components/DeezerLinks.js" as Links
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property int token: -1
    property string trackId: ""
    property string errorText: ""
    function openLink(){
        if(token>=0||!engine.connected)return;
        var link=Links.parse(linkField.text);
        if(!link){errorText=I18n.t(engine.uiLanguage,"Enter a full Deezer link.");return;}
        errorText="";linkField.focus=false;
        if(link.kind==="track"){trackId=link.id;token=engine.request("trackLinks",link.id);return;}
        var title=({album:"Album",artist:"Artist",playlist:"Playlist",episodes:"Podcast"})[link.kind];
        var kind=({album:"profileAlbums",artist:"profileArtists",playlist:"playlists",episodes:"favoritePodcasts"})[link.kind];
        var snapshot=engine.cachedLibrary(kind),items=snapshot.items||[],item={id:link.id};
        for(var i=0;i<items.length;i++)if(String(items[i].id)===link.id){item=items[i];title=Browse.title(item);break;}
        pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:link.kind,argument:link.id,titleText:title,detailItem:item});
    }
    Connections { target: engine; onResponse: {
        if(token!==page.token)return;page.token=-1;
        if(page.status!==PageStatus.Active||!engine.connected)return;
        if(result.error||!/^[1-9][0-9]*$/.test(String(result.albumId||""))){page.errorText=I18n.t(engine.uiLanguage,"Track unavailable.");return;}
        pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"album",argument:String(result.albumId),titleText:result.albumName||"Album",linkedTrackId:page.trackId,detailItem:{id:String(result.albumId),name:result.albumName||"Album",artistId:result.artistId||"",artistName:result.artistName||"",artworkUrl:result.artworkUrl||""}});
    } }
    SilicaFlickable { anchors.fill: parent; contentHeight: col.height+Theme.paddingLarge; clip: true
        Column { id: col; width: parent.width; spacing: Theme.paddingSmall
            PageHeader { title: I18n.t(engine.uiLanguage,"Open a Deezer link") }
            TextField { id: linkField; width: parent.width; label: "Deezer URL"; placeholderText: "https://www.deezer.com/…"; inputMethodHints: Qt.ImhUrlCharactersOnly; EnterKey.onClicked: page.openLink() }
            Button { anchors.horizontalCenter: parent.horizontalCenter; text: I18n.t(engine.uiLanguage,"Open"); enabled: engine.connected&&page.token<0&&linkField.text.length>0; onClicked: page.openLink() }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: page.token>=0; visible: running; size: BusyIndicatorSize.Medium }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.errorText; visible: text.length>0; wrapMode: Text.Wrap; color: Theme.errorColor }
        }
    }
}

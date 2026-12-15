// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page; property string trackId: ""; property var selection: []; property int requestToken: -1; property var playlists: []; property string errorText: ""; property bool loading: false
    property var songs: selection.length?selection:trackId?[{id:trackId}]:[]
    function load(){if(requestToken>=0)return;loading=true;errorText="";requestToken=engine.request("playlists","")}
    Component.onCompleted: load()
    Connections { target: engine; onResponse: if (token===page.requestToken) {page.requestToken=-1;page.loading=false;page.playlists=Browse.valid(result.playlists || result.items || []);page.errorText=result.error || ""} }
    SilicaListView { id: list; anchors.fill: parent; model: page.playlists
        header: Column { width: list.width; spacing: Theme.paddingSmall
            PageHeader { title: I18n.t(engine.uiLanguage,"Add to playlist"); description: page.songs.length+" song"+(page.songs.length===1?"":"s") }
            LibraryTile { x: Theme.horizontalPageMargin; width: parent.width-2*x; title: I18n.t(engine.uiLanguage,"Create new playlist"); subtitle: I18n.t(engine.uiLanguage,"Private playlist"); glyph: "icon-m-add"; enabled: page.songs.length>0&&!engine.busy; onClicked: pageStack.push(Qt.resolvedUrl("PlaylistEdit.qml"),{action:"create",selection:page.songs}) }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: page.loading; visible: running; size: BusyIndicatorSize.Medium }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; text: page.errorText; visible: text.length>0; color: Theme.highlightColor }
            Button { anchors.horizontalCenter: parent.horizontalCenter; text: I18n.t(engine.uiLanguage,"Retry"); visible: page.errorText.length>0&&!page.loading; onClicked: page.load() }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; text: engine.message; visible: engine.message.length>0; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall }
        }
        delegate: BackgroundItem { height: Theme.itemSizeMedium+Theme.paddingSmall; width: list.width; enabled: page.songs.length>0&&!engine.busy
            Artwork { id: art; x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; width: Theme.itemSizeSmall; height: width; artworkUrl: modelData.artworkUrl || ""; placeholderIcon: "icon-m-media-playlists" }
            Image { id: plus; anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; width: Theme.iconSizeMedium; height: width; source: "image://theme/icon-m-add" }
            Column { anchors.left: art.right; anchors.leftMargin: Theme.paddingMedium; anchors.right: plus.left; anchors.rightMargin: Theme.paddingMedium; anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: Browse.title(modelData); truncationMode: TruncationMode.Fade; font.pixelSize: Theme.fontSizeMedium }
                Label { width: parent.width; text: modelData.trackCount===undefined?"Playlist":modelData.trackCount+" songs"; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall }
            }
            onClicked: engine.editPlaylistTracks("add",String(modelData.id),"",page.songs)
        }
        VerticalScrollDecorator {}
    }
}

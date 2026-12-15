// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property string initialQuery: ""
    property var results: []
    property int requestToken: -1
    property string requested: ""
    property string errorText: ""
    property bool loaded: false
    property bool waitingForResults: false
    property string queryText: ""
    property bool searchMode: queryText.trim().length>=2
    function submit(){var q=queryText.trim();if(q.length<2||requestToken>=0)return;waitingForResults=true;requested=q;requestToken=engine.request("radioSearch",q)}
    Component.onCompleted: {loaded=true;queryText=search.text;if(searchMode)delay.restart()}
    Timer { id: delay; interval: 450; onTriggered: page.submit() }
    Connections { target:engine; onResponse: if(token===page.requestToken){
        page.requestToken=-1;
        if(page.requested!==page.queryText.trim()){if(page.searchMode&&!delay.running)page.submit();return}
        delay.stop();
        var editing=search.activeFocus;
        page.errorText=result.error||"";page.results=result.items||[];page.waitingForResults=false;
        if(editing&&page.status===PageStatus.Active&&!search.activeFocus)search.forceActiveFocus();
    } }
    MiniPlayer { id: mini; anchors.bottom: parent.bottom; width: parent.width; visible: !!engine.current.id&&!search.activeFocus; onOpenPlayer: pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")) }
    Column { id: radioTop; anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; width: parent.width
        PageHeader { title: I18n.t(engine.uiLanguage,"Live radios") }
        SearchField { id: search; width: parent.width; text: page.initialQuery; placeholderText: I18n.t(engine.uiLanguage,"Find a radio station"); autoScrollEnabled: false; canHide: false
            onTextChanged: {
                var editing=activeFocus;
                page.queryText=text;
                if(page.loaded){
                    page.errorText="";delay.stop();page.waitingForResults=page.searchMode;
                    if(page.searchMode)delay.restart();else if(page.results.length)page.results=[];
                }
                if(editing&&page.status===PageStatus.Active&&!activeFocus)forceActiveFocus();
            }
            EnterKey.onClicked: {focus=false;delay.stop();page.submit()} }
    }
    FocusScope {
        focus: false; anchors.top: radioTop.bottom; anchors.bottom: mini.top; anchors.left: parent.left; anchors.right: parent.right
    SilicaListView {
        id: list; anchors.fill: parent; clip: true; model: page.searchMode?page.results:engine.favoriteRadios
        MusicMenu { canRefresh: page.searchMode && page.requestToken<0; onRefreshRequested: page.submit(); onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml")) }
        header: Column { width: list.width; spacing: Theme.paddingSmall*engine.uiDensityScale
            SectionHeader { text: page.searchMode?"Search results":"Favourite radios" }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: page.waitingForResults; visible: running; size: BusyIndicatorSize.Medium }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; color: Theme.highlightColor; visible: page.errorText.length>0; text: page.errorText }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; color: Theme.secondaryColor; visible: !page.errorText&&!page.waitingForResults&&!list.count; text: page.searchMode?"No matching stations.":"No favourite stations yet." }
        }
        delegate: ListItem {
            id: row; property var station: modelData; property bool saved: {var count=engine.favoriteRadios.length;return engine.radioSaved(String(station.id))}
            enabled: !page.searchMode||!page.waitingForResults
            contentHeight: Theme.itemSizeMedium+Theme.paddingSmall
            onClicked: {search.focus=false;engine.playRadio(station)}
            menu: ContextMenu { MenuItem { text: {var n=engine.pinned.length;return engine.isPinned("radio",String(row.station.id))?"Unpin from Home":"Pin to Home"}
                onClicked: engine.togglePin("radio",row.station) } MenuItem { text: row.saved?"Remove from favourite radios":"Add to favourite radios"; onClicked: engine.toggleRadioFavorite(row.station) } }
            Artwork { id: art; x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; width: Theme.itemSizeMedium-Theme.paddingSmall; height: width; artworkUrl: row.station.artworkUrl||""; networkAllowed: engine.connected; placeholderIcon: "icon-m-media" }
            Label { anchors.left: art.right; anchors.leftMargin: Theme.paddingMedium; anchors.right: heart.left; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; text: Browse.title(row.station); truncationMode: TruncationMode.Fade; color: String(engine.current.stationId)===String(row.station.id)?Theme.highlightColor:Theme.primaryColor }
            IconButton { id: heart; anchors.right: parent.right; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; icon.source: "image://theme/"+(row.saved?"icon-m-like":"icon-m-outline-like"); onClicked: engine.toggleRadioFavorite(row.station) }
        }
        VerticalScrollDecorator {}
    }
    }
}

// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property string kind: "search"
    property string titleText: "Search"
    property string argument: ""
    property var detailItem: ({})
    property var groups: []
    property var rows: []
    property var tracks: []
    property string category: "all"
    property string localFilter: ""
    onLocalFilterChanged: stopSelecting()
    property bool searchMode: kind==="search" || kind==="podcasts"
    property bool grouped: kind==="search" || kind==="artist" || kind==="charts" || kind==="discover"
    property bool offlineBrowse: kind==="offline" || kind==="offlineCollection"
    readonly property bool playlistSearch: kind==="playlist" || (kind==="offlineCollection" && argument.indexOf("playlist:")===0)
    property bool albumSequence: kind==="album" || (kind==="offlineCollection" && (argument.indexOf("album:")===0||argument.indexOf("album-name:")===0))
    readonly property var albumPositions: albumSequence ? Browse.albumTrackPositions(tracks,kind==="offlineCollection"&&argument.indexOf("album:")===0?engine.offlineAlbumCatalogs[argument.slice(6)]:[],kind==="album") : []
    property bool loadPlaylistTitle: false
    property int playlistTitleToken: -1
    property bool fixedCollectionHeader: (libraryCollection || kind==="localArtists") && height>=width
    property bool detail: kind==="artist" || kind==="album" || kind==="playlist" || kind==="episodes"
    property bool filterable: kind==="profileArtists" || kind==="profileAlbums" || kind==="playlists" || kind==="localArtists" || kind==="favoritePodcasts" || kind==="favorites" || kind==="playlist" || offlineBrowse
    readonly property bool libraryCollection: kind==="favorites"||kind==="playlists"||kind==="profileAlbums"||kind==="profileArtists"||kind==="favoritePodcasts"
    readonly property int numberDigits: { var max=0; for(var i=0;i<albumPositions.length;i++)max=Math.max(max,albumPositions[i]||0);return Math.max(2,String(max).length) }
    property bool loading: !searchMode
    property bool receivedInitialResult: false
    property string libraryFingerprint: ""
    property bool initialised: false
    property bool firstFocus: true
    property int requestToken: -1
    property int artistToken: -1
    property string artistNameHint: ""
    property string requestQuery: ""
    property string completedQuery: ""
    property string errorText: ""
    property string notice: ""
    property bool selectionMode: false
    property var selectedIds: ({})
    property int selectedCount: 0
    property int sortMode: 0
    property bool gridMode: kind==="profileAlbums" && engine.albumGrid
    property bool libraryDirty: false
    property string favoriteKind: kind==="episodes"?"podcast":kind
    property int collectionFavorite: { var rev=engine.libraryRevision;return page.detail?engine.favoriteState(page.favoriteKind,String(argument)):-1 }
    function actionFor(type,item,selection) {
        if(searchMode&&loading)return;
        if(type==="offlineAlbum"||type==="offlineArtist"||type==="offlinePlaylist"){selection=Browse.offlineTracks(engine.offline,String(item.id),engine.offlineAlbumCatalogs);type="selection";}
        pageStack.push(Qt.resolvedUrl("TrackActions.qml"),{entityType:type,entity:item,selection:selection || [],playlistId:kind==="playlist"?argument:"",offlineSource:offlineBrowse})
    }
    function toggleSelection(item) {
        var k=String(item.id), copy={}, keys=Object.keys(selectedIds);
        for(var i=0;i<keys.length;i++)copy[keys[i]]=selectedIds[keys[i]];
        if(copy[k])delete copy[k];else copy[k]=item;
        selectedIds=copy;selectedCount=Object.keys(copy).length;
    }
    readonly property bool hasPlayableRows: playlistSearch ? tracks.length>0 : rows.some(function(r){return r.type==="track"})
    function playbackOrder() {
        if(filterable&&(kind!=="offline"||category==="all"||category==="track"))return Browse.visibleTrackOrder(tracks,rows);
        var indices=[];for(var i=0;i<tracks.length;i++)indices.push(i);
        return {tracks:tracks,indices:indices};
    }
    function playlistOrder() {
        if(!playlistSearch)return playbackOrder();
        var all=Browse.rows(groups,category,false,0,"");
        return Browse.visibleTrackOrder(tracks,Browse.sortCollectionRows(all,sortMode,addedDates,offlineBrowse,kind==="playlist"));
    }
    function selectedTracks() {var ordered=playbackOrder().tracks,out=[];for(var i=0;i<ordered.length;i++)if(selectedIds[String(ordered[i].id)])out.push(ordered[i]);return out}
    function selectAll() {var copy={},ordered=playbackOrder().tracks;for(var i=0;i<ordered.length;i++)copy[String(ordered[i].id)]=ordered[i];selectedIds=copy;selectedCount=Object.keys(copy).length}
    function stopSelecting(){selectionMode=false;selectedIds={};selectedCount=0}
    function showCollectionActions(){actionFor(page.kind==="episodes"?"podcast":page.kind,page.detailItem.id?page.detailItem:{id:argument,name:titleText},page.kind==="episodes"?[]:playbackOrder().tracks)}
    function shuffleAll() {
        var ordered=playlistOrder().tracks;
        if(ordered.length && engine.shufflePlay(homePlaybackTracks(ordered),offlineBrowse))
            pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"));
    }
    function toggleCollectionFavorite(){if(collectionFavorite<0)engine.refreshFavorites(favoriteKind);else engine.setFavorite(favoriteKind,argument,collectionFavorite===0)}
    function toggleCollectionDownload(){if(Browse.allSaved(tracks,function(id){return engine.isSaved(id)}))page.actionFor("selection",{name:titleText},tracks);else engine.saveOffline(Browse.downloadSelection(tracks,kind,detailItem.id?detailItem:{id:argument,name:titleText}))}
    function openActions() { if(searchMode&&loading)return; pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"),{collectionKind:kind,collectionId:argument,collectionTitle:titleText,selection:selectionMode?selectedTracks():playbackOrder().tracks,entity:detailItem.id?detailItem:{id:argument,name:titleText},offlineSource:offlineBrowse}) }
    property var addedDates: ({})
    property int datesToken: -1
    property bool datesLoaded: false
    property bool datesComplete: false
    property string dateKind: kind==="profileAlbums"?"albums":kind==="profileArtists"?"artists":kind==="favorites"?"tracks":kind==="playlists"?"playlists":""
    function chooseSort(mode) { if(mode<0||mode>3||mode===sortMode)return; stopSelecting(); sortMode=mode; if(dateKind && sortMode<2 && !datesLoaded && datesToken<0)datesToken=engine.request("favoriteDates",dateKind); rebuild() }
    function rebuild() {
        var updated=kind==="offline" ? Browse.offlineRows(tracks,category,localFilter) : kind==="search" ? Browse.searchRows(groups,category,completedQuery) : Browse.rows(groups,category,grouped,(kind==="artist"||kind==="discover")?6:0,localFilter)
        if(filterable&&!albumSequence)updated=Browse.sortCollectionRows(updated,sortMode,addedDates,offlineBrowse,kind==="playlist")
        if(libraryCollection || JSON.stringify(rows)!==JSON.stringify(updated))rows=updated
    }
    function openArtist(item,type) {
        if(!engine.connected)return;
        var id=Browse.artistID(item),name=item.artistLine||item.artistName||"Artist";
        if(id){pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"artist",argument:id,titleText:name});return}
        if(!item.id||artistToken>=0)return;
        artistNameHint=name;artistToken=engine.request(type==="album"?"albumInfo":"trackLinks",String(item.id));
    }
    function showInfo(){pageStack.push(Qt.resolvedUrl("InfoPage.qml"),{entityKind:kind,entityId:argument,titleText:titleText,artworkUrl:detailItem.artworkUrl||"",runtimeMs:kind==="album"?Browse.totalRuntime(tracks):0})}
    function apply(r) {
        loading=false; receivedInitialResult=true; errorText=r.error || ""
        if(libraryCollection&&!errorText){
            var data=r.items||r.tracks||r.albums||r.artists||r.playlists||r.podcasts||[];
            var fingerprint=typeof r.libraryVersion==="number" ? "v"+String(r.libraryVersion) : JSON.stringify(data);
            if(libraryFingerprint===fingerprint)return;
            libraryFingerprint=fingerprint;
        }else if(libraryCollection)libraryFingerprint="";
        groups=errorText?[]:Browse.groups(kind,r)
        tracks=groups.length?groups[0].items:[]
        if(kind==="album"&&groups.length){
            if(tracks.length){var item={},keys=Object.keys(detailItem);for(var j=0;j<keys.length;j++)item[keys[j]]=detailItem[keys[j]];
                item.id=item.id||argument;item.name=item.name||tracks[0].albumName||titleText; if(titleText==="Album"&&tracks[0].albumName)titleText=tracks[0].albumName;item.artworkUrl=item.artworkUrl||tracks[0].artworkUrl||"";
                if(!Browse.artistID(item))item.artistId=Browse.artistID(tracks[0]);if(!item.artistName&&!item.artistLine)item.artistLine=Browse.subtitle(tracks[0],"track");detailItem=item;}
            tracks=Browse.withAlbumDefaults(tracks,detailItem,argument,titleText);groups[0].items=tracks
        }
        if(kind==="artist" && r.artist && r.artist.id){detailItem=r.artist;if(titleText==="Artist")titleText=Browse.title(r.artist)}
        if(page.detail)engine.refreshFavorites(page.favoriteKind)
        // Use the service library order on entry; resolve extra dates only on an explicit date-sort change.
        rebuild()
    }
    function clearResults() {
        stopSelecting();
        if(groups.length)groups=[];
        if(tracks.length)tracks=[];
        if(rows.length)rows=[];
        errorText="";
    }
    // A blank/short podcast query displays the account's saved shows.
    function load(force) {
        if(searchMode) { searchTimer.stop(); submitSearch(); return }
        if(requestToken>=0) return
        errorText=""
        if(offlineBrowse) { engine.refreshOffline(); refreshOfflineView(); return }
        if(kind==="localArtists") { apply({items:engine.artists}); return }
        if(kind==="recent") { apply({items:engine.recent}); return }
        if(libraryCollection&&argument===""){
            if(!receivedInitialResult){var snapshot=engine.cachedLibrary(kind);if(snapshot.cached)apply(snapshot);}
            loading=!(receivedInitialResult&&libraryFingerprint.length>0);
            requestToken=engine.requestLibrary(kind,force===true);
        }else{loading=true; requestToken=engine.request(kind,argument)}
    }
    function queryChanged() {
        if(!initialised) return
        // Keep the existing result model stable during typing. The next
        // completed query replaces it once; stale rows cannot be activated.
        searchTimer.stop(); completedQuery=""; errorText="";
        loading=kind==="podcasts" || search.text.trim().length>=2;
        if(loading) searchTimer.restart(); else clearResults();
    }
    function submitSearch() {
        var q=search.text.trim()
        if(q.length<2 && kind!=="podcasts") { loading=false; clearResults(); return }
        if(kind==="podcasts"&&q.length<2)q=""
        if(requestToken>=0) return // one in-flight search; only the latest input is queued
        requestQuery=q; completedQuery=""; errorText=""; loading=true; stopSelecting()
        requestToken=engine.request(kind==="podcasts"&&!q?"favoritePodcasts":kind,q)
    }
    function receive(token,result) {
        if(token!==requestToken) return
        requestToken=-1
        if(searchMode) {
            var q=search.text.trim();if(kind==="podcasts"&&q.length<2)q=""
            if(requestQuery!==q) {
                if(q.length<2&&kind!=="podcasts") { loading=false; clearResults() }
                else if(!searchTimer.running) submitSearch()
                return
            }
            searchTimer.stop(); completedQuery=requestQuery
        }
        // A failed refresh must not blank an already visible saved collection.
        if(libraryCollection&&receivedInitialResult&&libraryFingerprint.length>0&&result.error){loading=false;notice=result.error;noticeTimer.restart()}
        else apply(result)
        if(libraryDirty && (!searchMode||(kind==="podcasts"&&search.text.trim().length<2)) && status===PageStatus.Active){libraryDirty=false;load(true)}
    }
    function chooseCategory(type) { if(category===type)return; stopSelecting(); category=type; rebuild(); if(!gridMode)list.positionViewAtBeginning() }
    function refreshOfflineView(){
        // A legacy name-only group may acquire its real album ID during a
        // metadata lookup. Follow its first original occurrence, not the name.
        if(kind==="offlineCollection"&&argument.indexOf("album-name:")===0&&detailItem.trackIds&&detailItem.trackIds.length){
            var saved=engine.offline,first=String(detailItem.trackIds[0]);
            for(var i=0;i<saved.length;i++)if(String(saved[i].id)===first){var id=Browse.albumID(saved[i]);if(/^[1-9][0-9]*$/.test(id))argument="album:"+id;break;}
        }
        apply({items:kind==="offlineCollection"?Browse.offlineTracks(engine.offline,argument,engine.offlineAlbumCatalogs):engine.offline});
    }
    function homePlaybackTracks(items) {return kind==="playlist"?Browse.playlistPlaybackTracks(items,argument):kind==="offlineCollection"&&argument.indexOf("playlist:")===0?Browse.playlistPlaybackTracks(items,argument.slice(9)):items}
    function playAll() {
        var ordered=playlistOrder().tracks;
        if(!ordered.length || !engine.ready) return
        if(offlineBrowse) engine.playOffline(homePlaybackTracks(ordered),0)
        else engine.playList(homePlaybackTracks(ordered),0,kind==="flow")
        pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"))
    }
    function openItem(row) {
        if(searchMode&&loading)return;
        if(row.type==="section") { if(row.category!=="all")chooseCategory(row.category); return }
        var x=row.item
        if(searchMode) search.focus=false
        if(row.type==="track") {
            if(selectionMode){toggleSelection(x);return}
            if(!engine.ready) return
            var order=playlistOrder(),index=order.indices.indexOf(row.trackIndex);
            if(index<0)return;
            if(offlineBrowse) engine.playOffline(homePlaybackTracks(order.tracks),index)
            else engine.playList(homePlaybackTracks(order.tracks),index,kind==="flow")
            // Keep the list in place; the mini-player opens the full player.
        } else if(row.type==="episode") { engine.playEpisode(x) }
        else if(row.type==="offlineAlbum"||row.type==="offlineArtist"||row.type==="offlinePlaylist")pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"offlineCollection",titleText:Browse.title(x),argument:String(x.id),detailItem:x})
        else pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:row.type==="podcast"?"episodes":row.type,titleText:Browse.title(x),argument:String(x.id),detailItem:x})
    }
    function showPlayer() { pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")) }
    Component.onCompleted: {
        initialised=true;
        if(!searchMode || kind==="podcasts" || search.text.trim().length>=2) load();
        if(kind==="podcasts"&&search.text.trim().length>=2)engine.refreshFavorites("podcast");
        if(loadPlaylistTitle&&kind==="playlist")playlistTitleToken=engine.request("playlistDetails",argument);
    }
    onStatusChanged: if(status===PageStatus.Active) {
        if(firstFocus && kind==="search") { firstFocus=false; search.forceActiveFocus() }
        if(libraryDirty && (!searchMode||(kind==="podcasts"&&search.text.trim().length<2)) && requestToken<0){libraryDirty=false;load(true)}
    }
    Timer { id: localFilterTimer; interval: 120; repeat: false; onTriggered: { page.rebuild(); if(page.playlistSearch)list.positionViewAtBeginning() } }
    Timer { id: searchTimer; interval: 450; repeat: false; onTriggered: page.submitSearch() }
    Timer { id: noticeTimer; interval: 7000; repeat: false; onTriggered: page.notice="" }
    Connections {
        target: engine
        onResponse: {
            if(token===page.playlistTitleToken){
                page.playlistTitleToken=-1;
                if(!result.error&&String(result.id)===page.argument&&result.name){
                    page.titleText=result.name;
                    page.detailItem={id:page.argument,name:result.name};
                }
            }
            else if(token===page.datesToken){page.datesToken=-1;page.datesLoaded=true;page.datesComplete=!result.error&&result.complete===true;page.addedDates=result.dates||{};page.rebuild()}
            else if(token===page.artistToken){page.artistToken=-1;if(page.status===PageStatus.Active&&result.artistId)pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"artist",argument:String(result.artistId),titleText:result.artistName||result.artist||page.artistNameHint});else if(result.error){page.notice=result.error;noticeTimer.restart()}}
            else {
                // The search field is fixed above the result view. Protect
                // editing focus if a synchronous result-model update moves it.
                var editing=page.searchMode&&search.activeFocus;
                page.receive(token,result);
                if(editing&&page.status===PageStatus.Active&&!search.activeFocus)search.forceActiveFocus();
            }
        }
        onOfflineChanged: if(page.offlineBrowse) page.refreshOfflineView()
        onArtistsChanged: if(page.kind==="localArtists") page.apply({items:engine.artists})
        onRecentChanged: if(page.kind==="recent") page.apply({items:engine.recent})
        onLibraryChanged: if((page.kind==="podcasts"&&search.text.trim().length<2)||page.kind==="favoritePodcasts"||page.kind==="favorites"||page.kind==="profileArtists"||page.kind==="profileAlbums"||page.kind==="playlists"||page.kind==="playlist") {
            page.datesLoaded=false;page.datesComplete=false;page.addedDates=({});if(page.status===PageStatus.Active && page.requestToken<0)page.load(true);else page.libraryDirty=true
        }
        onMessageChanged: if(page.status===PageStatus.Active && engine.message.length>0) {page.notice=engine.message;noticeTimer.restart()}
    }
    Column {
        id: topPanel; anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(0, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall/2) : 0; width: parent.width; visible: page.searchMode||page.kind==="offline"||page.fixedCollectionHeader||page.playlistSearch; height: visible?implicitHeight:0; spacing: page.kind==="search"?Theme.paddingSmall/2:Theme.paddingSmall
        PageHeader { visible: !page.playlistSearch; title: I18n.t(engine.uiLanguage,page.titleText) }
        SearchField {
            id: playlistFilter
            visible: page.playlistSearch
            width: parent.width
            placeholderText: I18n.t(engine.uiLanguage,"Search in playlist")
            text: page.localFilter
            autoScrollEnabled: false; canHide: false
            onTextChanged: {
                if(page.playlistSearch && page.localFilter!==text){
                    page.localFilter=text;
                    localFilterTimer.restart();
                }
            }
            EnterKey.onClicked: { focus=false }
        }
        SearchField {
            id: search; visible: page.searchMode; width: parent.width; placeholderText: I18n.t(engine.uiLanguage,page.kind==="podcasts"?"Search podcasts":"Search music"); text: page.searchMode?page.argument:""
            autoScrollEnabled: false; canHide: false
            onTextChanged: {
                var editing=activeFocus;
                page.queryChanged();
                if(editing&&!activeFocus&&page.status===PageStatus.Active)forceActiveFocus();
            }
            EnterKey.onClicked: {searchTimer.stop();page.submitSearch();focus=false}
        }
        // Keep all five categories visible at normal portrait widths; retain scrolling
        // if the system font or a narrower viewport needs more room.
        Flickable {
            id: tabs; width: parent.width; height: visible?Theme.itemSizeSmall:0; visible: page.kind==="search"
            contentWidth: tabRow.width+2*Theme.horizontalPageMargin; contentHeight: height; clip: true
            flickableDirection: Flickable.HorizontalFlick; interactive: contentWidth>width
            property real minimumTabWidth: Math.max(Theme.itemSizeSmall, widestTab.implicitWidth+2*Theme.paddingSmall)
            Label { id: widestTab; visible: false; text: ["All","Songs","Artists","Albums","Playlists"].map(function(k){return I18n.t(engine.uiLanguage,k)}).sort(function(a,b){return b.length-a.length})[0]; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; font.weight: Font.Medium }
            Row {
                id: tabRow; x: Theme.horizontalPageMargin; height: tabs.height; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                width: Math.max(tabs.width-2*Theme.horizontalPageMargin,5*tabs.minimumTabWidth+4*spacing)
                Repeater {
                    model: [{k:"all",t:"All"},{k:"track",t:"Songs"},{k:"artist",t:"Artists"},{k:"album",t:"Albums"},{k:"playlist",t:"Playlists"}]
                    BackgroundItem {
                        id: searchTab; width: (tabRow.width-4*tabRow.spacing)/5; height: tabRow.height
                        property bool selected: page.category===modelData.k
                        Accessible.name: I18n.t(engine.uiLanguage,modelData.t)
                        Accessible.role: Accessible.Button
                        Label {
                            id: tabLabel; anchors.centerIn: parent; text: I18n.t(engine.uiLanguage,modelData.t)
                            color: searchTab.selected||searchTab.highlighted?Theme.highlightColor:Theme.primaryColor
                            font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; font.weight: searchTab.selected?Font.Medium:Font.Normal
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
                            width: tabLabel.width; height: Math.max(2,Theme.pixelRatio); radius: height/2
                            color: Theme.highlightColor; visible: searchTab.selected
                        }
                        onClicked: page.chooseCategory(modelData.k)
                    }
                }
            }
        }
        ActionRow {
            visible: page.kind==="search"; title: I18n.t(engine.uiLanguage,"Live radio"); glyph: "icon-m-media-radio"
            onClicked: {search.focus=false;pageStack.push(Qt.resolvedUrl("RadioPage.qml"),{initialQuery:search.text})}
        }
        Column { width: parent.width; visible: page.fixedCollectionHeader; spacing: Theme.paddingSmall/3
            CollectionControls { x: Theme.horizontalPageMargin; width: parent.width-2*x; sortMode: page.sortMode; layoutAvailable: page.kind==="profileAlbums"; gridMode: page.gridMode; onSortRequested: page.chooseSort(mode); onLayoutRequested: engine.setAlbumGrid(grid) }
            SearchField { id: collectionFilter; width: parent.width; placeholderText: I18n.t(engine.uiLanguage,"Filter this collection"); text: page.localFilter; autoScrollEnabled: false; canHide: false
                onTextChanged: { if(page.fixedCollectionHeader && page.localFilter!==text){page.localFilter=text;localFilterTimer.restart()} }
                EnterKey.onClicked: { focus=false }
            }
            Column {
                id: fixedPlayControls
                x: Theme.horizontalPageMargin; width: parent.width-2*x; spacing: Theme.paddingSmall*engine.uiDensityScale
                visible: page.kind==="favorites" && !page.selectionMode
                Row { id: actionControls; width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                    property bool hasFavourite: page.detail&&page.kind!=="episodes"
                    property real controlWidth: Math.min(Theme.itemSizeSmall,width*0.15)
                    property real playWidth: Math.max(1,(width-(1+(hasFavourite?1:0))*(controlWidth+spacing)-spacing)/2)
                    MusicAction { width: actionControls.playWidth; compact: true; label: I18n.t(engine.uiLanguage,"Play"); glyph: "icon-m-play"; emphasis: true; enabled: !page.loading&&page.hasPlayableRows&&engine.ready&&engine.premium; onClicked: page.playAll() }
                    MusicAction { width: actionControls.playWidth; compact: true; label: I18n.t(engine.uiLanguage,"Shuffle"); glyph: "icon-m-shuffle"; enabled: !page.loading&&page.hasPlayableRows&&engine.ready&&engine.premium; onClicked: page.shuffleAll() }
                    IconButton { width: actionControls.controlWidth; height: Theme.itemSizeSmall+Theme.paddingSmall; visible: actionControls.hasFavourite; enabled: engine.canStageChanges&&!engine.busy; icon.source: "image://theme/"+(page.collectionFavorite===1?"icon-m-like":"icon-m-outline-like")+(page.collectionFavorite===1?"?"+(engine.purpleAccent?"#c5a0ff":Theme.highlightColor):""); onClicked: page.toggleCollectionFavorite() }
                    OverflowButton { width: actionControls.controlWidth; height: Theme.itemSizeSmall+Theme.paddingSmall; onClicked: {if(page.detail)page.showCollectionActions();else page.actionFor("selection",{name:page.titleText},page.playbackOrder().tracks)} }
                }
            }
        }
        Column { width: parent.width; visible: page.kind==="offline"; spacing: Theme.paddingSmall/2
            CollectionControls { x: Theme.horizontalPageMargin; width: parent.width-2*x; sortMode: page.sortMode; onSortRequested: page.chooseSort(mode) }
            Flickable { width: parent.width; height: visible?Theme.itemSizeSmall:0; visible: page.kind==="offline"; contentWidth: offlineTabs.width+2*Theme.horizontalPageMargin; contentHeight: height; clip: true; flickableDirection: Flickable.HorizontalFlick
                Row { id: offlineTabs; x: Theme.horizontalPageMargin; spacing: Theme.paddingSmall*engine.uiDensityScale/2; height: parent.height
                    Repeater { model: [{k:"all",t:"All"},{k:"offlineAlbum",t:"Albums"},{k:"offlineArtist",t:"Artists"},{k:"track",t:"Songs"},{k:"offlinePlaylist",t:"Playlists"}]
                        BackgroundItem { width: offlineTabLabel.implicitWidth+2*Theme.paddingMedium; height: offlineTabs.height; onClicked: page.chooseCategory(modelData.k)
                            Label { id: offlineTabLabel; anchors.centerIn: parent; text: I18n.t(engine.uiLanguage,modelData.t); font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; color: page.category===modelData.k?Theme.highlightColor:Theme.primaryColor }
                            Rectangle { anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; width: offlineTabLabel.width; height: Math.max(2,Theme.pixelRatio); radius: height/2; color: Theme.highlightColor; visible: page.category===modelData.k }
                        }
                    }
                }
            }

            SearchField { id: offlineFilter; width: parent.width; placeholderText: I18n.t(engine.uiLanguage,"Filter downloads"); text: page.localFilter; autoScrollEnabled: false; canHide: false
                onTextChanged: { if(page.kind==="offline" && page.localFilter!==text){page.localFilter=text;localFilterTimer.restart()} }
                EnterKey.onClicked: focus=false
            }
        }
    }
    MiniPlayer { id: mini; anchors.bottom: parent.bottom; width: parent.width; visible: !!engine.current.id && !search.activeFocus && !offlineFilter.activeFocus && !collectionFilter.activeFocus && !playlistFilter.activeFocus; onOpenPlayer: page.showPlayer() }
    Label {
        id: feedback; anchors.bottom: mini.top; x: Theme.horizontalPageMargin; width: parent.width-2*x
        height: visible?implicitHeight+Theme.paddingMedium:0; visible: page.notice.length>0; text: page.notice; wrapMode: Text.Wrap; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; verticalAlignment: Text.AlignVCenter
    }
    // Results live in a separate focus scope from the fixed search header.
    FocusScope {
        id: resultsScope; focus: false
        anchors.top: topPanel.bottom; anchors.bottom: feedback.top
        anchors.left: parent.left; anchors.right: parent.right
    // Albums use a real two-column native grid, with the same action component.
    SilicaGridView {
        id: albumGridView; clip: true; visible: page.gridMode; anchors.fill: parent
        model: page.gridMode?page.rows:[]; cellWidth: width/(page.width>page.height?3:2); cellHeight: cellWidth-2*Theme.paddingMedium+Math.max(Theme.itemSizeMedium*engine.uiDensityScale,(4*Theme.fontSizeSmall+Theme.fontSizeExtraSmall)*engine.uiTextScale+2*Theme.paddingMedium)+Theme.paddingMedium
        header: Column {
            width: albumGridView.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
            PageHeader { visible: !page.fixedCollectionHeader; title: I18n.t(engine.uiLanguage,page.titleText) }
            CollectionControls { visible: !page.fixedCollectionHeader; x: Theme.horizontalPageMargin; width: parent.width-2*x; sortMode: page.sortMode; layoutAvailable: true; gridMode: page.gridMode; onSortRequested: page.chooseSort(mode); onLayoutRequested: engine.setAlbumGrid(grid) }
            SearchField { visible: !page.fixedCollectionHeader; width: parent.width; placeholderText: I18n.t(engine.uiLanguage,"Filter albums"); text: page.localFilter; autoScrollEnabled: false; canHide: false
                onTextChanged: { if(albumGridView.visible && !page.fixedCollectionHeader && page.localFilter!==text){page.localFilter=text;localFilterTimer.restart()} }
                EnterKey.onClicked: { focus=false }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; visible: page.errorText.length>0||(page.receivedInitialResult&&!page.loading&&!page.rows.length); text: page.errorText || I18n.t(engine.uiLanguage,"No matching albums"); color: Theme.secondaryColor }

            Button { anchors.horizontalCenter: parent.horizontalCenter; text: I18n.t(engine.uiLanguage,"Retry"); visible: page.errorText.length>0&&!page.loading; onClicked: page.load(true) }
        }
        MusicMenu { canRefresh: page.requestToken<0; onRefreshRequested: page.load(true); onActionsRequested: page.openActions() }
        delegate: Item { width: albumGridView.cellWidth; height: albumGridView.cellHeight
            AlbumCard { x: Theme.paddingMedium; width: parent.width-2*x; album: modelData.item; onOpenAlbum: page.openItem(modelData); onOpenActions: page.actionFor("album",album); onOpenArtist: page.openArtist(album,"album") }
        }
        VerticalScrollDecorator {}
    }
    SilicaListView {
        id: list; clip: true; visible: !page.gridMode; anchors.fill: parent; model: page.gridMode?[]:page.rows
        MusicMenu { canRefresh: page.requestToken<0; onRefreshRequested: page.load(true); onActionsRequested: page.openActions() }
        header: Column {
            width: list.width; spacing: Theme.paddingSmall*engine.uiDensityScale/3
            SectionHeader { visible: page.kind==="podcasts"; text: I18n.t(engine.uiLanguage,search.text.trim().length>=2?"Search results":"Favourite podcasts") }
            PageHeader { visible: !page.searchMode&&page.kind!=="offline"&&!page.fixedCollectionHeader; title: I18n.t(engine.uiLanguage,page.detail ? (page.kind==="episodes"?"Podcast":page.kind==="artist"?"Artist":page.kind==="album"?"Album":"Playlist") : page.kind==="offlineCollection"?"Downloads":page.titleText) }
            CollectionControls {
                x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.filterable&&!page.albumSequence&&page.kind!=="offline"&&!page.fixedCollectionHeader
                sortMode: page.sortMode; playlistOrder: page.kind==="playlist"
                layoutAvailable: page.kind==="profileAlbums"; gridMode: page.gridMode
                onSortRequested: page.chooseSort(mode)
                onLayoutRequested: engine.setAlbumGrid(grid)
            }
            Row {
                x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.detail||page.kind==="offlineCollection"; spacing: Theme.paddingMedium
                Artwork { id: detailArt; width: Math.min(parent.width*0.34,Theme.itemSizeLarge*1.65); height: width; artworkUrl: page.detailItem.artworkUrl||""; networkAllowed: engine.connected&&!page.offlineBrowse; placeholderIcon: page.kind==="artist"?"icon-m-media-artists":page.kind==="episodes"?"icon-m-mic":"icon-m-media-albums" }
                Column { width: parent.width-detailArt.width-parent.spacing; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                    Label { width: parent.width; text: page.titleText; textFormat: Text.PlainText; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeLarge*engine.uiTextScale }
                    BackgroundItem { width: parent.width; height: visible?detailSubtitle.implicitHeight+Theme.paddingSmall/3:0; visible: detailSubtitle.text.length>0 && detailSubtitle.text!==page.titleText; enabled: page.kind==="album"&&engine.connected; onClicked: page.openArtist(page.detailItem.id?page.detailItem:{id:page.argument},"album")
                        Label { id: detailSubtitle; width: parent.width; text: page.detailItem.id?Browse.subtitle(page.detailItem,page.kind==="episodes"?"podcast":page.kind)+(parent.enabled?"  ›":""):""; color: Theme.secondaryColor; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
                    }
                    BackgroundItem { width: parent.width; height: visible?infoLink.implicitHeight+Theme.paddingSmall/3:0; visible: page.kind==="album"||page.kind==="artist"; enabled: engine.connected; onClicked: page.showInfo()
                        Label { id: infoLink; width: parent.width; text: I18n.t(engine.uiLanguage,page.kind==="artist"?"About  ›":"Album information  ›"); font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: parent.highlighted?Theme.highlightColor:Theme.secondaryColor; wrapMode: Text.Wrap }
                    }
                }
            }
            Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: Theme.paddingMedium*engine.uiDensityScale; visible: page.kind==="episodes" && !!page.argument
                IconButton { enabled: engine.canStageChanges&&!engine.busy; icon.source: "image://theme/"+(page.collectionFavorite===1?"icon-m-like":"icon-m-outline-like"); onClicked: page.toggleCollectionFavorite() }
                OverflowButton { prominent: true; onClicked: page.showCollectionActions() }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; visible: page.kind==="offline"&&(!engine.ready||!engine.premium); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; text: "Online verification required for offline playback." }
            Button { anchors.horizontalCenter: parent.horizontalCenter; visible: !page.searchMode && page.grouped && page.category!=="all"; text: I18n.t(engine.uiLanguage,"Show all sections"); onClicked: page.chooseCategory("all") }
            SearchField {
                width: parent.width
                visible: page.filterable&&page.kind!=="offline"&&!page.fixedCollectionHeader&&!page.playlistSearch
                text: page.localFilter
                placeholderText: I18n.t(engine.uiLanguage,"Filter this collection")
                autoScrollEnabled: false; canHide: false
                onTextChanged: {
                    if (list.visible && !page.fixedCollectionHeader && !page.playlistSearch && page.kind!=="offline" && page.localFilter!==text) {
                        page.localFilter = text; localFilterTimer.restart();
                    }
                }
                EnterKey.onClicked: { focus = false }
            }
            Row { x: Theme.horizontalPageMargin; width: parent.width-2*x; spacing: Theme.paddingSmall*engine.uiDensityScale; visible: page.selectionMode
                Button { width: (parent.width-2*parent.spacing)/3; text: I18n.t(engine.uiLanguage,"Select all"); onClicked: page.selectAll() }
                Button { width: (parent.width-2*parent.spacing)/3; text: I18n.t(engine.uiLanguage,"Actions")+" ("+page.selectedCount+")"; enabled: page.selectedCount>0; onClicked: page.actionFor("selection",{name:page.selectedCount+" songs"},page.selectedTracks()) }
                Button { width: (parent.width-2*parent.spacing)/3; text: I18n.t(engine.uiLanguage,"Cancel"); onClicked: page.stopSelecting() }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; visible: page.errorText.length>0; text: page.errorText; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
            Button { anchors.horizontalCenter: parent.horizontalCenter; visible: page.errorText.length>0 && !page.loading; text: I18n.t(engine.uiLanguage,"Retry"); onClicked: page.load(true) }
            Column {
                id: inlinePlayControls
                x: Theme.horizontalPageMargin; width: parent.width-2*x; spacing: Theme.paddingSmall*engine.uiDensityScale
                visible: !page.fixedCollectionHeader && page.kind!=="offline" && (page.tracks.length>0 || (page.detail&&page.kind!=="episodes"&&!page.errorText) || page.kind==="favorites" || page.kind==="offlineCollection") && !page.selectionMode && (!page.searchMode || page.category==="track") && (!page.grouped || page.category==="all" || page.category==="track")
                Row { id: inlineControls; width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                    property bool hasFavourite: page.detail&&page.kind!=="episodes"
                    property real controlWidth: Math.min(Theme.itemSizeSmall,width*0.15)
                    property real playWidth: Math.max(1,(width-(1+(hasFavourite?1:0))*(controlWidth+spacing)-spacing)/2)
                    MusicAction { width: inlineControls.playWidth; compact: true; label: I18n.t(engine.uiLanguage,"Play"); glyph: "icon-m-play"; emphasis: true; enabled: !page.loading&&page.hasPlayableRows&&engine.ready&&engine.premium; onClicked: page.playAll() }
                    MusicAction { width: inlineControls.playWidth; compact: true; label: I18n.t(engine.uiLanguage,"Shuffle"); glyph: "icon-m-shuffle"; enabled: !page.loading&&page.hasPlayableRows&&engine.ready&&engine.premium; onClicked: page.shuffleAll() }
                    IconButton { width: inlineControls.controlWidth; height: Theme.itemSizeSmall+Theme.paddingSmall; visible: inlineControls.hasFavourite; enabled: engine.canStageChanges&&!engine.busy; icon.source: "image://theme/"+(page.collectionFavorite===1?"icon-m-like":"icon-m-outline-like")+(page.collectionFavorite===1?"?"+(engine.purpleAccent?"#c5a0ff":Theme.highlightColor):""); onClicked: page.toggleCollectionFavorite() }
                    OverflowButton { width: inlineControls.controlWidth; height: Theme.itemSizeSmall+Theme.paddingSmall; onClicked: {if(page.detail)page.showCollectionActions();else page.actionFor("selection",{name:page.titleText},page.playbackOrder().tracks)} }
                }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: engine.downloading && (page.kind==="offline"||page.offlineBrowse); text: engine.downloadStatus; color: Theme.highlightColor; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
            ActionRow { visible: (page.kind==="offline"&&engine.downloadQueue.length>0)||engine.downloading; title: I18n.t(engine.uiLanguage,"Download queue"); subtitle: engine.downloadQueue.length+" remaining"; glyph: "icon-m-transfer"; onClicked: pageStack.push(Qt.resolvedUrl("DownloadQueuePage.qml")) }
            Item {
                width: parent.width; visible: page.kind==="search" && !page.loading && !page.errorText && page.rows.length===0
                height: visible?searchHint.implicitHeight+2*Theme.paddingMedium:0
                Column {
                    id: searchHint; x: Theme.horizontalPageMargin; y: Theme.paddingMedium; width: parent.width-2*x; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                    Label { width: parent.width; text: I18n.t(engine.uiLanguage,search.text.trim().length<2?"Search music":"No results"); font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; color: Theme.primaryColor; wrapMode: Text.Wrap }
                    Label { width: parent.width; visible: false; text: ""; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: Theme.secondaryColor; wrapMode: Text.Wrap }
                }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.kind!=="search" && page.receivedInitialResult && !page.loading && !page.errorText && page.rows.length===0; text: I18n.t(engine.uiLanguage,page.kind==="podcasts"?(search.text.trim().length<2?"No favourite podcasts yet.":"No matching podcasts.") : (page.localFilter?"No matching items.":"Nothing in this collection yet.")); color: Theme.secondaryColor; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeMedium*engine.uiTextScale }
        }
        delegate: ListItem {
            id: itemDelegate; property var entry: modelData; property bool isSection: entry.type==="section"
            property bool numberedTrack: page.albumSequence && entry.type==="track"
            property int albumPosition: numberedTrack ? (page.albumPositions[entry.trackIndex]||0) : 0
            enabled: !page.searchMode || !page.loading
            property bool podcastRow: page.kind==="podcasts"&&entry.type==="podcast"
            property int podcastFavourite: {var rev=engine.libraryRevision;return podcastRow?engine.favoriteState("podcast",String(entry.item.id)):-1}
            property bool episodeRow: entry.type==="episode"
            property bool simpleRow: numberedTrack||episodeRow
            property real rowPadding: Theme.paddingSmall*(simpleRow?0.65:0.85)*engine.uiDensityScale
            contentHeight: isSection?Math.max(Theme.itemSizeSmall*0.85,Theme.itemSizeSmall*engine.uiDensityScale,Theme.fontSizeLarge*engine.uiTextScale+2*Theme.paddingSmall):entry.best?Math.max(Theme.itemSizeLarge+Theme.paddingMedium,trackWords.implicitHeight+2*Theme.paddingSmall):Math.max(Theme.itemSizeSmall*0.78,Theme.itemSizeSmall*(simpleRow?0.94:1.0)*engine.uiDensityScale,trackWords.implicitHeight+2*rowPadding,episodeRow?episodeBadge.height+2*rowPadding:simpleRow?0:art.height+2*rowPadding)
            onClicked: page.openItem(entry)
            menu: isSection?null:actionMenu
            Component {
                id: actionMenu
                ContextMenu {
                    MenuItem { text: I18n.t(engine.uiLanguage,"More actions"); onClicked: page.actionFor(itemDelegate.entry.type,itemDelegate.entry.item) }
                    MenuItem { visible: itemDelegate.entry.type==="track"; text: I18n.t(engine.uiLanguage,"Select song"); onClicked: {page.selectionMode=true;page.toggleSelection(itemDelegate.entry.item)} }
                    MenuItem { visible: itemDelegate.entry.type==="artist" && page.kind==="localArtists"; text: "Remove local artist"; onClicked: engine.favoriteArtist(itemDelegate.entry.item,false) }
                }
            }
            Rectangle { anchors.fill: parent; visible: !itemDelegate.isSection && (!!entry.best || (page.selectionMode&&!!page.selectedIds[String(entry.item.id)])); color: engine.purpleAccent?"#c5a0ff":Theme.highlightBackgroundColor; opacity: !!entry.best?0.09:0.18; radius: Theme.paddingMedium }
            Item {
                anchors.fill: parent; visible: itemDelegate.isSection
                Label { x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; text: itemDelegate.isSection?I18n.t(engine.uiLanguage,entry.label):""; font.pixelSize: Theme.fontSizeLarge*engine.uiTextScale; color: Theme.highlightColor }
                Label { anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; text: itemDelegate.isSection&&entry.count>0?(entry.more?"See all  ›":entry.count+" results"):""; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
            }
            Rectangle { visible: itemDelegate.numberedTrack&&String(entry.item.id)===String(engine.current.id); x: 0; y: Theme.paddingSmall; width: Math.max(2,Theme.pixelRatio*2); height: Math.max(0,parent.height-2*y); color: Theme.highlightColor; radius: width/2 }
            Label {
                id: albumNumber; visible: itemDelegate.numberedTrack
                x: Theme.horizontalPageMargin; width: numberMeasure.implicitWidth
                y: trackWords.y+trackTitle.baselineOffset-baselineOffset; horizontalAlignment: Text.AlignRight
                text: itemDelegate.numberedTrack?(itemDelegate.albumPosition>0?String(itemDelegate.albumPosition)+".":"—"):""
                font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale
                color: itemDelegate.highlighted || (itemDelegate.numberedTrack&&String(entry.item.id)===String(engine.current.id))?Theme.highlightColor:Theme.secondaryColor
            }
            Label { id: numberMeasure; visible: false; text: new Array(page.numberDigits+1).join("8")+"."; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
            Label { id: numberSpace; visible: false; text: " "; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
            Item { id: episodeBadge; visible: itemDelegate.episodeRow&&!itemDelegate.isSection; x: Theme.horizontalPageMargin; width: visible?Theme.iconSizeMedium*engine.uiIconScale:0; height: width; anchors.verticalCenter: parent.verticalCenter
                Image { anchors.centerIn: parent; width: parent.width*0.76; height: width; source: "image://theme/icon-m-mic?"+Theme.secondaryColor; fillMode: Image.PreserveAspectFit }
            }
            Artwork {
                id: art; visible: !itemDelegate.isSection && !itemDelegate.simpleRow; x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; width: itemDelegate.simpleRow?0:entry.best?Theme.itemSizeLarge:Math.min(Theme.itemSizeMedium-Theme.paddingSmall,(Theme.itemSizeMedium-Theme.paddingSmall)*engine.uiDensityScale); height: width
                artworkUrl: itemDelegate.isSection||itemDelegate.simpleRow?"":(entry.item.artworkUrl || entry.item.picture || entry.item.cover || (page.kind==="album"?page.detailItem.artworkUrl:"") || "")
                networkAllowed: engine.connected && !page.offlineBrowse
                placeholderIcon: entry.type==="artist"||entry.type==="offlineArtist"?"icon-m-media-artists":entry.type==="playlist"||entry.type==="offlinePlaylist"?"icon-m-media-playlists":entry.type==="podcast"||entry.type==="episode"?"icon-m-mic":"icon-m-music"
            }
            // One typography hierarchy for search and collection results; compact
            // album numbering changes layout, not the track title or artist size.
            Column {
                id: trackWords; visible: !itemDelegate.isSection; anchors.left: itemDelegate.numberedTrack?albumNumber.right:itemDelegate.episodeRow?episodeBadge.right:art.right; anchors.leftMargin: itemDelegate.numberedTrack?numberSpace.implicitWidth:Theme.paddingSmall; anchors.right: durationLabel.left; anchors.rightMargin: itemDelegate.numberedTrack?Math.max(2,Theme.paddingSmall/2):Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; spacing: itemDelegate.simpleRow?0:Theme.paddingSmall*engine.uiDensityScale/3
                Label { id: trackTitle; width: parent.width; text: itemDelegate.isSection?"":Browse.title(entry.item); textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; color: itemDelegate.highlighted || (!itemDelegate.isSection && entry.type==="track" && String(entry.item.id)===String(engine.current.id))?Theme.highlightColor:Theme.primaryColor; font.pixelSize: (itemDelegate.episodeRow?Theme.fontSizeSmall:Theme.fontSizeMedium)*engine.uiTextScale }
                BackgroundItem { width: parent.width; height: visible?artistSubtitle.implicitHeight:0; visible: !itemDelegate.episodeRow&&(!itemDelegate.numberedTrack||(!page.detailItem.id||Browse.subtitle(entry.item,"track")!==Browse.subtitle(page.detailItem,"album"))); enabled: !itemDelegate.isSection&&engine.connected&&!page.selectionMode&&(entry.type==="album"||entry.type==="track"); onClicked: page.openArtist(entry.item,entry.type)
                    Label { id: artistSubtitle; width: parent.width; text: itemDelegate.isSection?"":((!itemDelegate.numberedTrack&&entry.type==="track"&&engine.offlineCount>=0&&engine.isSaved(String(entry.item.id)))?"✓ ":"")+Browse.subtitle(entry.item,entry.type)+(parent.enabled?"  ›":""); truncationMode: TruncationMode.Fade; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
                }
            }
            Label { id: durationLabel; visible: !itemDelegate.isSection; anchors.right: overflow.left; anchors.rightMargin: itemDelegate.numberedTrack?Theme.paddingSmall/2:Theme.paddingSmall; y: itemDelegate.simpleRow?trackWords.y+trackTitle.baselineOffset-baselineOffset:(parent.height-height)/2; text: itemDelegate.isSection?"":(entry.type==="track"||entry.type==="episode") && entry.item.durationMs ? ((itemDelegate.numberedTrack&&!page.offlineBrowse&&engine.offlineCount>=0&&engine.isSaved(String(entry.item.id)))?"✓ ":"")+engine.timeLabel(entry.item.durationMs):""; width: implicitWidth; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
            IconButton { anchors.right: parent.right; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; width: overflow.width; height: overflow.height; visible: itemDelegate.podcastRow
                enabled: engine.canStageChanges&&!engine.busy&&itemDelegate.podcastFavourite>=0
                icon.source: "image://theme/"+(itemDelegate.podcastFavourite===1?"icon-m-like":"icon-m-outline-like")
                onClicked: engine.setFavorite("podcast",String(entry.item.id),itemDelegate.podcastFavourite===0)
            }
            OverflowButton { id: overflow; visible: !itemDelegate.isSection&&!itemDelegate.podcastRow; anchors.right: parent.right; anchors.rightMargin: itemDelegate.simpleRow?Theme.paddingSmall/2:Theme.paddingSmall; width: itemDelegate.simpleRow?Theme.itemSizeSmall*0.8:Theme.itemSizeSmall; height: Math.min(itemDelegate.height,Theme.itemSizeSmall); anchors.verticalCenter: parent.verticalCenter; onClicked: page.actionFor(entry.type,entry.item) }
        }
        VerticalScrollDecorator {}
    }
    BusyIndicator { anchors.centerIn: parent; running: page.loading && page.rows.length===0; visible: running; size: BusyIndicatorSize.Medium }
    }
}

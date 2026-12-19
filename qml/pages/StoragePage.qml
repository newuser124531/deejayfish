// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    property var collections: Browse.offlineCollections(engine.offline)
    property var locations: []
    function refreshStorage() { locations = engine.offlineStorageChoices() }
    Component.onCompleted: refreshStorage()
    onStatusChanged: if (status === PageStatus.Active) refreshStorage()
    Connections { target: engine; onOfflineStorageChanged: refreshStorage() }
    SilicaFlickable {
        anchors.fill:parent
        anchors.topMargin:Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0
        contentHeight:col.height+Theme.paddingLarge;clip:true
        MusicMenu {
            canRefresh: true
            onRefreshRequested: {
                refreshStorage()
                engine.refreshOffline()
            }
            onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"))
        }
        Column {id:col;width:parent.width;spacing:Theme.paddingMedium
            PageHeader {title:I18n.t(engine.uiLanguage,"Download storage")}
            SectionHeader {text:I18n.t(engine.uiLanguage,"Storage location")}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;text:I18n.t(engine.uiLanguage,"Moving storage copies your offline audio. DeejayFish restarts during the move.")}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;visible:locations.length===1&&!engine.offlineStorageOnCard;text:I18n.t(engine.uiLanguage,"Insert a writable ext4 microSD card to use it for downloads.")}
            Repeater {
                model: locations
                ActionRow {
                    title:I18n.t(engine.uiLanguage,modelData.name)
                    subtitle:modelData.selected?I18n.t(engine.uiLanguage,"In use"):""
                    glyph:"icon-m-storage"
                    navigate:false
                    enabled:engine.offlineStorageAvailable&&!modelData.selected
                    onClicked:engine.moveOfflineStorage(modelData.path)
                }
            }
            ActionRow {
                title:I18n.t(engine.uiLanguage,"Reconnect microSD card")
                glyph:"icon-m-refresh"
                navigate:false
                visible:engine.offlineStorageOnCard&&!engine.offlineStorageAvailable
                onClicked:engine.reconnectOfflineStorage()
            }
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;visible:engine.message.length>0;text:engine.message}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;text:engine.storageSummary}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;text:"Audio bytes retained per collection. A track in more than one collection is counted in each; the totals are not additive. Artwork and database overhead are excluded."}
            SectionHeader {text:I18n.t(engine.uiLanguage,"Albums")}
            Repeater {model:collections.albums;LibraryTile {x:Theme.horizontalPageMargin;width:col.width-2*x;title:Browse.title(modelData);subtitle:engine.collectionStorage(modelData.trackIds)+" · "+modelData.trackCount+" songs";glyph:"icon-m-media-albums";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"offlineCollection",titleText:Browse.title(modelData),argument:String(modelData.id),detailItem:modelData})}}
            SectionHeader {text:I18n.t(engine.uiLanguage,"Playlists")}
            Repeater {model:collections.playlists;LibraryTile {x:Theme.horizontalPageMargin;width:col.width-2*x;title:Browse.title(modelData);subtitle:engine.collectionStorage(modelData.trackIds)+" · "+modelData.trackCount+" songs";glyph:"icon-m-media-playlists";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"offlineCollection",titleText:Browse.title(modelData),argument:String(modelData.id),detailItem:modelData})}}
        }
        VerticalScrollDecorator {}
    }
}

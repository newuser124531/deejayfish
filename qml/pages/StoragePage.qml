// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse

DeejayPage {
    id: page
    property var locations: []
    property var collections: []
    property var sizes: ({})
    property string summary: ""
    property int locationsToken: -1
    property int usageToken: -1

    function loadLocations() {
        if (locationsToken < 0)
            locationsToken = engine.requestOfflineStorageChoices()
    }
    function loadUsage() {
        if (usageToken < 0 && status === PageStatus.Active)
            usageToken = engine.requestOfflineStorageUsage()
    }
    function collectionSize(ids) {
        if (!summary.length)
            return ""
        var bytes = 0, seen = {}
        for (var i = 0; i < ids.length; ++i) {
            if (!seen[ids[i]]) {
                bytes += Number(sizes[ids[i]] || 0)
                seen[ids[i]] = true
            }
        }
        return (bytes / (1024 * 1024)).toFixed(1) + " MiB · "
    }

    onStatusChanged: if (status === PageStatus.Active) {
        loadLocations()
        if (locations.length) loadUsage()
    }
    Connections {
        target: engine
        onOfflineStorageChanged: { page.loadLocations(); page.loadUsage() }
        onOfflineChanged: page.loadUsage()
        onResponse: {
            if (token === page.locationsToken) {
                page.locationsToken = -1
                page.locations = result.locations || []
                page.loadUsage()
            } else if (token === page.usageToken) {
                page.usageToken = -1
                page.summary = result.summary || ""
                page.sizes = result.sizes || {}
                var groups = Browse.offlineCollections(engine.offline)
                var rows = groups.albums.concat(groups.playlists)
                if (groups.albums.length) rows[0].heading = "Albums"
                if (groups.playlists.length) rows[groups.albums.length].heading = "Playlists"
                page.collections = rows
            }
        }
    }
    SilicaListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: Screen.hasCutouts && page.height >= page.width ? Math.max(Theme.itemSizeSmall / 2, Screen.topCutout.y + Screen.topCutout.height + Theme.paddingSmall) : 0
        model: page.collections
        VerticalScrollDecorator {}
        MusicMenu {
            canRefresh: true
            onRefreshRequested: {
                page.loadLocations()
                page.loadUsage()
            }
            onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"))
        }
        header: Column {
            width: list.width
            spacing: Theme.paddingMedium
            PageHeader { title: I18n.t(engine.uiLanguage, "Download storage") }
            SectionHeader { text: I18n.t(engine.uiLanguage, "Storage location") }
            BusyIndicator {
                running: page.locationsToken >= 0 && !page.locations.length
                visible: running
                anchors.horizontalCenter: parent.horizontalCenter
            }
            Repeater {
                model: page.locations
                ActionRow {
                    title: I18n.t(engine.uiLanguage, modelData.name)
                    subtitle: modelData.selected
                              ? I18n.t(engine.uiLanguage, "In use") + (modelData.path ? " · /" + (modelData.folder || "") : "")
                              : modelData.path ? I18n.t(engine.uiLanguage, "Choose download folder") : ""
                    glyph: "icon-m-storage"
                    navigate: !!modelData.path
                    enabled: engine.offlineStorageAvailable && (!!modelData.path || !modelData.selected)
                    onClicked: {
                        if (modelData.path)
                            pageStack.push(Qt.resolvedUrl("StorageFolderDialog.qml"),
                                           {card: modelData.path, cardName: title, folder: modelData.folder || ""})
                        else
                            engine.moveOfflineStorage("", "")
                    }
                }
            }
            ActionRow {
                title: I18n.t(engine.uiLanguage, "Reconnect microSD card")
                glyph: "icon-m-refresh"
                navigate: false
                visible: engine.offlineStorageOnCard && !engine.offlineStorageAvailable
                onClicked: engine.reconnectOfflineStorage()
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * x
                wrapMode: Text.Wrap; color: Theme.secondaryColor
                visible: page.locations.length === 1 && !engine.offlineStorageOnCard
                text: I18n.t(engine.uiLanguage, "Insert a writable ext4 microSD card to use it for downloads.")
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * x
                wrapMode: Text.Wrap; color: Theme.secondaryColor
                visible: text.length > 0
                text: engine.message
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * x
                wrapMode: Text.Wrap; color: Theme.secondaryColor
                visible: text.length > 0
                text: page.summary
            }
        }
        delegate: Column {
            width: list.width
            SectionHeader {
                visible: !!modelData.heading
                height: visible ? implicitHeight : 0
                text: modelData.heading ? I18n.t(engine.uiLanguage, modelData.heading) : ""
            }
            LibraryTile {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * x
                title: Browse.title(modelData)
                subtitle: page.collectionSize(modelData.trackIds) + modelData.trackCount + " songs"
                glyph: modelData.id.indexOf("playlist:") === 0 ? "icon-m-media-playlists" : "icon-m-media-albums"
                onClicked: pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),
                                          {kind: "offlineCollection", titleText: Browse.title(modelData),
                                           argument: String(modelData.id), detailItem: modelData})
            }
        }
    }
}

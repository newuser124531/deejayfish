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
    property bool automaticPending: externalRequest
    property bool attemptedRestore: false
    property int trackRequestToken: -1
    property bool resolvingHere: false
    property bool openingBrowser: false
    property string trackId: ""
    property string errorText: ""
    property var destination: null

    readonly property string cleanUrl: linkBridge.normalise(linkField.text)
    readonly property bool canNavigate: status === PageStatus.Active && !pageStack.busy
    readonly property bool working: trackRequestToken >= 0 || resolvingHere || openingBrowser || engine.connecting

    function presentExternal(url) {
        // Drop the previous lookup before cancellation emits its result.
        trackRequestToken = -1
        trackId = ""
        errorText = ""
        destination = null
        cancelShortLookup()

        linkField.text = url
        attemptedRestore = false
        automaticPending = true
    }

    function cancelShortLookup() {
        if (resolvingHere) {
            resolvingHere = false
            linkBridge.cancelResolution()
        }
    }

    function openCanonical(url) {
        if (!engine.connected)
            return

        var link = Links.parse(url)
        if (!link) {
            errorText = I18n.t(engine.uiLanguage, "Enter a full Deezer link.")
            return
        }
        if (link.kind === "track") {
            trackId = link.id
            trackRequestToken = engine.request("trackLinks", link.id)
            return
        }

        var title = ({ album: "Album", artist: "Artist", playlist: "Playlist", episodes: "Podcast" })[link.kind]
        var libraryKind = ({ album: "profileAlbums", artist: "profileArtists",
                             playlist: "playlists", episodes: "favoritePodcasts" })[link.kind]
        var items = engine.cachedLibrary(libraryKind).items || []
        var item = { id: link.id }
        for (var i = 0; i < items.length; i++) {
            if (String(items[i].id) === link.id) {
                item = items[i]
                title = Browse.title(item)
                break
            }
        }
        destination = {
            url: Qt.resolvedUrl("BrowsePage.qml"),
            properties: {
                kind: link.kind,
                argument: link.id,
                titleText: title,
                detailItem: item,
                loadPlaylistTitle: link.kind === "playlist" && !item.name && !item.title
            }
        }
    }

    function openLink() {
        if (trackRequestToken >= 0 || resolvingHere || openingBrowser || destination || !engine.connected)
            return

        automaticPending = false
        if (!cleanUrl.length) {
            errorText = I18n.t(engine.uiLanguage, "Enter a full Deezer link.")
            return
        }

        errorText = ""
        linkField.focus = false
        Qt.inputMethod.hide()
        if (linkBridge.isShort(cleanUrl)) {
            resolvingHere = linkBridge.resolveShort(cleanUrl)
            if (!resolvingHere)
                errorText = I18n.t(engine.uiLanguage, "Could not resolve this link.")
            return
        }
        openCanonical(cleanUrl)
    }

    function openBrowser() {
        if (!cleanUrl.length || openingBrowser)
            return
        errorText = ""
        openingBrowser = linkBridge.openBrowser(cleanUrl)
        if (!openingBrowser)
            errorText = I18n.t(engine.uiLanguage, "Could not open the browser.")
    }

    Component.onDestruction: page.cancelShortLookup()

    // External links get one automatic restore attempt. After a failed restore
    // the user can reconnect from the same page and keep the pending link.
    Timer {
        interval: 50
        repeat: false
        running: page.canNavigate && page.automaticPending && !page.working &&
                 !linkBridge.pendingUrl.length &&
                 (engine.connected || (!page.attemptedRestore && engine.savedSession))
        onTriggered: {
            if (!page.canNavigate || page.working || linkBridge.pendingUrl.length)
                return
            if (engine.connected) {
                page.openLink()
            } else {
                page.attemptedRestore = true
                engine.restoreSession()
            }
        }
    }

    // Wait until the page stack can accept the replacement. A newer external
    // link takes precedence over a destination that has just finished loading.
    Timer {
        interval: 1
        repeat: false
        running: page.canNavigate && page.destination !== null && engine.connected &&
                 (!page.externalRequest || !linkBridge.pendingUrl.length)
        onTriggered: {
            if (!page.canNavigate || !page.destination || !engine.connected ||
                (page.externalRequest && linkBridge.pendingUrl.length))
                return

            var target = page.destination
            page.destination = null
            if (page.externalRequest)
                pageStack.replace(target.url, target.properties)
            else
                pageStack.push(target.url, target.properties)
        }
    }

    Connections {
        target: linkBridge

        onResolved: {
            if (!page.resolvingHere)
                return

            page.resolvingHere = false
            if (!engine.connected) {
                page.automaticPending = page.externalRequest
                return
            }

            if (url.length)
                page.openCanonical(url)
            else
                page.errorText = I18n.t(engine.uiLanguage, "Could not resolve this link. Open it in the browser instead.")
        }

        onBrowserOpened: {
            if (!page.openingBrowser)
                return

            page.openingBrowser = false
            if (!ok)
                page.errorText = I18n.t(engine.uiLanguage, "Could not open the browser.")
            else if (page.externalRequest && page.canNavigate && !page.automaticPending && !linkBridge.pendingUrl.length)
                pageStack.pop()
        }
    }

    Connections {
        target: engine

        onResponse: {
            if (token !== page.trackRequestToken)
                return
            page.trackRequestToken = -1
            if (!engine.connected) {
                page.automaticPending = page.externalRequest
                return
            }
            if (result.error || !result.track || String(result.track.id) !== page.trackId) {
                page.errorText = I18n.t(engine.uiLanguage, "Track unavailable.")
                return
            }
            page.destination = {
                url: Qt.resolvedUrl("TrackActions.qml"),
                properties: { entityType: "track", entity: result.track, linkedSong: true }
            }
        }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: content.height + Theme.paddingLarge
        clip: true

        Column {
            id: content
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: I18n.t(engine.uiLanguage, "Open a Deezer link") }

            TextField {
                id: linkField
                width: parent.width
                visible: !page.externalRequest
                label: I18n.t(engine.uiLanguage, "Deezer URL")
                placeholderText: "https://www.deezer.com/…"
                text: page.initialUrl
                inputMethodHints: Qt.ImhUrlCharactersOnly
                EnterKey.onClicked: page.openLink()
            }

            ActionRow {
                title: I18n.t(engine.uiLanguage, page.externalRequest ? "Retry" : "Open in DeejayFish")
                glyph: "icon-m-play"
                navigate: false
                visible: !page.externalRequest || page.errorText.length > 0
                enabled: engine.connected && !page.working && page.cleanUrl.length > 0
                onClicked: page.openLink()
            }

            ActionRow {
                title: I18n.t(engine.uiLanguage, "Open in browser")
                glyph: "icon-m-link"
                navigate: false
                visible: !page.externalRequest || page.errorText.length > 0 || (!engine.connected && !page.working)
                enabled: !page.working && page.cleanUrl.length > 0
                onClicked: page.openBrowser()
            }

            ActionRow {
                title: I18n.t(engine.uiLanguage, "Connect to Deezer")
                glyph: "icon-m-person"
                visible: !engine.connected && !engine.connecting
                enabled: engine.configured
                onClicked: {
                    if (engine.savedSession)
                        engine.restoreSession()
                    else
                        pageStack.push(Qt.resolvedUrl("LoginPage.qml"))
                }
            }

            ActionRow {
                title: I18n.t(engine.uiLanguage, "Cancel")
                navigate: false
                visible: page.externalRequest
                onClicked: {
                    if (!pageStack.busy)
                        pageStack.pop()
                }
            }

            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: page.working || (page.automaticPending && engine.connected)
                visible: running
                size: BusyIndicatorSize.Medium
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: page.errorText
                visible: text.length > 0
                wrapMode: Text.Wrap
                color: Theme.errorColor
            }
        }

        VerticalScrollDecorator {}
    }
}

// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "pages"

ApplicationWindow {
    id: window

    // The same queue serves cold launches and links sent to an open window.
    Timer {
        interval: 50
        repeat: false
        running: linkBridge.pendingUrl.length > 0 && !pageStack.busy &&
                 !!pageStack.currentPage && pageStack.currentPage.status === PageStatus.Active
        onTriggered: {
            if (pageStack.busy || !pageStack.currentPage)
                return
            var url = linkBridge.takePending()
            if (!url.length)
                return

            var pendingPage = pageStack.find(function(page) {
                return page.objectName === "deezerLinkPage" && page.externalRequest
            })
            if (pendingPage)
                pendingPage.presentExternal(url)
            else
                pageStack.push(Qt.resolvedUrl("pages/LinkPage.qml"), { initialUrl: url, externalRequest: true })
        }
    }

    initialPage: Component { HomePage {} }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: defaultAllowedOrientations
    defaultPageCutoutMode: CutoutMode.AvoidLandscapeCutout
}

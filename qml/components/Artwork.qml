// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
Item {
    id: art
    property string artworkUrl: ""
    property string placeholderIcon: "icon-m-music"
    property bool networkAllowed: engine.connected
    property int localRevision: 0
    Connections { target: engine; onArtworkCached: if(url===art.artworkUrl)art.localRevision++ }
    // Keep the image's dimensions stable even while loading or unavailable.
    Rectangle { anchors.fill: parent; radius: Theme.paddingSmall; color: Theme.highlightBackgroundColor; opacity: 0.22 }
    Image { anchors.centerIn: parent; width: Math.min(parent.width*0.5,Theme.iconSizeLarge); height: width; fillMode: Image.PreserveAspectFit; source: "image://theme/" + art.placeholderIcon; visible: picture.status!==Image.Ready }
    Image {
        id: picture; anchors.fill: parent; asynchronous: true; cache: true; fillMode: Image.PreserveAspectCrop
        source: { var revision=art.localRevision; var unlocked=engine.localDataUnlocked; var connected=engine.connected; return engine.artworkSource(art.artworkUrl,art.networkAllowed) }
        sourceSize.width: Math.max(1,Math.round(width)); sourceSize.height: Math.max(1,Math.round(height))
    }
}

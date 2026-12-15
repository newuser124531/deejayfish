// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "BrowseModel.js" as Browse
Item {
    id: card
    property var album: ({})
    signal openAlbum()
    signal openActions()
    signal openArtist()
    readonly property real metadataHeight: Math.max(Theme.itemSizeSmall,Theme.itemSizeSmall*engine.uiDensityScale,albumWords.implicitHeight+2*Theme.paddingSmall)
    height: width+metadataHeight
    Artwork { id: art; width: parent.width; height: width; artworkUrl: album.artworkUrl || album.cover || ""; placeholderIcon: "icon-m-media-albums"
        MouseArea { anchors.fill: parent; onClicked: card.openAlbum(); onPressAndHold: card.openActions() }
    }
    BackgroundItem { anchors.top: art.bottom; anchors.left: parent.left; anchors.right: more.left; height: card.metadataHeight; onClicked: card.openAlbum()
        Column { id: albumWords; anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: Theme.paddingSmall*engine.uiDensityScale/2
            Label { width: parent.width; text: Browse.title(album); textFormat: Text.PlainText; color: Theme.primaryColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
            BackgroundItem { width: parent.width; height: byArtist.implicitHeight; enabled: engine.connected; onClicked: card.openArtist()
                Label { id: byArtist; width: parent.width; text: Browse.subtitle(album,"album")+(parent.enabled?"  ›":""); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; truncationMode: TruncationMode.Fade }
            }
        }
    }
    OverflowButton { id: more; anchors.right: parent.right; anchors.top: art.bottom; onClicked: card.openActions() }
}

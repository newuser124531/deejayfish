// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "./Locale.js" as I18n
import "BrowseModel.js" as Browse
Column {
    id: shelf
    property string heading: ""
    property string type: "album"
    property var items: []
    signal openItem(var item)
    signal openActions(var item)
    signal openAll()
    width: parent.width
    spacing: Theme.paddingSmall*engine.uiDensityScale
    visible: items.length>0
    BackgroundItem { width: parent.width; height: Math.max(Theme.itemSizeSmall*engine.uiDensityScale,Theme.fontSizeLarge*engine.uiTextScale+2*Theme.paddingSmall); onClicked: shelf.openAll()
        Label { x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; anchors.right: allLink.left; anchors.rightMargin: Theme.paddingSmall; text: shelf.heading; font.pixelSize: Theme.fontSizeLarge*engine.uiTextScale; elide: Text.ElideRight }
        Label { id: allLink; anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; text: I18n.t(engine.uiLanguage,"See all  ›"); color: engine.purpleAccent?"#c5a0ff":Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
    }
    Flickable {
        id: rail; width: parent.width; clip: true; flickableDirection: Flickable.HorizontalFlick; boundsBehavior: Flickable.StopAtBounds
        property real cardWidth: Math.min(Theme.itemSizeLarge*2.2, (width-2*Theme.horizontalPageMargin-Theme.paddingMedium)/2.15)
        height: cardWidth + 5.2*Theme.fontSizeSmall*engine.uiTextScale + 2*Theme.paddingSmall
        contentWidth: cards.width+2*Theme.horizontalPageMargin; contentHeight: height
        Row { id: cards; x: Theme.horizontalPageMargin; spacing: Theme.paddingMedium*engine.uiDensityScale
            Repeater { model: shelf.items
                Item { width: rail.cardWidth; height: rail.height
                    Artwork { id: image; width: parent.width; height: width; artworkUrl: modelData.artworkUrl||modelData.cover||modelData.picture||""; placeholderIcon: shelf.type==="playlist"?"icon-m-media-playlists":"icon-m-media-albums"
                        MouseArea { anchors.fill: parent; onClicked: shelf.openItem(modelData); onPressAndHold: shelf.openActions(modelData) }
                        Rectangle { anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.paddingSmall/2; width: Theme.itemSizeSmall; height: width; radius: width/2; color: "#99000000"; OverflowButton { anchors.centerIn: parent; onClicked: shelf.openActions(modelData) } }
                    }
                    Column { anchors.top: image.bottom; anchors.topMargin: Theme.paddingSmall/2; width: parent.width; spacing: Theme.paddingSmall/4
                        Label { width: parent.width; text: Browse.title(modelData); textFormat: Text.PlainText; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight }
                        Label { width: parent.width; text: Browse.subtitle(modelData,shelf.type); textFormat: Text.PlainText; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: Theme.secondaryColor; elide: Text.ElideRight }
                    }
                    MouseArea { anchors.top: image.bottom; anchors.bottom: parent.bottom; width: parent.width; onClicked: shelf.openItem(modelData); onPressAndHold: shelf.openActions(modelData) }
                }
            }
        }
    }
}

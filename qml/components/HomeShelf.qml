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
    spacing: Theme.paddingSmall*engine.uiDensityScale/2
    visible: items.length>0
    BackgroundItem { width: parent.width; height: Math.max(Theme.itemSizeSmall*0.82,Theme.fontSizeLarge*engine.uiTextScale+Theme.paddingSmall); onClicked: shelf.openAll()
        Label { anchors.left: parent.left; anchors.leftMargin: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; anchors.right: allLink.left; anchors.rightMargin: Theme.paddingMedium; horizontalAlignment: Text.AlignLeft; text: shelf.heading; font.pixelSize: Theme.fontSizeLarge*engine.uiTextScale; elide: Text.ElideRight }
        Label { id: allLink; anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; text: I18n.t(engine.uiLanguage,"See all  ›"); color: engine.purpleAccent?"#c5a0ff":Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
    }
    // Measure only text, not artwork. Use the tallest actual title, capped at
    // three lines, so short shelves do not reserve unused metadata rows.
    Item { id: titleMetrics; visible: false; width: rail.cardWidth; height: 0
        Repeater { model: shelf.items
            Label { width: titleMetrics.width; height: implicitHeight; text: Browse.title(modelData); textFormat: Text.PlainText; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight }
        }
    }
    Label { id: subtitleMetric; visible: false; text: "Ag"; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
    ListView {
        id: rail; width: parent.width; clip: true; orientation: ListView.Horizontal; boundsBehavior: Flickable.StopAtBounds
        model: shelf.items; cacheBuffer: 0; spacing: Theme.paddingSmall*engine.uiDensityScale
        property real cardWidth: Math.min(Theme.itemSizeLarge*2.2, (width-2*Theme.horizontalPageMargin-Theme.paddingMedium)/2.15)
        height: cardWidth+titleMetrics.childrenRect.height+subtitleMetric.implicitHeight+Theme.paddingSmall*engine.uiDensityScale
        header: Item { width: Theme.horizontalPageMargin; height: 1 }
        footer: Item { width: Theme.horizontalPageMargin; height: 1 }
        delegate: Item { width: rail.cardWidth; height: rail.height
            Artwork { id: image; width: parent.width; height: width; artworkUrl: modelData.artworkUrl||modelData.cover||modelData.picture||""; placeholderIcon: shelf.type==="playlist"?"icon-m-media-playlists":"icon-m-media-albums"
                MouseArea { anchors.fill: parent; onClicked: shelf.openItem(modelData); onPressAndHold: shelf.openActions(modelData) }
                Rectangle { anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.paddingSmall/2; width: Theme.itemSizeSmall*0.8; height: width; radius: width/2; color: "#99000000"; OverflowButton { anchors.fill: parent; onClicked: shelf.openActions(modelData) } }
            }
            Column { anchors.top: image.bottom; anchors.topMargin: Theme.paddingSmall/3; width: parent.width; spacing: Theme.paddingSmall/5
                Label { width: parent.width; text: Browse.title(modelData); textFormat: Text.PlainText; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight }
                Label { width: parent.width; text: Browse.subtitle(modelData,shelf.type); textFormat: Text.PlainText; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: Theme.secondaryColor; elide: Text.ElideRight }
            }
            MouseArea { anchors.top: image.bottom; anchors.bottom: parent.bottom; width: parent.width; onClicked: shelf.openItem(modelData); onPressAndHold: shelf.openActions(modelData) }
        }
    }
}

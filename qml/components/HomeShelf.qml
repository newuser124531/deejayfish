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
    property bool showAll: true
    property bool showActions: true
    property bool showSubtitle: true
    property bool sectionStyle: false
    property int titleLines: !showSubtitle && type==="artist"?1:2
    property real topGap: Theme.paddingMedium*engine.uiDensityScale
    signal openItem(var item)
    signal openActions(var item)
    signal openAll()
    width: parent.width
    spacing: Theme.paddingSmall/3
    visible: items.length>0
    BackgroundItem { width: parent.width; height: titleLabel.implicitHeight+shelf.topGap+Theme.paddingSmall/3; enabled: shelf.showAll; onClicked: shelf.openAll()
        Label { id: titleLabel; anchors.left: parent.left; anchors.leftMargin: Theme.horizontalPageMargin; y: shelf.topGap; anchors.right: allLink.visible?allLink.left:parent.right; anchors.rightMargin: allLink.visible?Theme.paddingMedium:Theme.horizontalPageMargin; horizontalAlignment: shelf.sectionStyle?Text.AlignRight:Text.AlignLeft; text: shelf.heading; font.pixelSize: (shelf.sectionStyle?Theme.fontSizeSmall:Theme.fontSizeLarge)*engine.uiTextScale; color: shelf.sectionStyle?Theme.highlightColor:Theme.primaryColor; elide: Text.ElideRight }
        Label { id: allLink; visible: shelf.showAll; anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin; y: titleLabel.y+(titleLabel.height-height)/2; text: I18n.t(engine.uiLanguage,"See all  ›"); color: engine.purpleAccent?"#c5a0ff":Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
    }
    Label { id: titleMetric; visible: false; text: shelf.titleLines===1?"Ag":"Ag\nAg"; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
    Label { id: subtitleMetric; visible: false; text: "Ag"; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
    ListView {
        id: rail; width: parent.width; clip: true; orientation: ListView.Horizontal; boundsBehavior: Flickable.StopAtBounds
        model: shelf.items; cacheBuffer: 0; spacing: Theme.paddingSmall*engine.uiDensityScale
        property real cardWidth: Math.min(Theme.itemSizeLarge*2.2, (width-2*Theme.horizontalPageMargin-Theme.paddingMedium)/2.15)
        height: cardWidth+titleMetric.implicitHeight+(shelf.showSubtitle?subtitleMetric.implicitHeight+Theme.paddingSmall/5:0)+Theme.paddingSmall/3
        header: Item { width: Theme.horizontalPageMargin; height: 1 }
        footer: Item { width: Theme.horizontalPageMargin; height: 1 }
        delegate: Item { width: rail.cardWidth; height: rail.height
            Artwork { id: image; width: parent.width; height: width; artworkUrl: modelData.artworkUrl||modelData.cover||modelData.picture||""; placeholderIcon: shelf.type==="playlist"?"icon-m-media-playlists":shelf.type==="artist"?"icon-m-media-artists":"icon-m-media-albums"
                MouseArea { anchors.fill: parent; onClicked: shelf.openItem(modelData); onPressAndHold: if(shelf.showActions)shelf.openActions(modelData) }
                Rectangle { visible: shelf.showActions; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Theme.paddingSmall/2; width: Theme.itemSizeSmall*0.8; height: width; radius: width/2; color: "#99000000"; OverflowButton { anchors.fill: parent; onClicked: shelf.openActions(modelData) } }
            }
            Column { anchors.top: image.bottom; anchors.topMargin: Theme.paddingSmall/3; width: parent.width; spacing: Theme.paddingSmall/5
                Label { width: parent.width; text: Browse.title(modelData); textFormat: Text.PlainText; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; wrapMode: Text.Wrap; maximumLineCount: shelf.titleLines; height: implicitHeight; verticalAlignment: Text.AlignTop; elide: Text.ElideRight }
                Label { visible: shelf.showSubtitle; width: parent.width; text: Browse.subtitle(modelData,shelf.type); textFormat: Text.PlainText; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: Theme.secondaryColor; elide: Text.ElideRight }
            }
            MouseArea { anchors.top: image.bottom; anchors.bottom: parent.bottom; width: parent.width; onClicked: shelf.openItem(modelData); onPressAndHold: if(shelf.showActions)shelf.openActions(modelData) }
        }
    }
}

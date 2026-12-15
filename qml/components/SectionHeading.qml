// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
Item {
    id: heading
    property string text: ""
    property real topGap: Theme.paddingMedium*engine.uiDensityScale
    property bool rightAligned: true
    width: parent.width
    height: visible?caption.implicitHeight+topGap+Theme.paddingSmall/2:0
    Label { id: caption; x: Theme.horizontalPageMargin; width: parent.width-2*x; y: heading.topGap; text: heading.text; textFormat: Text.PlainText; wrapMode: Text.Wrap; horizontalAlignment: heading.rightAligned?Text.AlignRight:Text.AlignLeft; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
}

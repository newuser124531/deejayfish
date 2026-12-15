// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property string trackId: ""
    property int requestToken: -1
    property var lines: []
    property string plain: ""
    property string errorText: ""
    property bool fallback: false
    property string copyrightText: ""
    property int activeLine: {
        if (String(engine.current.id)!==trackId) return -1
        var i=-1
        for (var j=0;j<lines.length;j++) if (Number(lines[j].timeMs)<=engine.position) i=j; else break
        return i
    }
    onActiveLineChanged: if(activeLine>=0) list.positionViewAtIndex(activeLine,ListView.Center)
    Component.onCompleted: requestToken=engine.request("syncedLyrics",trackId)
    Connections { target:engine; onResponse: if (token===page.requestToken) { if(!page.fallback&&(result.error||(!(result.synced||[]).length&&!result.plain))){page.fallback=true;page.requestToken=engine.request("lyrics",page.trackId)}else{page.lines=result.synced||[];page.plain=result.plain||"";page.copyrightText=result.copyright||"";page.errorText=result.error||""} } }
    MiniPlayer { id: mini; width: parent.width; anchors.bottom: parent.bottom; onOpenPlayer: pageStack.pop() }
    SilicaListView {
        id: list; anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mini.top; clip: true; model: page.lines
        MusicMenu { onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml")) }
        header: Column { width: list.width; PageHeader { title: I18n.t(engine.uiLanguage,"Lyrics") }
        Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; text: page.errorText || (page.lines.length?"":page.plain || "Lyrics unavailable") } }
        delegate: Label { x: Theme.horizontalPageMargin; width: list.width-2*x; height: implicitHeight+Theme.paddingMedium; wrapMode: Text.Wrap; text: modelData.text || ""; textFormat: Text.PlainText; color: index===page.activeLine?Theme.highlightColor:Theme.secondaryColor; font.pixelSize: index===page.activeLine?Theme.fontSizeLarge:Theme.fontSizeMedium }
        footer: Label {x:Theme.horizontalPageMargin;width:list.width-2*x;wrapMode:Text.Wrap;textFormat:Text.PlainText;text:page.copyrightText;color:Theme.secondaryColor;font.pixelSize:Theme.fontSizeExtraSmall}
        VerticalScrollDecorator {}
    }
}

// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
DeejayPage {
    id: page
    property var profiles: []
    property int token: -1
    property bool switching: false
    property string notice: ""
    property bool signOutRequested: false
    function refresh() {
        if(!engine.connected||token>=0)return
        notice="";switching=false;profiles=[];token=engine.request("familyProfiles","")
    }
    function selectProfile(id) {
        if(token>=0)return
        notice="Verifying profile…";switching=true;token=engine.request("switchProfile",id)
    }
    Component.onCompleted: refresh()
    Connections { target: engine
        onMessageChanged: if(page.signOutRequested&&!page.switching){page.notice=engine.message}
        onAccountChanged: if(!engine.connected&&!page.switching){page.profiles=[];page.token=-1;page.notice="Connect to Deezer to see linked profiles."}
        onResponse: {
            if(token!==page.token)return
            page.token=-1
            if(result.error){page.notice=result.error;page.switching=false;return}
            if(page.switching){page.notice="Switching profile…";return}
            if(!engine.connected){page.profiles=[];return}
            // Defence in depth: the service parser already excludes independent accounts.
            page.profiles=(result.items||[]).filter(function(p){return p.current===true||p.primary===true||p.linkedLogin===true})
            if(!page.profiles.length)page.notice="No linked profiles available."
        }
    }
    SilicaFlickable {
        anchors.fill: parent; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0
        contentHeight: content.height+Theme.paddingLarge
        PullDownMenu { MenuItem { text: "Refresh"; enabled: engine.connected&&page.token<0; onClicked: page.refresh() } }
        Column { id: content; width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale
            PageHeader { title: "Profiles" }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; color: Theme.secondaryColor; text: "Switch profiles without signing in again. Playback stops."; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: page.token>=0; visible: running; size: BusyIndicatorSize.Medium }
            Repeater { model: page.profiles
                ActionRow {
                    title: modelData.name; subtitle: modelData.current?"Current profile":modelData.primary?"Main profile":""
                    glyph: modelData.current?"icon-m-accept":"icon-m-person"; active: !!modelData.current; navigate: !modelData.current
                    enabled: !!modelData.current || (engine.connected&&page.token<0&&(modelData.primary===true||modelData.linkedLogin===true))
                    onClicked: if(!modelData.current)page.selectProfile(modelData.primary?"main":String(modelData.id))
                }
            }
            ActionRow { glyph: "icon-m-person"; visible: engine.linkedProfile&&!page.profiles.some(function(p){return p.primary===true}); enabled: page.token<0&&!engine.connecting; title: "Return to main profile"; onClicked: page.selectProfile("main") }
            SectionHeader { text: "Account"; visible: engine.savedSession||engine.connected }
            ActionRow { title: "Sign out"; glyph: "icon-m-redirect"; destructive: true; visible: engine.savedSession||engine.connected; enabled: page.token<0&&!page.switching&&!engine.connecting; onClicked: {page.signOutRequested=true;engine.dismissMessage();page.notice="";pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"logout"})} }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.notice.length>0; wrapMode: Text.Wrap; text: page.notice; color: Theme.highlightColor }
        }
        VerticalScrollDecorator {}
    }
}

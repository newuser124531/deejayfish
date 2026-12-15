// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
DeejayPage {
    id: page
    property bool completed: false
    Component.onCompleted: completed = true
    SilicaFlickable {
        anchors.fill: parent
        anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0
        contentHeight: col.height+Theme.paddingLarge; clip: true
        MusicMenu { canRefresh: false; onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml")) }
        Column {
            id: col; width: parent.width; spacing: Theme.paddingMedium
            PageHeader { title: I18n.t(engine.uiLanguage,"Casting") }
            TextSwitch { text: "Enable casting"; checked: engine.castEnabled; automaticCheck: false; onClicked: engine.setCastEnabled(!engine.castEnabled) }
            Label { x:Theme.horizontalPageMargin; width:parent.width-2*x; text:"Use trusted private Wi-Fi only. The receiver fetches current audio over temporary unencrypted HTTP. Online verification is required. Google may collect receiver usage data."; wrapMode:Text.Wrap; color:Theme.secondaryColor; font.pixelSize:Theme.fontSizeSmall }
            SectionHeader { text:"Receiver" }
            ComboBox { id: protocol; label: "Protocol"; enabled:!engine.casting&&!engine.castBusy; menu:ContextMenu {MenuItem{text:"Chromecast"} MenuItem{text:"DLNA / UPnP"}} onCurrentIndexChanged: { if (page.completed) { consent.checked=false; address.text="" } } }
            TextField { id:address; width:parent.width; label:protocol.currentIndex===0?"Receiver IPv4 address":"AVTransport control URL"; placeholderText:protocol.currentIndex===0?"Private LAN address":"http://private-IP:port/control-path"; onTextChanged: { if (page.completed) consent.checked=false } enabled:engine.castEnabled&&!engine.casting&&!engine.castBusy; inputMethodHints:Qt.ImhNoPredictiveText }
            Button { anchors.horizontalCenter:parent.horizontalCenter; text:"Read certificate"; visible:protocol.currentIndex===0; enabled:engine.castEnabled&&!engine.casting&&!engine.castBusy&&address.text.length>0; onClicked:engine.probeCast(address.text) }
            Label { x:Theme.horizontalPageMargin;width:parent.width-2*x; visible:protocol.currentIndex===0&&engine.castFingerprint.length>0; text:engine.castFingerprint; wrapMode:Text.WrapAnywhere; font.pixelSize:Theme.fontSizeExtraSmall; color:Theme.secondaryColor }
            Label { x:Theme.horizontalPageMargin;width:parent.width-2*x;visible:protocol.currentIndex===0;text:"Verify the fingerprint independently before connecting.";wrapMode:Text.Wrap;color:Theme.secondaryColor;font.pixelSize:Theme.fontSizeSmall }
            TextField { id:pin; width:parent.width; visible:protocol.currentIndex===0; label:"Verified SHA-256 fingerprint"; placeholderText:"64 hexadecimal characters"; enabled:engine.castEnabled&&!engine.casting&&!engine.castBusy; inputMethodHints:Qt.ImhNoPredictiveText; onTextChanged: { if (page.completed) consent.checked=false } }
            TextSwitch { id:consent; text:protocol.currentIndex===0?"I verified the fingerprint and trust this network":"I trust this receiver and local network"; description:protocol.currentIndex===0?"":"DLNA control and audio are not encrypted or authenticated. Supply the receiver’s exact AVTransport v1 control URL."; enabled:!engine.casting&&!engine.castBusy }
            Button { anchors.horizontalCenter:parent.horizontalCenter; text:"Cast music queue"; enabled:engine.castEnabled&&!engine.casting&&!engine.castBusy&&consent.checked&&engine.connected&&engine.premium&&!engine.liveRadio&&!!engine.current.id; onClicked:if(protocol.currentIndex===0)engine.startCast(address.text,pin.text);else engine.startDLNA(address.text) }
            BusyIndicator { anchors.horizontalCenter:parent.horizontalCenter; running:engine.castBusy; visible:running; size:BusyIndicatorSize.Medium }
            SectionHeader { text:I18n.t(engine.uiLanguage,"Playback") }
            Artwork { anchors.horizontalCenter:parent.horizontalCenter; width:Math.min(parent.width/2,Theme.itemSizeLarge*2); height:width; artworkUrl:engine.current.artworkUrl||""; networkAllowed:engine.connected }
            Label { x:Theme.horizontalPageMargin;width:parent.width-2*x;text:engine.current.name||"Select a song first";wrapMode:Text.Wrap; horizontalAlignment:Text.AlignHCenter }
            Label { x:Theme.horizontalPageMargin;width:parent.width-2*x;text:engine.castStatus;wrapMode:Text.Wrap;color:Theme.secondaryColor }
            Button { anchors.horizontalCenter:parent.horizontalCenter;text:engine.playbackStatus==="Playing"?"Pause receiver":"Resume receiver";enabled:engine.casting&&!engine.castBusy;onClicked:engine.togglePause() }
            Row { anchors.horizontalCenter:parent.horizontalCenter; spacing:Theme.paddingLarge
                IconButton {icon.source:"image://theme/icon-m-previous";enabled:engine.casting&&!engine.castBusy;onClicked:engine.previous()}
                IconButton {icon.source:"image://theme/icon-m-next";enabled:engine.casting&&!engine.castBusy;onClicked:engine.next()}
            }
            Slider { id: receiverVolume; width:parent.width; minimumValue:0;maximumValue:1;stepSize:0.05;value:0.5;label:"Receiver volume";visible:engine.casting&&!engine.castingDLNA;enabled:!engine.castBusy }
            Button {anchors.horizontalCenter:parent.horizontalCenter;visible:engine.casting&&!engine.castingDLNA;text:"Set receiver volume";enabled:!engine.castBusy;onClicked:engine.setVolume(receiverVolume.value)}
            Button { anchors.horizontalCenter:parent.horizontalCenter;text:"Disconnect";enabled:engine.casting;onClicked:engine.stopCast() }
            Button { anchors.horizontalCenter:parent.horizontalCenter;text:I18n.t(engine.uiLanguage,"Back");onClicked:pageStack.pop() }
        }
        VerticalScrollDecorator {}
    }
}

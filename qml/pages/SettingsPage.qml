// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property string section: ""
    property string notice: ""
    Timer { id: noticeTimer; interval: 6000; onTriggered: page.notice="" }
    Connections { target: engine; onMessageChanged: if(page.status===PageStatus.Active && engine.message.length){page.notice=engine.message;noticeTimer.restart()} }
    function openSection(key) { if(!pageStack.busy)pageStack.push(Qt.resolvedUrl("SettingsPage.qml"),{section:key}) }
    MiniPlayer { id: mini; width: parent.width; anchors.bottom: parent.bottom; onOpenPlayer: pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")) }
    SilicaFlickable {
        anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mini.top; clip: true; contentHeight: col.height + Theme.paddingLarge
        MusicMenu { onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml")) }
        Column {
            id: col; width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale
            PageHeader { title: ({appearance:"Appearance",playback:"Playback",downloads:"Downloads",profiles:"Profiles",casting:"Casting",about:"About"})[page.section] || "Settings" }
            Column { width: parent.width; spacing: Theme.paddingSmall; visible: page.section === ""
                SectionHeader { text: "Experience" }
                ActionRow { title: "Appearance"; subtitle: "Theme, text and spacing"; glyph: "icon-m-setting"; onClicked: page.openSection("appearance") }
                ActionRow { title: "Playback"; subtitle: "Quality, gapless and buffering"; glyph: "icon-m-play"; onClicked: page.openSection("playback") }
                ActionRow { title: "Downloads"; subtitle: "Quality and storage"; glyph: "icon-m-transfer"; onClicked: page.openSection("downloads") }
                SectionHeader { text: "Account and services" }
                ActionRow { title: "Profiles"; subtitle: "Manage your account"; glyph: "icon-m-people"; onClicked: page.openSection("profiles") }
                ActionRow { title: "Casting"; subtitle: "Chromecast and DLNA"; glyph: "icon-m-service-devices"; onClicked: pageStack.push(Qt.resolvedUrl("CastPage.qml")) }
                ActionRow { title: "About"; subtitle: "Version and licences"; glyph: "icon-m-document"; onClicked: page.openSection("about") }
            }
            Column { width: parent.width; spacing: Theme.paddingSmall; visible: page.section === "appearance"
            Rectangle { x: Theme.horizontalPageMargin; width: parent.width-2*x; height: preview.height+2*Theme.paddingMedium; radius: Theme.paddingMedium; color: Theme.rgba(Theme.primaryColor,0.07)
                Column { id: preview; x: Theme.paddingMedium; y: Theme.paddingMedium; width: parent.width-2*x; spacing: Theme.paddingSmall*engine.uiDensityScale
                    Label { width: parent.width; text: "Preview"; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
                    LibraryTile { width: parent.width; title: "Favourite songs"; subtitle: "Your library"; glyph: "icon-m-like"; enabled: false }
                }
            }
            ComboBox { label: "Background"; currentIndex: engine.uiPlainBackground; menu: ContextMenu {
                MenuItem { text: "Ambience"; onClicked: engine.setAppearance("uiPlainBackground",0) }
                MenuItem { text: "Plain"; onClicked: engine.setAppearance("uiPlainBackground",1) }
            } }
            TextSwitch { text: "Purple accent"; checked: engine.purpleAccent; automaticCheck: false; onClicked: engine.setPurpleAccent(!engine.purpleAccent) }
            TextSwitch { text: "Album grid"; checked: engine.albumGrid; automaticCheck: false; onClicked: engine.setAlbumGrid(!engine.albumGrid) }
            ComboBox {
                label: "Text size"; currentIndex: engine.uiTextSize
                menu: ContextMenu {
                    MenuItem { text: "Small"; onClicked: engine.setAppearance("uiTextSize",0) }
                    MenuItem { text: "Medium"; onClicked: engine.setAppearance("uiTextSize",1) }
                    MenuItem { text: "Large"; onClicked: engine.setAppearance("uiTextSize",2) }
                }
            }
            ComboBox {
                label: "Spacing"; currentIndex: engine.uiDensity
                menu: ContextMenu {
                    MenuItem { text: "Compact"; onClicked: engine.setAppearance("uiDensity",0) }
                    MenuItem { text: "Balanced"; onClicked: engine.setAppearance("uiDensity",1) }
                    MenuItem { text: "Comfortable"; onClicked: engine.setAppearance("uiDensity",2) }
                }
            }
            ComboBox {
                label: "Icon size"; currentIndex: engine.uiIconSize
                menu: ContextMenu {
                    MenuItem { text: "Small"; onClicked: engine.setAppearance("uiIconSize",0) }
                    MenuItem { text: "Medium"; onClicked: engine.setAppearance("uiIconSize",1) }
                    MenuItem { text: "Large"; onClicked: engine.setAppearance("uiIconSize",2) }
                }
            }
            ActionRow { title: "Reset size and spacing"; glyph: "icon-m-refresh"; navigate: false; onClicked: { engine.setAppearance("uiTextSize",1);engine.setAppearance("uiDensity",1);engine.setAppearance("uiIconSize",1) } }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: Theme.secondaryColor; text: "Text, icon and spacing settings apply across profiles." }
            }
            Column { width: parent.width; spacing: Theme.paddingSmall; visible: page.section === "playback"
            SectionHeader { text: "Audio quality" }
            ComboBox {
                label: "Streaming quality"; currentIndex: engine.quality
                menu: ContextMenu {
                    MenuItem { text: "Standard"; onClicked: if(engine.quality!==0)engine.setQuality(0) }
                    MenuItem { text: "High quality"; onClicked: if(engine.quality!==1)engine.setQuality(1) }
                    MenuItem { text: "Lossless FLAC"; onClicked: if(engine.quality!==2)engine.setQuality(2) }
                }
            }
            TextSwitch { text: "Gapless playback"; checked: engine.gapless; automaticCheck: false; onClicked: engine.setGapless(!engine.gapless) }
            ActionRow { title: "Sleep timer"; subtitle: engine.sleepSeconds>0?engine.timeLabel(engine.sleepSeconds*1000)+" remaining":"Off"; glyph: "icon-m-timer";onClicked:pageStack.push(Qt.resolvedUrl("SleepPage.qml"))}
            SectionHeader { text: "Buffering" }
            ComboBox { label: "Preload tracks"; currentIndex: engine.bufferMode; menu: ContextMenu { MenuItem { text: "Off"; onClicked: engine.setBufferMode(0) } MenuItem { text: "Next track"; onClicked: engine.setBufferMode(1) } MenuItem { text: "Next three tracks"; onClicked: engine.setBufferMode(2) } MenuItem { text: "Up to 15 minutes"; onClicked: engine.setBufferMode(3) } } }
            TextSwitch { text: "Buffer only on Wi-Fi"; checked: engine.bufferWifiOnly; automaticCheck: false; onClicked: engine.setBufferWifiOnly(!engine.bufferWifiOnly) }
            Label { x:Theme.horizontalPageMargin; width:parent.width-2*x; wrapMode:Text.Wrap; text:engine.bufferStatus; visible: engine.bufferMode>0 && engine.bufferStatus.length>0; color:Theme.secondaryColor }
            }
            Column { width: parent.width; spacing: Theme.paddingSmall; visible: page.section === "downloads"
            SectionHeader { text: "Offline storage" }
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;text:engine.storageSummary;wrapMode:Text.Wrap;color:Theme.secondaryColor}

            ActionRow { title: "Download queue"; subtitle: engine.downloadQueue.length+" remaining"; glyph: "icon-m-transfer"; visible: engine.localDataUnlocked; onClicked: pageStack.push(Qt.resolvedUrl("DownloadQueuePage.qml")) }
            ComboBox { label: "Download quality"; currentIndex: engine.downloadQuality+1; menu: ContextMenu { MenuItem { text: "Same as streaming"; onClicked: engine.setDownloadQuality(-1) } MenuItem { text: "Standard"; onClicked: engine.setDownloadQuality(0) } MenuItem { text: "High quality"; onClicked: engine.setDownloadQuality(1) } MenuItem { text: "Lossless FLAC"; onClicked: engine.setDownloadQuality(2) } } }
            TextSwitch { text: "Download over Wi-Fi only"; checked: engine.wifiOnly; automaticCheck: false; onClicked: engine.setWifiOnly(!engine.wifiOnly) }
            TextSwitch { text: "Update downloaded playlists"; description: "Keep saved tracks when playlists change"; checked: engine.autoUpdatePlaylists; automaticCheck: false; onClicked: engine.setAutoUpdatePlaylists(!engine.autoUpdatePlaylists) }
            ActionRow { title: "Check playlists now"; glyph: "icon-m-refresh"; navigate: false; enabled: engine.connected&&engine.autoUpdatePlaylists&&!engine.downloading; onClicked: engine.updateDownloadedPlaylists() }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; text: "Offline access: up to 30 days after verification. Cache capacity changes apply after restart."; color: Theme.secondaryColor }
            TextField { id: budget; width: parent.width; label: "Cache capacity (MiB, 256–32768)"; text: String(engine.cacheMB); inputMethodHints: Qt.ImhDigitsOnly }
            ActionRow { title: "Set cache capacity"; glyph: "icon-m-accept"; navigate: false; onClicked: { var n=Number(budget.text); if(n>=256 && n<=32768) engine.setCacheMB(n) } }
            ActionRow { title: "Manage storage"; glyph: "icon-m-storage";visible:engine.localDataUnlocked;onClicked:pageStack.push(Qt.resolvedUrl("StoragePage.qml")) }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: engine.localDataUnlocked; text: engine.offline.length+" tracks saved"; color: Theme.secondaryColor }
            ActionRow { title: "Clear offline cache"; glyph: "icon-m-delete"; destructive: true; visible: engine.localDataUnlocked; onClicked: pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"clear"}) }
            }
            Column { width: parent.width; spacing: Theme.paddingSmall; visible: page.section === "about"
            Image { anchors.horizontalCenter: parent.horizontalCenter; width: Theme.itemSizeLarge; height: width; source: Qt.resolvedUrl("../assets/deejayfish.png"); fillMode: Image.PreserveAspectFit }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: "DeejayFish · 1.0.0 · Unofficial client"; font.pixelSize: Theme.fontSizeMedium*engine.uiTextScale; wrapMode: Text.Wrap }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; color: Theme.secondaryColor; text: "DeejayFish is an independent, unofficial Deezer client for Sailfish OS, designed for a native listening experience similar to the official mobile apps. An active Deezer subscription is required for full playback and offline listening. Saved music is retained in an encrypted cache and cannot be exported through the app. No music is supplied or distributed. Not affiliated with, endorsed by or authorised by Deezer. Use is subject to applicable law and Deezer terms. All trademarks and media rights belong to their owners." }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; color: Theme.secondaryColor; text: "AGPL-3.0 · Powered by OpenDeezer · MIT bootstrap"; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
            SectionHeader { text: "System integration" }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; text: engine.mprisAvailable ? "Lock-screen and headphone controls available." : "System media controls unavailable." }
            }
            Column { width: parent.width; spacing: Theme.paddingSmall; visible: page.section === "profiles"
            ActionRow { visible: engine.connected||engine.linkedProfile; title: "Switch profile"; glyph: "icon-m-people"; onClicked: pageStack.push(Qt.resolvedUrl("FamilyProfilesPage.qml")) }
            ActionRow { title: "Sign out"; glyph: "icon-m-redirect"; destructive: true; visible: engine.savedSession||engine.connected; onClicked: pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"logout"}) }
            ActionRow { title: engine.savedSession?"Connect to Deezer":"Sign in"; visible: !engine.connected&&!engine.linkedProfile; enabled: engine.configured&&!engine.connecting; glyph: "icon-m-person"; onClicked: {if(engine.savedSession)engine.restoreSession();else pageStack.push(Qt.resolvedUrl("LoginPage.qml"))} }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.notice.length>0; text: page.notice; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; wrapMode: Text.Wrap; color: Theme.highlightColor }
        }
        VerticalScrollDecorator {}
    }
}

// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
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
            PageHeader { title: I18n.t(engine.uiLanguage,({appearance:"Appearance",playback:"Playback",downloads:"Downloads",profiles:"Accounts and profiles",privacy:"Privacy",links:"Link handling",about:"About and tools",casting:"Casting"})[page.section] || "Settings") }
            Loader { width: parent.width; active: page.section === ""; visible: active; sourceComponent: Component { Column { width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                ActionRow { title: I18n.t(engine.uiLanguage,"Accounts and profiles"); subtitle: engine.connected?String(engine.account.name||""):""; glyph: "icon-m-people"; onClicked: page.openSection("profiles") }
                SectionHeading { text: I18n.t(engine.uiLanguage,"Experience") }
                ActionRow { title: I18n.t(engine.uiLanguage,"Appearance"); glyph: "icon-m-setting"; onClicked: page.openSection("appearance") }
                ActionRow { title: I18n.t(engine.uiLanguage,"Playback"); glyph: "icon-m-play"; onClicked: page.openSection("playback") }
                ActionRow { title: I18n.t(engine.uiLanguage,"Downloads"); glyph: "icon-m-transfer"; onClicked: page.openSection("downloads") }
                SectionHeading { text: I18n.t(engine.uiLanguage,"Services and privacy") }
                ActionRow { title: I18n.t(engine.uiLanguage,"Privacy"); glyph: "icon-m-lock"; onClicked: page.openSection("privacy") }
                ActionRow { title: I18n.t(engine.uiLanguage,"Link handling"); glyph: "icon-m-link"; onClicked: page.openSection("links") }
                ActionRow { title: I18n.t(engine.uiLanguage,"Casting"); subtitle: I18n.t(engine.uiLanguage,"Experimental"); glyph: "icon-m-service-devices"; onClicked: pageStack.push(Qt.resolvedUrl("CastPage.qml")) }
                ActionRow { title: I18n.t(engine.uiLanguage,"About and tools"); glyph: "icon-m-about"; onClicked: page.openSection("about") }
            } } }
            Loader { width: parent.width; active: page.section === "appearance"; visible: active; sourceComponent: Component { Column { width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
            ActionRow { title: I18n.t(engine.uiLanguage,"Languages"); subtitle: I18n.languageName(engine.uiLanguage); glyph: "icon-m-setting"; onClicked: pageStack.push(Qt.resolvedUrl("LanguagePage.qml")) }
            Rectangle { x: Theme.horizontalPageMargin; width: parent.width-2*x; height: preview.height+2*Theme.paddingMedium; radius: Theme.paddingMedium; color: Theme.rgba(Theme.primaryColor,0.07)
                Column { id: preview; x: Theme.paddingMedium; y: Theme.paddingMedium; width: parent.width-2*x; spacing: Theme.paddingSmall*engine.uiDensityScale
                    Label { width: parent.width; text: I18n.t(engine.uiLanguage,"Preview"); color: Theme.highlightColor; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
                    LibraryTile { width: parent.width; title: I18n.t(engine.uiLanguage,"Songs in library"); subtitle: I18n.t(engine.uiLanguage,"Your library"); glyph: "icon-m-like"; enabled: false }
                }
            }
            ComboBox { label: I18n.t(engine.uiLanguage,"Background"); currentIndex: engine.uiPlainBackground; menu: ContextMenu {
                MenuItem { text: I18n.t(engine.uiLanguage,"Ambience"); onClicked: engine.setAppearance("uiPlainBackground",0) }
                MenuItem { text: I18n.t(engine.uiLanguage,"Plain"); onClicked: engine.setAppearance("uiPlainBackground",1) }
            } }
            TextSwitch { text: I18n.t(engine.uiLanguage,"Purple accent"); checked: engine.purpleAccent; automaticCheck: false; onClicked: engine.setPurpleAccent(!engine.purpleAccent) }
            TextSwitch { text: I18n.t(engine.uiLanguage,"Album grid"); checked: engine.albumGrid; automaticCheck: false; onClicked: engine.setAlbumGrid(!engine.albumGrid) }
            ComboBox {
                label: I18n.t(engine.uiLanguage,"Text size"); currentIndex: engine.uiTextSize
                menu: ContextMenu {
                    MenuItem { text: I18n.t(engine.uiLanguage,"Small"); onClicked: engine.setAppearance("uiTextSize",0) }
                    MenuItem { text: I18n.t(engine.uiLanguage,"Medium"); onClicked: engine.setAppearance("uiTextSize",1) }
                    MenuItem { text: I18n.t(engine.uiLanguage,"Large"); onClicked: engine.setAppearance("uiTextSize",2) }
                }
            }
            ComboBox {
                label: I18n.t(engine.uiLanguage,"Spacing"); currentIndex: engine.uiDensity
                menu: ContextMenu {
                    MenuItem { text: I18n.t(engine.uiLanguage,"Compact"); onClicked: engine.setAppearance("uiDensity",0) }
                    MenuItem { text: I18n.t(engine.uiLanguage,"Balanced"); onClicked: engine.setAppearance("uiDensity",1) }
                    MenuItem { text: I18n.t(engine.uiLanguage,"Comfortable"); onClicked: engine.setAppearance("uiDensity",2) }
                }
            }
            ComboBox {
                label: I18n.t(engine.uiLanguage,"Icon size"); currentIndex: engine.uiIconSize
                menu: ContextMenu {
                    MenuItem { text: I18n.t(engine.uiLanguage,"Small"); onClicked: engine.setAppearance("uiIconSize",0) }
                    MenuItem { text: I18n.t(engine.uiLanguage,"Medium"); onClicked: engine.setAppearance("uiIconSize",1) }
                    MenuItem { text: I18n.t(engine.uiLanguage,"Large"); onClicked: engine.setAppearance("uiIconSize",2) }
                }
            }
            ActionRow { title: I18n.t(engine.uiLanguage,"Reset size and spacing"); glyph: "icon-m-refresh"; navigate: false; onClicked: { engine.setAppearance("uiTextSize",1);engine.setAppearance("uiDensity",1);engine.setAppearance("uiIconSize",1) } }

            } } }
            Loader { width: parent.width; active: page.section === "playback"; visible: active; sourceComponent: Component { Column { width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
            
            ComboBox {
                label: I18n.t(engine.uiLanguage,"Streaming quality"); currentIndex: engine.quality
                menu: ContextMenu {
                    MenuItem { text: I18n.t(engine.uiLanguage,"Standard"); onClicked: if(engine.quality!==0)engine.setQuality(0) }
                    MenuItem { text: I18n.t(engine.uiLanguage,"High quality"); onClicked: if(engine.quality!==1)engine.setQuality(1) }
                    MenuItem { text: I18n.t(engine.uiLanguage,"Lossless FLAC"); onClicked: if(engine.quality!==2)engine.setQuality(2) }
                }
            }
            TextSwitch { text: I18n.t(engine.uiLanguage,"Gapless playback"); checked: engine.gapless; automaticCheck: false; onClicked: engine.setGapless(!engine.gapless) }
            ActionRow { title: I18n.t(engine.uiLanguage,"Sleep timer"); subtitle: engine.sleepSeconds>0?engine.timeLabel(engine.sleepSeconds*1000)+" remaining":"Off"; glyph: "icon-m-timer";onClicked:pageStack.push(Qt.resolvedUrl("SleepPage.qml"))}
            SectionHeader { text: I18n.t(engine.uiLanguage,"Buffering") }
            ComboBox { label: I18n.t(engine.uiLanguage,"Preload tracks"); currentIndex: engine.bufferMode; menu: ContextMenu { MenuItem { text: I18n.t(engine.uiLanguage,"Off"); onClicked: engine.setBufferMode(0) } MenuItem { text: I18n.t(engine.uiLanguage,"Next track"); onClicked: engine.setBufferMode(1) } MenuItem { text: I18n.t(engine.uiLanguage,"Next three tracks"); onClicked: engine.setBufferMode(2) } MenuItem { text: I18n.t(engine.uiLanguage,"Up to 15 minutes"); onClicked: engine.setBufferMode(3) } } }
            TextSwitch { text: I18n.t(engine.uiLanguage,"Buffer only on Wi-Fi"); checked: engine.bufferWifiOnly; automaticCheck: false; onClicked: engine.setBufferWifiOnly(!engine.bufferWifiOnly) }
            Label { x:Theme.horizontalPageMargin; width:parent.width-2*x; wrapMode:Text.Wrap; text:engine.bufferStatus; visible: engine.bufferMode>0 && engine.bufferStatus.length>0; color:Theme.secondaryColor }
            } } }
            Loader { width: parent.width; active: page.section === "downloads"; visible: active; sourceComponent: Component { Column { width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
            
            

            ActionRow { title: I18n.t(engine.uiLanguage,"Download queue"); subtitle: engine.downloadQueue.length+" remaining"; glyph: "icon-m-transfer"; visible: engine.localDataUnlocked; onClicked: pageStack.push(Qt.resolvedUrl("DownloadQueuePage.qml")) }
            ComboBox { label: I18n.t(engine.uiLanguage,"Download quality"); currentIndex: engine.downloadQuality+1; menu: ContextMenu { MenuItem { text: I18n.t(engine.uiLanguage,"Same as streaming"); onClicked: engine.setDownloadQuality(-1) } MenuItem { text: I18n.t(engine.uiLanguage,"Standard"); onClicked: engine.setDownloadQuality(0) } MenuItem { text: I18n.t(engine.uiLanguage,"High quality"); onClicked: engine.setDownloadQuality(1) } MenuItem { text: I18n.t(engine.uiLanguage,"Lossless FLAC"); onClicked: engine.setDownloadQuality(2) } } }
            TextSwitch { text: I18n.t(engine.uiLanguage,"Download over Wi-Fi only"); checked: engine.wifiOnly; automaticCheck: false; onClicked: engine.setWifiOnly(!engine.wifiOnly) }
            TextSwitch { text: I18n.t(engine.uiLanguage,"Update downloaded playlists"); checked: engine.autoUpdatePlaylists; automaticCheck: false; onClicked: engine.setAutoUpdatePlaylists(!engine.autoUpdatePlaylists) }
            ActionRow { title: I18n.t(engine.uiLanguage,"Check playlists now"); glyph: "icon-m-refresh"; navigate: false; enabled: engine.connected&&engine.autoUpdatePlaylists&&!engine.downloading; onClicked: engine.updateDownloadedPlaylists() }

            TextField { id: budget; width: parent.width; label: "Cache capacity (MiB, 256–32768)"; text: String(engine.cacheMB); inputMethodHints: Qt.ImhDigitsOnly }
            ActionRow { title: "Set cache capacity"; glyph: "icon-m-accept"; navigate: false; onClicked: { var n=Number(budget.text); if(n>=256 && n<=32768) engine.setCacheMB(n) } }
            ActionRow { title: I18n.t(engine.uiLanguage,"Manage storage"); glyph: "icon-m-storage";visible:engine.localDataUnlocked;onClicked:pageStack.push(Qt.resolvedUrl("StoragePage.qml")) }

            ActionRow { title: I18n.t(engine.uiLanguage,"Clear offline cache"); glyph: "icon-m-delete"; destructive: true; visible: engine.localDataUnlocked; onClicked: pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"clear"}) }
            } } }
            Loader { width: parent.width; active: page.section === "profiles"; visible: active; sourceComponent: Component { Column { width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
            ActionRow { visible: engine.connected||engine.linkedProfile; title: I18n.t(engine.uiLanguage,"Switch profile"); glyph: "icon-m-people"; onClicked: pageStack.push(Qt.resolvedUrl("FamilyProfilesPage.qml")) }
            ActionRow { title: I18n.t(engine.uiLanguage,"Sign out"); glyph: "icon-m-redirect"; destructive: true; visible: engine.savedSession||engine.connected; onClicked: pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"logout"}) }
            ActionRow { title: engine.savedSession?"Connect to Deezer":I18n.t(engine.uiLanguage,"Sign in"); visible: !engine.connected&&!engine.linkedProfile; enabled: engine.configured&&!engine.connecting; glyph: "icon-m-person"; onClicked: {if(engine.savedSession)engine.restoreSession();else pageStack.push(Qt.resolvedUrl("LoginPage.qml"))} }
            } } }
            Loader { width: parent.width; active: page.section === "privacy"; visible: active; sourceComponent: Component { Column { width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                TextSwitch { text: I18n.t(engine.uiLanguage,"Save local listening history"); checked: engine.historyEnabled; automaticCheck: false; enabled: engine.localDataUnlocked; onClicked: engine.setHistoryEnabled(!engine.historyEnabled) }
                ActionRow { title: I18n.t(engine.uiLanguage,"Clear local history"); destructive: true; glyph: "icon-m-delete"; enabled: engine.localDataUnlocked&&engine.recent.length>0; onClicked: pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"clearHistory"}) }
                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: I18n.t(engine.uiLanguage,"These controls affect this device only, not Deezer's listening history."); color: Theme.secondaryColor; wrapMode: Text.Wrap; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale }
            } } }
            Loader { width: parent.width; active: page.section === "links"; visible: active; sourceComponent: Component { Column { width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                ActionRow { title: I18n.t(engine.uiLanguage,"Open a Deezer link"); glyph: "icon-m-link"; onClicked: pageStack.push(Qt.resolvedUrl("LinkPage.qml")) }
            } } }
            Loader { width: parent.width; active: page.section === "about"; visible: active; sourceComponent: Component { Column { width: parent.width; spacing: Theme.paddingSmall*engine.uiDensityScale/2
                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: "DeejayFish 1.1.2"; font.pixelSize: Theme.fontSizeMedium*engine.uiTextScale }
                ActionRow { title: I18n.t(engine.uiLanguage,"Local audio test"); glyph: "icon-m-play"; onClicked: pageStack.push(Qt.resolvedUrl("DiagnosticPage.qml")) }
                ActionRow { title: I18n.t(engine.uiLanguage,"Pending library changes"); subtitle: String(engine.pendingChanges.length); glyph: "icon-m-transfer"; visible: engine.localDataUnlocked; onClicked: pageStack.push(Qt.resolvedUrl("PendingChangesPage.qml")) }
                ActionRow { title: I18n.t(engine.uiLanguage,"Project repository"); glyph: "icon-m-link"; onClicked: Qt.openUrlExternally("https://github.com/newuser124531/deejayfish") }
            } } }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.notice.length>0; text: page.notice; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; wrapMode: Text.Wrap; color: Theme.highlightColor }
        }
        VerticalScrollDecorator {}
    }
}

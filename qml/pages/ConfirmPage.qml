// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
Dialog {
    property string action: "clear"
    property string playlistId: ""
    property var selection: []
    Column { width: parent.width
        DialogHeader { title: action==="clearHistory"?(I18n.t(engine.uiLanguage,"Clear local history")+"?"):action==="cancelDownloads"?"Cancel pending downloads?":action==="logout"?"Sign out?":action==="clearQueue"?"Clear queue?":action==="removeDownloads"?"Remove downloads?":"Confirm deletion" }
        Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; text: action==="clearHistory"?I18n.t(engine.uiLanguage,"Remove listening history stored on this device? Deezer account history is unchanged."):action==="cancelDownloads"?"Cancel pending transfers? Saved music and playback are unchanged.":action==="clearQueue"?"Keep the current track and clear the rest of the queue? Playlists and downloads are unchanged.":action==="removeDownloads"?"Remove "+selection.length+" saved song(s) from all offline collections? Favourites and playlists are unchanged.":action==="deletePlaylist" ? "Permanently delete this playlist from your account?" : action==="logout" ? "Downloads and library data for all profiles stay on this device. Sign in to the same Deezer account to unlock them again." : "Erase saved music and pending downloads on restart? Other account data is retained." }
    }
    onAccepted: if(action==="clearHistory") engine.clearLocalHistory(); else if(action==="cancelDownloads") engine.cancelDownload(); else if(action==="clearQueue") engine.clearQueue(); else if(action==="logout") engine.forgetSession(); else if(action==="deletePlaylist") engine.editPlaylist("delete",playlistId,""); else if(action==="removeDownloads") engine.removeOffline(selection);else engine.clearOffline()
}

// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
Dialog {
    property string action: "create"; property string playlistId: ""; property var selection: []
    canAccept: (action==="create"?engine.canStageChanges:engine.connected)&&!engine.busy&&titleField.text.trim().length>0&&titleField.text.trim().length<=128
    Column { width: parent.width; spacing: Theme.paddingMedium
        DialogHeader { title: I18n.t(engine.uiLanguage,action==="create"?"Create playlist":"Rename playlist") }
        TextField { id: titleField; width: parent.width; label: I18n.t(engine.uiLanguage,"Playlist name"); placeholderText: label; EnterKey.onClicked: focus=false }
        Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.Wrap; color: Theme.secondaryColor; visible: action==="create"; text: I18n.t(engine.uiLanguage,"Private playlist")+" · "+selection.length }
    }
    onAccepted: {if(action==="create")engine.editPlaylistTracks("create","",titleField.text.trim(),selection);else engine.editPlaylist(action,playlistId,titleField.text.trim())}
}

// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"

Dialog {
    id: dialog
    property string card: ""
    property string cardName: ""
    property string folder: ""
    property var childrenFolders: []
    property int requestToken: -1
    property string errorText: ""
    property bool loaded: false
    property bool writable: false

    readonly property string newFolder: nameField.text.trim()
    readonly property string destination: newFolder.length
                                           ? (folder.length ? folder + "/" + newFolder : newFolder)
                                           : folder
    canAccept: loaded && writable && requestToken < 0 &&
               (!newFolder.length || (newFolder.charAt(0) !== "." && newFolder.indexOf("/") < 0))
    onAccepted: engine.moveOfflineStorage(card, destination)

    function openFolder(path) {
        loaded = false
        errorText = ""
        folder = path
        nameField.text = ""
        childrenFolders = []
        requestToken = engine.requestOfflineStorageFolders(card, folder)
    }
    Component.onCompleted: openFolder(folder)
    Connections {
        target: engine
        onResponse: if (token === dialog.requestToken) {
            dialog.requestToken = -1
            dialog.errorText = result.error || ""
            dialog.childrenFolders = result.folders || []
            dialog.loaded = !dialog.errorText.length
            dialog.writable = result.writable === true
        }
    }
    SilicaListView {
        id: folderList
        anchors.fill: parent
        model: dialog.childrenFolders
        header: Column {
            width: folderList.width
            DialogHeader {
                title: I18n.t(engine.uiLanguage, "Choose download folder")
                acceptText: I18n.t(engine.uiLanguage, "Move downloads")
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * x
                wrapMode: Text.Wrap; textFormat: Text.PlainText
                text: dialog.cardName + " / " + dialog.destination
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * x
                wrapMode: Text.Wrap; color: Theme.secondaryColor
                text: I18n.t(engine.uiLanguage, "Moving storage copies your offline audio. Newuser Deejay D restarts during the move.")
            }
            ActionRow {
                visible: dialog.folder.length > 0
                title: I18n.t(engine.uiLanguage, "Parent folder")
                glyph: "icon-m-folder"
                onClicked: dialog.openFolder(dialog.folder.slice(0, Math.max(0, dialog.folder.lastIndexOf("/"))))
            }
            TextField {
                id: nameField
                width: parent.width
                enabled: dialog.loaded && dialog.writable
                label: I18n.t(engine.uiLanguage, "New folder name")
                placeholderText: label
                maximumLength: 128
            }
            BusyIndicator {
                running: dialog.requestToken >= 0
                visible: running
                anchors.horizontalCenter: parent.horizontalCenter
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * x
                visible: text.length > 0; wrapMode: Text.Wrap
                text: dialog.errorText || (dialog.loaded && !dialog.writable
                    ? I18n.t(engine.uiLanguage, "Choose a writable folder") : "")
            }
        }
        delegate: ActionRow {
            width: folderList.width
            title: modelData
            glyph: "icon-m-folder"
            onClicked: dialog.openFolder(dialog.folder.length ? dialog.folder + "/" + modelData : modelData)
        }
        VerticalScrollDecorator {}
    }
}

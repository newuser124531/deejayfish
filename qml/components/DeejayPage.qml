// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
Page {
    // Plain mode changes only the ordinary page surface, not the system theme.
    Rectangle {
        anchors.fill: parent; z: -1; visible: engine.uiPlainBackground === 1
        color: Theme.colorScheme === Theme.LightOnDark ? Theme.darkPrimaryColor : Theme.lightPrimaryColor
    }
}

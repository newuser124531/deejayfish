// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.1
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
DeejayPage {
    id: page
    property bool editable: engine.ready&&!engine.casting&&!engine.liveRadio&&!engine.current.isEpisode&&engine.queueIndex>=0
    property string notice: ""
    property bool canDrag: editable && engine.queue.length>1
    property int dragSource: -1
    property int dragDestination: -1
    property var dragExpected: ({})
    property real dragY: 0
    property bool dragging: dragSource>=0
    property var moveNextAnchor: null
    function rowAfterMove(row, from, to) {
        if (row === from) return to
        if (from < row && row <= to) return row - 1
        if (to <= row && row < from) return row + 1
        return row
    }
    function captureMoveNextAnchor(from, to) {
        var top = queueView.contentY
        var bottom = top + queueView.height
        var children = queueView.contentItem.children
        var anchor = null
        var movedRowVisible = false
        for (var i = 0; i < children.length; ++i) {
            var item = children[i]
            var row = item.viewportRow
            if (row === undefined || row < 0 || item.y + item.height <= top || item.y >= bottom)
                continue
            if (row === from) {
                movedRowVisible = true
            } else if (!anchor || item.y < top + anchor.offset) {
                anchor = {row: rowAfterMove(row, from, to), offset: item.y - top}
            }
        }
        if (!anchor && movedRowVisible) {
            var neighbour = from + 1 < queueView.count ? from + 1 : from - 1
            anchor = {row: rowAfterMove(neighbour, from, to), offset: 0}
        }
        moveNextAnchor = anchor
    }
    function restoreMoveNextAnchor() {
        var anchor = moveNextAnchor
        moveNextAnchor = null
        if (!anchor || anchor.row < 0 || anchor.row >= queueView.count) return
        queueView.forceLayout()
        queueView.positionViewAtIndex(anchor.row, ListView.Beginning)
        var children = queueView.contentItem.children
        for (var i = 0; i < children.length; ++i) {
            var item = children[i]
            if (item.viewportRow === anchor.row) {
                var low = queueView.originY
                var high = Math.max(low, low + queueView.contentHeight - queueView.height)
                queueView.contentY = Math.max(low, Math.min(high, item.y - anchor.offset))
                return
            }
        }
    }
    function rowAt(y) {
        if(queueView.height<=0)return -1
        return queueView.indexAt(queueView.contentX+queueView.width/2,queueView.contentY+Math.max(1,Math.min(queueView.height-1,y)))
    }
    function beginDrag(y) {
        var i=rowAt(y)
        if(!canDrag||i<0||i===engine.queueIndex||i>=engine.queue.length)return false
        queueView.cancelFlick();dragExpected=engine.queue[i];dragDestination=i;dragY=y;dragSource=i
        return true
    }
    function updateDrag(y) {
        if(!dragging)return
        dragY=y
        var i=rowAt(y)
        if(i>=0)dragDestination=Math.max(0,Math.min(engine.queue.length-1,i))
    }
    function cancelDrag(){dragSource=-1;dragDestination=-1;dragExpected=({})}
    function finishDrag(y) {
        if(!dragging)return
        updateDrag(y)
        var from=dragSource,to=dragDestination,expected=dragExpected,allowed=canDrag
        cancelDrag()
        if(allowed&&from!==to&&to>=0&&from!==engine.queueIndex)engine.moveQueueItem(from,to,expected)
    }
    onCanDragChanged: if(!canDrag)cancelDrag()
    onStatusChanged: {
        if (status !== PageStatus.Active) cancelDrag()
        else if (moveNextAnchor) moveNextRestore.restart()
    }
    Connections { target: engine; onQueueChanged: page.cancelDrag() }
    Connections {
        target: engine
        onQueueMoveNextAboutToChange: {
            page.captureMoveNextAnchor(from, to)
            if (page.moveNextAnchor && page.status === PageStatus.Active) moveNextRestore.restart()
        }
    }
    Timer {
        id: moveNextRestore
        interval: 0
        onTriggered: if (page.status === PageStatus.Active) page.restoreMoveNextAnchor()
    }
    Timer {
        interval: 35; repeat: true; running: page.dragging
        onTriggered: {
            var edge=Math.min(Theme.itemSizeMedium,queueView.height/4), step=Theme.paddingMedium
            var direction=page.dragY<edge?-1:page.dragY>queueView.height-edge?1:0
            if(direction!==0){var low=queueView.originY,high=Math.max(low,low+queueView.contentHeight-queueView.height);queueView.contentY=Math.max(low,Math.min(high,queueView.contentY+direction*step));page.updateDrag(page.dragY)}
        }
    }
    function clearQueue(){pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"),{action:"clearQueue"})}
    MiniPlayer { id: mini; anchors.bottom: parent.bottom; width: parent.width; onOpenPlayer: pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml")) }
    Timer { id: noticeTimer; interval: 5000; onTriggered: page.notice="" }
    Connections { target: engine; onMessageChanged: if(page.status===PageStatus.Active&&engine.message.length){page.notice=engine.message;noticeTimer.restart()} }
    SilicaListView {
        id: queueView; anchors.top: parent.top; anchors.topMargin: Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mini.top; model: engine.queue; clip: true; interactive: !page.dragging
        MusicMenu { queuePage: true; onActionsRequested: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"),{collectionKind:"queue"}) }
        header: Column { width: queueView.width; spacing: Theme.paddingSmall*engine.uiDensityScale
            PageHeader { title: I18n.t(engine.uiLanguage,"Queue") }
            ListItem {
                id: queueHeader; width: parent.width; contentHeight: Theme.itemSizeSmall
                Label { x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter; text: I18n.t(engine.uiLanguage,"Songs")+" · "+engine.queue.length; color: Theme.secondaryColor }
                OverflowButton { anchors.right: parent.right; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; prominent: true; onClicked: queueHeader.openMenu() }
                menu: ContextMenu {
                    MenuItem { text: I18n.t(engine.uiLanguage,"Clear queue"); enabled: page.editable&&engine.queue.length>0; onClicked: page.clearQueue() }
                    MenuItem { text: I18n.t(engine.uiLanguage,"Stop playback"); enabled: !!engine.current.id; onClicked: engine.stop() }
                    MenuItem { text: I18n.t(engine.uiLanguage,"Other actions"); onClicked: pageStack.push(Qt.resolvedUrl("AppActionsPage.qml")) }
                }
            }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: engine.queue.length===0; text: I18n.t(engine.uiLanguage,"Queue is empty"); wrapMode: Text.Wrap; color: Theme.secondaryColor }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: engine.casting; text: "Disconnect the receiver to edit the queue."; wrapMode: Text.Wrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
            Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; visible: page.notice.length>0; text: page.notice; wrapMode: Text.Wrap; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
        }
        delegate: ListItem {
            id: row; width: queueView.width; contentHeight: Math.max(Theme.itemSizeSmall*0.85,(Theme.itemSizeMedium+Theme.paddingSmall)*engine.uiDensityScale,queueWords.implicitHeight+2*Theme.paddingSmall*engine.uiDensityScale,art.height+Theme.paddingSmall*engine.uiDensityScale)
            readonly property int viewportRow: index
            property bool isCurrent: index===engine.queueIndex
            property bool removable: page.editable&&!isCurrent
            property bool movable: page.editable&&!isCurrent
            property real revealWidth: Math.min(width*0.38,Theme.itemSizeLarge*1.6)
            function closeSwipe(){if(slide)slide.x=0}
            function removeTrack(){closeSwipe();engine.removeQueueItem(index,modelData)}
            function songActions(){closeSwipe();pageStack.push(Qt.resolvedUrl("TrackActions.qml"),{track:modelData,entityType:modelData.isEpisode?"episode":"track",offlineSource:engine.offlineMode,sourceQueueRow:index})}
            onRemovableChanged: if(!removable)closeSwipe()
            Connections { target: engine; onQueueChanged: row.closeSwipe() }
            menu: ContextMenu {
                MenuItem { text: I18n.t(engine.uiLanguage,"Move to play next"); enabled: row.movable&&index!==engine.queueIndex+1; onClicked: engine.moveQueueItemNext(index,modelData) }
                MenuItem { text: I18n.t(engine.uiLanguage,"Move up"); enabled: row.movable&&index>0; onClicked: engine.moveQueueItem(index,index-1,modelData) }
                MenuItem { text: I18n.t(engine.uiLanguage,"Move down"); enabled: row.movable&&index<engine.queue.length-1; onClicked: engine.moveQueueItem(index,index+1,modelData) }
                MenuItem { text: I18n.t(engine.uiLanguage,"Remove from queue"); enabled: row.removable; onClicked: row.removeTrack() }
                MenuItem { text: I18n.t(engine.uiLanguage,"Play"); enabled: !engine.castBusy; onClicked: engine.playIndex(index) }
                MenuItem { text: I18n.t(engine.uiLanguage,"Song actions"); visible: !modelData.isLiveRadio; onClicked: row.songActions() }
            }
            Item {
                width: parent.width; height: row.contentHeight; clip: true
                Rectangle { anchors.fill: parent; color: Theme.highlightBackgroundColor; opacity: row.isCurrent?0.12:page.dragging&&index===page.dragSource?0.12:0 }
                Rectangle { width: parent.width-2*Theme.horizontalPageMargin; x: Theme.horizontalPageMargin; height: Math.max(3,Theme.paddingSmall/2); y: page.dragDestination>page.dragSource?parent.height-height:0; color: engine.purpleAccent?"#c5a0ff":Theme.highlightColor; z: 3; visible: page.dragging&&index===page.dragDestination&&page.dragDestination!==page.dragSource }
                Item {
                    id: trackArea; anchors.left: grip.right; anchors.right: more.left; height: parent.height; clip: true
                BackgroundItem {
                    anchors.right: parent.right; width: Math.max(0,-slide.x); height: parent.height; clip: true; visible: slide.x<0; enabled: row.removable; onClicked: row.removeTrack()
                    Rectangle { anchors.fill: parent; color: Theme.highlightBackgroundColor; opacity: 0.45 }
                    Label { anchors.centerIn: parent; text: I18n.t(engine.uiLanguage,"Remove"); font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; color: Theme.primaryColor }
                }
                Item {
                    id: slide; width: parent.width; height: parent.height; opacity: page.dragging&&index===page.dragSource?0.30:1
                    // A leftward swipe reveals, rather than immediately deleting. Vertical flicks remain list scrolling.
                    Artwork { id: art; x: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; width: Math.min(Theme.itemSizeSmall*1.15,Theme.itemSizeSmall*engine.uiDensityScale); height: width; artworkUrl: modelData.artworkUrl || ""; networkAllowed: engine.connected }
                    Label { id: trackDuration; anchors.right: parent.right; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; text: Number(modelData.durationMs)>0?engine.timeLabel(Number(modelData.durationMs)):""; font.pixelSize: Theme.fontSizeExtraSmall*engine.uiTextScale; color: Theme.secondaryColor }
                    Column { id: queueWords; anchors.left: art.right; anchors.leftMargin: Theme.paddingSmall; anchors.right: trackDuration.left; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter
                        Label { width: parent.width; truncationMode: TruncationMode.Fade; text: modelData.name || I18n.t(engine.uiLanguage,"Song"); color: row.isCurrent?Theme.highlightColor:Theme.primaryColor; font.pixelSize: Theme.fontSizeMedium*engine.uiTextScale }
                        Label { width: parent.width; truncationMode: TruncationMode.Fade; text: (row.isCurrent?I18n.t(engine.uiLanguage,"Playing")+" · ":"")+(modelData.artistLine || ""); font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale; color: Theme.secondaryColor }
                    }
                    MouseArea {
                        anchors.fill: parent; drag.target: row.removable?slide:null; drag.axis: Drag.XAxis; drag.minimumX: -row.revealWidth; drag.maximumX: 0
                        property bool moved: false
                        property bool held: false
                        onPressed: {moved=false;held=false}
                        onPositionChanged: if(drag.active)moved=true
                        onReleased: {if(drag.active||moved){moved=true;slide.x=slide.x < -row.revealWidth/3?-row.revealWidth:0}}
                        onCanceled: row.closeSwipe()
                        onClicked: {if(!moved&&!held){if(slide.x<0)row.closeSwipe();else engine.playIndex(index)}}
                        onPressAndHold: {held=true;row.closeSwipe();row.openMenu()}
                    }
                }
                } // trackArea: clip horizontal swipes away from both controls
                Item {
                    id: grip; anchors.left: parent.left; anchors.leftMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; width: Theme.itemSizeSmall; height: width
                    visible: !row.isCurrent&&engine.queue.length>1
                    opacity: page.canDrag?1:0.35
                    Column { anchors.centerIn: parent; spacing: Math.max(3,Theme.paddingSmall/2)
                        Repeater { model: 3; Rectangle { width: Theme.iconSizeSmall*0.60*engine.uiIconScale; height: Math.max(2,Theme.paddingSmall/4); radius: height/2; color: Theme.secondaryColor } }
                    }
                }
                OverflowButton { id: more; anchors.right: parent.right; anchors.rightMargin: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; enabled: !modelData.isLiveRadio; onClicked: row.songActions() }
            }
        }
        VerticalScrollDecorator {}
    }
    // Capture the handle strip only. The rest of the list keeps its normal
    // scrolling, tap, swipe-to-remove and overflow interactions. Keeping the
    // drag area outside delegates permits scrolling past the source row.
    MouseArea {
        id: dragHandleArea; anchors.top: queueView.top; anchors.bottom: queueView.bottom; anchors.left: queueView.left
        anchors.leftMargin: Theme.paddingSmall; width: Theme.itemSizeSmall; z: 5
        enabled: page.canDrag; preventStealing: true
        onPressed: {if(!page.beginDrag(mouse.y))mouse.accepted=false}
        onPositionChanged: if(page.dragging)page.updateDrag(mouse.y)
        onReleased: page.finishDrag(mouse.y)
        onCanceled: page.cancelDrag()
    }
    Rectangle {
        z: 4; visible: page.dragging; x: Theme.horizontalPageMargin; width: page.width-2*x
        height: Theme.itemSizeMedium; y: queueView.y+Math.max(0,Math.min(queueView.height-height,page.dragY-height/2))
        radius: Theme.paddingSmall; color: "#25212b"; border.color: engine.purpleAccent?"#c5a0ff":Theme.highlightColor; border.width: 2
        Artwork { id: dragArt; x: Theme.paddingSmall; anchors.verticalCenter: parent.verticalCenter; width: Theme.itemSizeSmall; height: width; artworkUrl: page.dragExpected.artworkUrl||""; networkAllowed: engine.connected }
        Column { anchors.left: dragArt.right; anchors.leftMargin: Theme.paddingSmall; anchors.right: parent.right; anchors.rightMargin: Theme.paddingMedium; anchors.verticalCenter: parent.verticalCenter
            Label { width: parent.width; truncationMode: TruncationMode.Fade; text: page.dragExpected.name||""; color: "#ffffff"; font.pixelSize: Theme.fontSizeMedium*engine.uiTextScale }
            Label { width: parent.width; truncationMode: TruncationMode.Fade; text: page.dragExpected.artistLine||""; color: "#c8c4ce"; font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale }
        }
    }
}

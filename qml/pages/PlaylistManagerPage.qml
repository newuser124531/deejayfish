// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id:page
    property string playlistId:""
    property var tracks:[]
    property bool owned:false
    property bool complete:false
    property bool privateKnown:false
    property int token:-1
    property bool editing:false
    property string errorText:""
    function load(){if(token>=0||editing)return;errorText="";owned=false;complete=false;privateKnown=false;token=engine.request("playlistDetails",playlistId)}
    function canMove(i,d){if(!owned||!complete||editing||engine.busy||i+d<0||i+d>=tracks.length)return false;var counts={};for(var j=0;j<tracks.length;j++){var k=String(tracks[j].id);counts[k]=(counts[k]||0)+1}if(counts[String(tracks[i].id)]!==1)return false;if(d===-1&&i===1)return true;return counts[String(tracks[d===1?i+1:i-2].id)]===1}
    function move(i,d){if(!canMove(i,d))return;editing=true;engine.movePlaylistTrack(playlistId,String(tracks[i].id),d,tracks)}
    Component.onCompleted:load()
    Connections {target:engine;onResponse:if(token===page.token){page.token=-1;page.errorText=result.error||"";page.owned=result.owned===true;page.tracks=result.tracks||[];page.complete=result.complete===true;page.privateKnown=typeof result["private"]==="boolean";nameField.text=result.name||"";descriptionField.text=result.description||"";privacy.checked=result["private"]===true}
        onPlaylistEditFinished:if(page.editing){page.editing=false;page.load()}
    }
    MiniPlayer {id:mini;width:parent.width;anchors.bottom:parent.bottom;onOpenPlayer:pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"))}
    SilicaFlickable {anchors.top:parent.top;anchors.topMargin:Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0;anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:mini.top;contentHeight:col.height+Theme.paddingLarge;clip:true
        MusicMenu {onRefreshRequested:page.load();onActionsRequested:pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"))}
        Column {id:col;width:parent.width;spacing:Theme.paddingSmall
            PageHeader {title:I18n.t(engine.uiLanguage,"Edit playlist")}
            BusyIndicator {anchors.horizontalCenter:parent.horizontalCenter;running:page.token>=0||page.editing;visible:running;size:BusyIndicatorSize.Medium}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;text:page.errorText||(!page.owned&&page.token<0?"Only your own playlists can be edited here.":"");visible:text.length>0;color:Theme.secondaryColor}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;text:engine.message;color:Theme.secondaryColor;visible:text.length>0}
            TextField {id:nameField;width:parent.width;label:I18n.t(engine.uiLanguage,"Name");enabled:page.owned&&!page.editing}
            TextArea {id:descriptionField;width:parent.width;label:I18n.t(engine.uiLanguage,"Description");enabled:page.owned&&!page.editing}
            TextSwitch {id:privacy;text:I18n.t(engine.uiLanguage,"Private playlist");enabled:page.owned&&page.privateKnown&&!page.editing}
            Button {anchors.horizontalCenter:parent.horizontalCenter;text:I18n.t(engine.uiLanguage,"Save changes");enabled:page.owned&&page.privateKnown&&!page.editing&&!engine.busy&&nameField.text.trim().length>0;onClicked:{page.editing=true;engine.updatePlaylistDetails(page.playlistId,nameField.text,descriptionField.text,privacy.checked)}}
            SectionHeader {text:I18n.t(engine.uiLanguage,"Track order")}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;text:page.complete?"Move songs up or down. Moves involving ambiguous duplicate IDs are disabled. Each move is checked against Deezer after saving.":"Reordering is disabled if the complete playlist (up to 1,000 tracks) cannot be verified."}
            Repeater {model:page.tracks;Item {width:col.width;height:Theme.itemSizeMedium
                Artwork {id:art;x:Theme.horizontalPageMargin;anchors.verticalCenter:parent.verticalCenter;width:Theme.itemSizeSmall;height:width;artworkUrl:modelData.artworkUrl||""}
                Column {anchors.left:art.right;anchors.leftMargin:Theme.paddingSmall;anchors.right:up.left;anchors.verticalCenter:parent.verticalCenter
                    Label {width:parent.width;text:Browse.title(modelData);truncationMode:TruncationMode.Fade;font.pixelSize:Theme.fontSizeSmall;textFormat:Text.PlainText}
                    Label {width:parent.width;text:Browse.subtitle(modelData,"track");truncationMode:TruncationMode.Fade;font.pixelSize:Theme.fontSizeExtraSmall;color:Theme.secondaryColor;textFormat:Text.PlainText}
                }
                IconButton {id:up;anchors.right:down.left;anchors.verticalCenter:parent.verticalCenter;width:Theme.itemSizeSmall;height:width;icon.source:"image://theme/icon-m-up";enabled:page.canMove(index,-1);onClicked:page.move(index,-1)}
                IconButton {id:down;anchors.right:parent.right;anchors.rightMargin:Theme.paddingSmall;anchors.verticalCenter:parent.verticalCenter;width:Theme.itemSizeSmall;height:width;icon.source:"image://theme/icon-m-down";enabled:page.canMove(index,1);onClicked:page.move(index,1)}
            }}
        }
        VerticalScrollDecorator {}
    }
}

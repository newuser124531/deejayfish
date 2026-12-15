// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/BrowseModel.js" as Browse
DeejayPage {
    id: page
    property int configsToken: -1
    property int madeToken: -1
    property int recToken:-1
    property var recommendations:[]
    property var recArtists:[]
    property var recPlaylists:[]
    property string recError:""
    property var moods: []
    property var genres: []
    property var mixes: []
    property string configsError: ""
    property string madeError: ""
    function load(){if(configsToken<0){configsError="";configsToken=engine.request("flowConfigs")}if(madeToken<0){madeError="";madeToken=engine.request("madeForMe")}if(recToken<0){recError="";recToken=engine.request("discover")}}
    function open(kind,item){pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:kind,argument:String(item.id),titleText:Browse.title(item),detailItem:item})}
    Component.onCompleted: load()
    Connections {target: engine; onResponse: {
        if(token===page.configsToken){page.configsToken=-1;page.configsError=result.error||"";page.moods=result.moods||[];page.genres=result.genres||[]}
        if(token===page.recToken){page.recToken=-1;page.recError=result.error||"";page.recommendations=Browse.valid(result.albums||[]);page.recArtists=Browse.valid(result.artists||[]);page.recPlaylists=Browse.valid(result.playlists||[])}
        if(token===page.madeToken){page.madeToken=-1;page.madeError=result.error||"";page.mixes=result.items||[]}
    }}
    MiniPlayer {id: mini; width:parent.width; anchors.bottom:parent.bottom; onOpenPlayer:pageStack.push(Qt.resolvedUrl("NowPlayingPage.qml"))}
    SilicaFlickable {
        anchors.top:parent.top; anchors.topMargin:Screen.hasCutouts && parent.height>=parent.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0; anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:mini.top;clip:true;contentHeight:content.height+Theme.paddingLarge
        MusicMenu {onRefreshRequested:page.load();onActionsRequested:pageStack.push(Qt.resolvedUrl("AppActionsPage.qml"))}
        Column {id:content;width:parent.width;spacing:Theme.paddingMedium
            PageHeader {title:"Discover"}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:"Flow";subtitle:"Your personal continuous mix";glyph:"icon-m-play";featured:true;onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"flow",titleText:"Flow"})}
            BusyIndicator {anchors.horizontalCenter:parent.horizontalCenter;running:page.configsToken>=0||page.madeToken>=0||page.recToken>=0;visible:running;size:BusyIndicatorSize.Medium}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;visible:!!page.configsError;text:"Mood and genre mixes unavailable. Refresh to retry."}
            SectionHeader {text:"Play how you feel";visible:page.moods.length>0}
            Flow {x:Theme.horizontalPageMargin;width:parent.width-2*x;spacing:Theme.paddingSmall
                Repeater {model:page.moods;LibraryTile {width:(parent.width-parent.spacing)/2;title:Browse.title(modelData);subtitle:"Mood mix";glyph:"icon-m-play";onClicked:page.open("flowConfig",modelData)}}
            }
            SectionHeader {text:"Made for you";visible:page.mixes.length>0}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;visible:!!page.madeError;text:"Personal mixes unavailable. Your normal recommendations are still available below."}
            SilicaFlickable {x:Theme.horizontalPageMargin;width:parent.width-2*x;height:page.mixes.length?width*0.49+Theme.itemSizeMedium:0;visible:height>0;contentWidth:mixRow.width;contentHeight:height;flickableDirection:Flickable.HorizontalFlick;clip:true
                Row {id:mixRow;spacing:Theme.paddingMedium
                    Repeater {model:page.mixes;BackgroundItem {width:content.width*0.40;height:width+Theme.itemSizeMedium
                        Artwork {id:art;width:parent.width;height:width;artworkUrl:modelData.artworkUrl||""}
                        Label {anchors.top:art.bottom;width:parent.width;wrapMode:Text.Wrap;maximumLineCount:2;elide:Text.ElideRight;text:Browse.title(modelData);font.pixelSize:Theme.fontSizeSmall;textFormat:Text.PlainText}
                        onClicked:page.open("smartTracklist",modelData)
                    }}
                }
            }
            SectionHeader {text:"Explore by genre";visible:page.genres.length>0}
            Flow {x:Theme.horizontalPageMargin;width:parent.width-2*x;spacing:Theme.paddingSmall
                Repeater {model:page.genres;LibraryTile {width:(parent.width-parent.spacing)/2;title:Browse.title(modelData);subtitle:"Genre mix";glyph:"icon-m-music";onClicked:page.open("flowConfig",modelData)}}
            }
            Repeater { model: [{title:"Recommended albums",kind:"album",items:page.recommendations},{title:"Artists for you",kind:"artist",items:page.recArtists},{title:"Recommended playlists",kind:"playlist",items:page.recPlaylists}]
                delegate: Column {id:shelf; width:content.width;spacing:Theme.paddingSmall;property var group:modelData;visible:group.items.length>0
                    SectionHeader {text:shelf.group.title}
                    SilicaFlickable {x:Theme.horizontalPageMargin;width:parent.width-2*x;height:width*0.49+Theme.itemSizeMedium;contentWidth:shelfRow.width;contentHeight:height;flickableDirection:Flickable.HorizontalFlick;clip:true
                        Row {id:shelfRow;spacing:Theme.paddingMedium
                            Repeater {model:shelf.group.items;BackgroundItem {width:content.width*0.40;height:width+Theme.itemSizeMedium
                                Artwork {id:shelfArt;width:parent.width;height:width;artworkUrl:modelData.artworkUrl||""}
                                Label {anchors.top:shelfArt.bottom;width:parent.width;wrapMode:Text.Wrap;maximumLineCount:2;elide:Text.ElideRight;text:Browse.title(modelData);font.pixelSize:Theme.fontSizeSmall;textFormat:Text.PlainText}
                                onClicked:page.open(shelf.group.kind,modelData)
                            }}
                        }
                    }
                }
            }
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;visible:!!page.recError;text:"Recommendations unavailable; refresh to retry."}
            SectionHeader {text:"Editorial"}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:"Albums of the week";subtitle:"Selections by Deezer editors";glyph:"icon-m-music";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"editorialSelection",argument:"0",titleText:"Albums of the week"})}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:"New releases";subtitle:"Browse by editorial category";glyph:"icon-m-music";onClicked:pageStack.push(Qt.resolvedUrl("EditorialPage.qml"))}
            SectionHeader {text:"More music"}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:"Recommended music";subtitle:"New releases, artists and playlists";glyph:"icon-m-music";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"discover",titleText:"Recommendations"})}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:"Charts";subtitle:"Popular music";glyph:"icon-m-levels";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"charts",titleText:"Charts"})}
        }
        VerticalScrollDecorator {}
    }
}

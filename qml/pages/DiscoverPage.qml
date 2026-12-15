// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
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
        Column {id:content;width:parent.width;spacing:Theme.paddingSmall*engine.uiDensityScale/2
            PageHeader {title:I18n.t(engine.uiLanguage,"Discover")}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:"Flow";glyph:"icon-m-play";featured:true;onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"flow",titleText:"Flow"})}
            BusyIndicator {anchors.horizontalCenter:parent.horizontalCenter;running:page.configsToken>=0||page.madeToken>=0||page.recToken>=0;visible:running;size:BusyIndicatorSize.Medium}
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;visible:!!page.configsError;text:"Mood and genre mixes unavailable. Refresh to retry."}
            SectionHeading {text:I18n.t(engine.uiLanguage,"Play how you feel");visible:page.moods.length>0}
            Flow {x:Theme.horizontalPageMargin;width:parent.width-2*x;spacing:Theme.paddingSmall
                Repeater {model:page.moods;LibraryTile {width:(parent.width-parent.spacing)/2;title:Browse.title(modelData);glyph:"icon-m-play";onClicked:page.open("flowConfig",modelData)}}
            }
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;visible:!!page.madeError;text:"Personal mixes unavailable."}
            HomeShelf { heading: I18n.t(engine.uiLanguage,"Made for you"); type: "playlist"; items: page.mixes; showAll: false; showActions: false; showSubtitle: false; sectionStyle: true; onOpenItem: page.open("smartTracklist",item) }
            SectionHeading {text:I18n.t(engine.uiLanguage,"Explore by genre");visible:page.genres.length>0}
            Flow {x:Theme.horizontalPageMargin;width:parent.width-2*x;spacing:Theme.paddingSmall
                Repeater {model:page.genres;LibraryTile {width:(parent.width-parent.spacing)/2;title:Browse.title(modelData);glyph:"icon-m-music";onClicked:page.open("flowConfig",modelData)}}
            }
            Repeater { model: [{title:I18n.t(engine.uiLanguage,"Recommended albums"),kind:"album",items:page.recommendations},{title:I18n.t(engine.uiLanguage,"Artists for you"),kind:"artist",items:page.recArtists},{title:I18n.t(engine.uiLanguage,"Recommended playlists"),kind:"playlist",items:page.recPlaylists}]
                HomeShelf { heading: modelData.title; type: modelData.kind; items: modelData.items; showAll: false; showActions: false; showSubtitle: false; sectionStyle: true; onOpenItem: page.open(type,item) }
            }
            Label {x:Theme.horizontalPageMargin;width:parent.width-2*x;wrapMode:Text.Wrap;color:Theme.secondaryColor;visible:!!page.recError;text:"Recommendations unavailable; refresh to retry."}
            SectionHeading {text:I18n.t(engine.uiLanguage,"Editorial")}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:I18n.t(engine.uiLanguage,"Albums of the week");glyph:"icon-m-music";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"editorialSelection",argument:"0",titleText:"Albums of the week"})}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:I18n.t(engine.uiLanguage,"New releases");glyph:"icon-m-music";onClicked:pageStack.push(Qt.resolvedUrl("EditorialPage.qml"))}
            SectionHeading {text:I18n.t(engine.uiLanguage,"More music")}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:I18n.t(engine.uiLanguage,"Recommended music");glyph:"icon-m-music";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"discover",titleText:"Recommendations"})}
            LibraryTile {x:Theme.horizontalPageMargin;width:parent.width-2*x;title:I18n.t(engine.uiLanguage,"Charts");glyph:"icon-m-levels";onClicked:pageStack.push(Qt.resolvedUrl("BrowsePage.qml"),{kind:"charts",titleText:"Charts"})}
        }
        VerticalScrollDecorator {}
    }
}

// SPDX-License-Identifier: AGPL-3.0-only
// Pure presentation helpers, deliberately compatible with Qt 5.6's JS engine.
function title(item) { return item.name || item.title || "Untitled" }
function subtitle(item, type) {
    if ((type==="offlineAlbum"||type==="offlineArtist"||type==="offlinePlaylist") && item.trackCount!==undefined) return item.trackCount+(item.trackCount===1?" saved song":" saved songs");
    if (item.artistLine) return item.artistLine;
    if (item.artistName) return item.artistName;
    if (item.artists && item.artists.length) {
        var names=[];
        for (var i=0;i<item.artists.length;i++) if(item.artists[i].name) names.push(item.artists[i].name);
        if(names.length) return names.join(", ");
    }
    if (item.owner) return item.owner;
    if (type==="playlist" && item.trackCount !== undefined) return item.trackCount+" songs";
    if (type==="episode" && item.podcastName) return item.podcastName;
    return type==="track"?"Song":type==="artist"?"Artist":type==="album"?"Album":type==="podcast"?"Podcast":type==="episode"?"Episode":"Playlist";
}
function valid(arr) {
    var out=[];
    if (!arr || !arr.length) return out;
    for(var i=0;i<arr.length;i++) if(arr[i] && arr[i].id!==undefined && arr[i].id!==null && String(arr[i].id).length) out.push(arr[i]);
    return out;
}
function groups(kind,r) {
    var items=r.items || [];
    var tracks=[], artists=[], albums=[], playlists=[], podcasts=[], episodes=[];
    if(kind==="profileArtists"||kind==="localArtists") artists=valid(r.artists||items);
    else if(kind==="profileAlbums") albums=valid(r.albums||items);
    else if(kind==="playlists") playlists=valid(r.playlists||items);
    else if(kind==="podcasts"||kind==="favoritePodcasts") podcasts=valid(r.podcasts||items);
    else if(kind==="episodes") episodes=valid(r.episodes||items);
    else if(kind==="artist") {tracks=valid(r.top||r.tracks||[]); albums=valid(r.albums); artists=valid(r.related);}
    else { tracks=valid(r.tracks||items);artists=valid(r.artists);albums=valid(r.albums);playlists=valid(r.playlists); }
    if(kind==="artist") return [{type:"track",label:"Top songs",items:tracks},{type:"album",label:"Albums",items:albums},{type:"artist",label:"Related artists",items:artists}];
    return [{type:"track",label:kind==="artist"?"Top songs":"Songs",items:tracks},
            {type:"artist",label:kind==="artist"?"Related artists":kind==="discover"?"Artists for you":"Artists",items:artists},
            {type:"album",label:kind==="discover"?"New releases":"Albums",items:albums},{type:"playlist",label:kind==="discover"?"Recommended playlists":"Playlists",items:playlists},
            {type:"podcast",label:"Podcasts",items:podcasts},{type:"episode",label:"Episodes",items:episodes}];
}
function rows(groups,selected,grouped,previewLimit,filter) {
    var result=[]; var needle=(filter||"").trim().toLowerCase();
    for(var g=0;g<groups.length;g++) {
        var group=groups[g]; if(selected!=="all"&&selected!==group.type) continue;
        var matches=[];
        for(var i=0;i<group.items.length;i++) {
            var item=group.items[i];
            if(!needle || (title(item)+" "+subtitle(item,group.type)+" "+(item.artistLine||item.artistName||"")+" "+(item.albumName||"")).toLowerCase().indexOf(needle)>=0) matches.push({type:group.type,item:item,trackIndex:group.type==="track"?i:-1});
        }
        if(!matches.length) continue;
        if(grouped&&selected==="all") result.push({type:"section",label:group.label,category:group.type,count:matches.length,more:previewLimit>0&&matches.length>previewLimit});
        var limit=grouped&&selected==="all"&&previewLimit>0?Math.min(previewLimit,matches.length):matches.length;
        for(var j=0;j<limit;j++) result.push(matches[j]);
    }
    return result;
}
function groupCount(groups,type) {var n=0;for(var i=0;i<groups.length;i++) if(type==="all"||groups[i].type===type)n+=groups[i].items.length;return n;}

// Local deterministic best match. The engine exposes ranked lists per type,
// not a cross-category rank. Exact matches take precedence over partial ones.
function matchScore(item,query) {
    var q=(query||"").trim().toLowerCase(), t=title(item).toLowerCase();
    if(!q) return 0;
    if(t===q)return 100;
    if(t.indexOf(q)===0)return 70;
    if(t.indexOf(q)>=0)return 40;
    if(subtitle(item,"").toLowerCase().indexOf(q)>=0)return 20;
    return 0;
}
function bestMatch(groups,query) {
    var best=null, bestScore=-1;
    var preferred=["artist","album","track","playlist","podcast","episode"];
    for(var p=0;p<preferred.length;p++)for(var g=0;g<groups.length;g++) {
        var group=groups[g];if(group.type!==preferred[p])continue;
        for(var i=0;i<group.items.length;i++) {
            var x=group.items[i], score=matchScore(x,query);
            if(score>bestScore){bestScore=score;best={type:group.type,item:x,trackIndex:group.type==="track"?i:-1,best:true};}
        }
    }
    return best;
}
function searchRows(groups,selected,query) {
    if(selected!=="all")return rows(groups,selected,true,4,"");
    var top=bestMatch(groups,query), out=[];
    if(top){out.push({type:"section",label:"Best match",category:"all",count:0,more:false});out.push(top);}
    var order=["track","album","artist","playlist","podcast","episode"];
    for(var o=0;o<order.length;o++)for(var g=0;g<groups.length;g++) {
        var group=groups[g];if(group.type!==order[o])continue;
        var rr=[];
        for(var i=0;i<group.items.length;i++) {
            var x=group.items[i];if(top&&top.type===group.type&&String(top.item.id)===String(x.id))continue;
            rr.push({type:group.type,item:x,trackIndex:group.type==="track"?i:-1});
        }
        if(!rr.length)continue;
        out.push({type:"section",label:group.label,category:group.type,count:group.items.length,more:true});
        for(var j=0;j<Math.min(3,rr.length);j++)out.push(rr[j]);
    }
    return out;
}
function sortRows(input, mode) {
    var out=input.slice(0);
    if(mode===0)return out;
    out.sort(function(a,b){var x=(mode===2?subtitle(a.item,a.type):title(a.item)).toLowerCase(),y=(mode===2?subtitle(b.item,b.type):title(b.item)).toLowerCase();if(x!==y)return x<y?-1:1;var at=title(a.item).toLowerCase(),bt=title(b.item).toLowerCase();return at<bt?-1:at>bt?1:0;});
    return out;
}
function artistID(item) {
    if(item.artistId)return String(item.artistId);
    if(item.artists&&item.artists.length&&item.artists[0].id)return String(item.artists[0].id);
    return "";
}
function albumID(item) {return item.albumId?String(item.albumId):item.album&&item.album.id?String(item.album.id):"";}
function allSaved(tracks,check) {if(!tracks.length)return false;for(var i=0;i<tracks.length;i++)if(!check(String(tracks[i].id)))return false;return true;}

// Local grouping is based only on metadata for currently verified saved tracks.
// Playlist memberships are recorded when a playlist is explicitly downloaded.
function offlineCollections(tracks) {
    var albums={}, artists={}, playlists={}, albumList=[], artistList=[], playlistList=[];
    function add(map,list,key,name,artist,art,t) {
        var k="$"+key;
        if(!map[k]) {map[k]={id:key,name:name,artistLine:artist,artworkUrl:art,trackIds:[],trackCount:0};list.push(map[k]);}
        map[k].trackIds.push(String(t.id));map[k].trackCount++;if((t.addedAt||0)>(map[k].addedAt||0))map[k].addedAt=t.addedAt;
    }
    for(var i=0;i<tracks.length;i++) {
        var t=tracks[i],aid=albumID(t),an=t.albumName || t.albumTitle || (t.album&&t.album.title) || "";
        if(an||aid) add(albums,albumList,aid?"album:"+aid:"album-name:"+an+":"+subtitle(t,"track"),an||"Saved album",subtitle(t,"track"),t.artworkUrl||"",t);
        var ar=artistID(t), name=subtitle(t,"track");if(ar||name!=="Song")add(artists,artistList,ar?"artist:"+ar:"artist-name:"+name,name,"",t.artworkUrl||"",t);
        var memberships=t.offlinePlaylists||[];
        for(var j=0;j<memberships.length;j++) {
            var m=memberships[j];if(m&&m.id&&m.name)add(playlists,playlistList,"playlist:"+String(m.id),m.name,"Offline playlist",t.artworkUrl||"",t);
        }
    }
    return {albums:albumList,artists:artistList,playlists:playlistList};
}
function offlineTracks(tracks,key,catalogs) {
    var c=offlineCollections(tracks),all=c.albums.concat(c.artists,c.playlists),ids={};
    for(var i=0;i<all.length;i++)if(all[i].id===key) {for(var j=0;j<all[i].trackIds.length;j++)ids["$"+all[i].trackIds[j]]=true;break;}
    var saved=tracks.filter(function(t){return !!ids["$"+String(t.id)];});
    var sequence=key.indexOf("album:")===0&&(catalogs||{})[key.slice(6)];
    if(!sequence||!sequence.length)return saved;
    var byId={}, used={}, ordered=[];
    for(var k=0;k<saved.length;k++)byId["$"+String(saved[k].id)]=saved[k];
    // Preserve the service's complete disc/track sequence, not download dates or titles.
    for(var n=0;n<sequence.length;n++){var id="$"+String(sequence[n]);if(byId[id]){ordered.push(byId[id]);used[id]=true;}}
    for(var m=0;m<saved.length;m++)if(!used["$"+String(saved[m].id)])ordered.push(saved[m]);
    return ordered;
}
// Original positions in the ordered album catalogue, not the visible row index.
// An offline subset keeps gaps; repeated IDs consume successive occurrences.
// An unknown position is 0, never an invented original track number.
function albumTrackPositions(tracks,sequence,online) {
    if(online)return tracks.map(function(t,i){return i+1;});
    var positions={}, consumed={}, seq=sequence||[];
    for(var i=0;i<seq.length;i++) {
        var key="$"+String(seq[i]);
        if(!positions[key])positions[key]=[];
        positions[key].push(i+1);
    }
    return tracks.map(function(t){
        var key="$"+String(t.id), n=consumed[key]||0;
        consumed[key]=n+1;
        return positions[key]&&n<positions[key].length?positions[key][n]:0;
    });
}
function offlineRows(tracks,selected,filter) {
    var c=offlineCollections(tracks),groups=[{type:"offlineAlbum",label:"Albums",items:c.albums},{type:"offlineArtist",label:"Artists",items:c.artists},{type:"offlinePlaylist",label:"Playlists",items:c.playlists},{type:"track",label:"Songs",items:tracks}];
    return rows(groups,selected,selected==="all",0,filter);
}
function downloadSelection(tracks,kind,entity) {
    return tracks.map(function(t) {
        var x={},keys=Object.keys(t);for(var i=0;i<keys.length;i++)x[keys[i]]=t[keys[i]];
        if(kind==="playlist"&&entity.id&&entity.name)x.offlinePlaylists=[{id:String(entity.id),name:entity.name}];
        if(kind==="album"&&entity.id){if(!albumID(x))x.albumId=String(entity.id);if(!x.albumName)x.albumName=title(entity);}
        return x;
    });
}

// Reuse parent album artwork and IDs when its track list omits them.
function withAlbumDefaults(tracks, album, albumId, albumName) {
    var out=[];
    for(var i=0;i<tracks.length;i++) {
        var t={}, keys=Object.keys(tracks[i]);
        for(var j=0;j<keys.length;j++)t[keys[j]]=tracks[i][keys[j]];
        if(!t.artworkUrl)t.artworkUrl=album.artworkUrl||album.cover||album.picture||"";
        if(!t.albumId)t.albumId=String(albumId||album.id||"");
        if(!t.albumName)t.albumName=albumName||title(album);
        if(!artistID(t)&&artistID(album))t.artistId=artistID(album);
        if(!t.artistLine)t.artistLine=album.artistLine||album.artistName||"";
        out.push(t);
    }
    return out;
}
function goHome(stack) {
    var home=stack.find(function(p){return p.objectName==="musicHome";});
    if(home && stack.currentPage!==home)stack.pop(home);
}

// Rows retain the source occurrence index (duplicate song IDs are legal in playlists).
// Only collection lists with an explicit sort/filter use the displayed track order.
function visibleTrackOrder(tracks,rows) {
    var out=[], indices=[];
    for(var i=0;i<rows.length;i++){var r=rows[i],n=r.trackIndex;if(r.type==="track"&&n>=0&&n<tracks.length){out.push(tracks[n]);indices.push(n);}}
    return {tracks:out,indices:indices};
}
// Sort within sections only. Track indices still refer to the original list.
function sortCollectionRows(input,mode,dates,offline,playlist) {
    // Deezer's playlist sequence is authoritative. Reverse only by explicit request.
    if(playlist&&mode===0)return input.slice(0);
    if(playlist&&mode===1)return input.slice(0).reverse();
    var out=[], segment=[]; dates=dates||{};
    function date(r){var v=r.item.addedAt||dates[String(r.item.id)]||0;if(typeof v==="string")v=Date.parse(v);return isFinite(v)?Number(v):0;}
    function flush(){
        var ranked=segment.map(function(r,i){return {r:r,i:i,d:date(r)};});
        ranked.sort(function(a,b){
            if(mode>=2){var x=title(a.r.item).toLowerCase(),y=title(b.r.item).toLowerCase();if(x!==y)return (x<y?-1:1)*(mode===3?-1:1);return a.i-b.i;}
            if(a.d&&b.d&&a.d!==b.d)return (a.d-b.d)*(mode===0?-1:1);
            if(!!a.d!==!!b.d)return a.d?-1:1;
            // Deezer's library order is used if timestamps are not available.
            return (a.i-b.i)*(mode===(offline?0:1)?-1:1);
        });
        for(var j=0;j<ranked.length;j++)out.push(ranked[j].r);segment=[];
    }
    for(var i=0;i<input.length;i++){if(input[i].type==="section"){flush();out.push(input[i]);}else segment.push(input[i]);}flush();return out;
}
function releaseDate(v){if(!v)return "";var m=String(v).match(/^(\d{4})-(\d{2})-(\d{2})(?:T|$)/);if(!m)return String(v);var months=["January","February","March","April","May","June","July","August","September","October","November","December"];var n=Number(m[2]);return n>=1&&n<=12?Number(m[3])+" "+months[n-1]+" "+m[1]:String(v);}
function totalRuntime(tracks){var ms=0;for(var i=0;i<tracks.length;i++){var d=Number(tracks[i].durationMs);if(!isFinite(d)||d<=0)return 0;ms+=d;}return ms;}
function runtimeLabel(ms){var seconds=Math.floor(ms/1000),h=Math.floor(seconds/3600),m=Math.floor(seconds/60)%60,s=seconds%60;return (h?h+" h ":"")+m+" min "+s+" sec";}

// Shelf selection is local, stable for the day, and never fetches collection details.
// Select a bounded, stable Home shelf from the verified profile library only.
// Recent playback gets four slots, recent additions four, and the daily seeded
// shuffle fills the remainder. Missing addition dates retain service order.
function homeShelf(items, recent, type, seed) {
    var library = valid(items), byId = {}, used = {}, out = [], pool = [], i;
    for (i = 0; i < library.length; i++)
        byId["@" + String(library[i].id)] = library[i];

    function add(item) {
        if (!item || used["@" + String(item.id)] || out.length >= 12) return false;
        used["@" + String(item.id)] = true;
        out.push(item);
        return true;
    }

    for (i = 0; i < recent.length && out.length < 4; i++) {
        var track = recent[i];
        var id = type === "album" ? albumID(track) :
                 type === "artist" ? artistID(track) : String(track.homePlaylistId || "");
        add(byId["@" + id]);
        // Include credited collaborators when a track contains their identifiers.
        if (type === "artist" && track.artists) {
            for (var k = 0; k < track.artists.length && out.length < 4; k++)
                if (track.artists[k] && track.artists[k].id)
                    add(byId["@" + String(track.artists[k].id)]);
        }
    }

    var latest = library.map(function(item, index) {
        var date = item.addedAt || 0;
        date = typeof date === "string" ? Date.parse(date) : Number(date);
        return {item: item, index: index, date: isFinite(date) ? date : 0};
    });
    latest.sort(function(a, b) { return b.date - a.date || a.index - b.index; });
    var added = 0;
    for (i = 0; i < latest.length && added < 4; i++)
        if (add(latest[i].item)) added++;

    for (i = 0; i < library.length; i++)
        if (!used["@" + String(library[i].id)]) pool.push(library[i]);
    // Local deterministic PRNG: no reshuffle on page navigation or redraw.
    var state = (Number(seed) || 1) >>> 0;
    for (i = pool.length - 1; i > 0; i--) {
        state = (state * 1664525 + 1013904223) >>> 0;
        var j = state % (i + 1), value = pool[i];
        pool[i] = pool[j];
        pool[j] = value;
    }
    for (i = 0; i < pool.length && out.length < 12; i++) add(pool[i]);
    return out;
}
function playlistPlaybackTracks(tracks,id){
    if(!/^[1-9][0-9]*$/.test(String(id)))return tracks;
    return tracks.map(function(track){var copy={},keys=Object.keys(track);for(var i=0;i<keys.length;i++)copy[keys[i]]=track[keys[i]];copy.homePlaylistId=String(id);return copy;});
}

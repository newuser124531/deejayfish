// Execute the actual offline page handlers with a mock engine. Offline browsing
// must not schedule any album metadata requests, including for legacy albums.
'use strict';
const assert=require('assert'),fs=require('fs'),path=require('path'),vm=require('vm');
const root=path.resolve(__dirname,'..');
const qml=fs.readFileSync(path.join(root,'qml/pages/BrowsePage.qml'),'utf8');
const model=vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(root,'qml/components/BrowseModel.js'),'utf8'),model);
const ctx=vm.createContext({});
function extract(name){
    const start=qml.indexOf('function '+name+'(');assert(start>=0,name);
    let end=qml.indexOf('{',start),depth=1;
    for(++end;depth&&end<qml.length;end++){if(qml[end]==='{')depth++;if(qml[end]==='}')depth--;}
    return qml.slice(start,end);
}
const requests=[];
const offline=[{id:'1',albumId:'42',albumName:'Cached'},{id:'2',albumId:'42',albumName:'Cached'},{id:'3',albumId:'43',albumName:'Unknown'},{id:'4',albumName:'Legacy'}];
const engine={connected:true,offline,offlineAlbumCatalogs:{'42':['2','1']},request(kind,id){requests.push([kind,id]);return requests.length;},refreshOffline(){}};
Object.assign(ctx,{Browse:model,engine,kind:'offline',libraryCollection:false,category:'all',argument:'',detailItem:{},offlineBrowse:true,albumSequence:false,grouped:false,tracks:offline,searchMode:false,requestToken:-1,errorText:'',gridMode:false,localFilter:'',filterable:true,sortMode:0,addedDates:{},rows:[],groups:[],stopSelecting(){},apply(r){ctx.tracks=r.items;ctx.groups=model.groups(ctx.kind,r);ctx.rebuild()},list:{positionViewAtBeginning(){}}});
for(const name of ['load','chooseCategory','refreshOfflineView','rebuild'])vm.runInContext(extract(name),ctx);
const ids=rows=>Array.from(rows,r=>String(r.item.id));
for(let i=0;i<4;i++){
    ctx.load();ctx.chooseCategory('offlineAlbum');
    assert.deepStrictEqual(ids(ctx.rows).sort(),['album-name:Legacy:Song','album:42','album:43']);
    ctx.chooseCategory('all');ctx.refreshOfflineView();
    engine.connected=!engine.connected;
}
ctx.chooseCategory('offlineAlbum');ctx.localFilter='Unknown';ctx.rebuild();assert.deepStrictEqual(ids(ctx.rows),['album:43']);ctx.localFilter='';
ctx.kind='offlineCollection';ctx.argument='album:42';ctx.category='all';ctx.albumSequence=true;ctx.load();assert.deepStrictEqual(Array.from(ctx.tracks,t=>t.id),['2','1']);
ctx.argument='album:43';ctx.load();assert.deepStrictEqual(Array.from(ctx.tracks,t=>t.id),['3']);
ctx.argument='album-name:Legacy:Song';ctx.load();assert.deepStrictEqual(Array.from(ctx.tracks,t=>t.id),['4']);
assert.deepStrictEqual(requests,[]);
console.log('All downloaded albums remain visible; local filters, cached order, navigation and reconnect require no catalogue requests.');

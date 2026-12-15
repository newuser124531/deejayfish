// Execute the actual collection and home scheduling handlers against mock service replies.
'use strict';
const fs=require('fs'),vm=require('vm'),assert=require('assert'),path=require('path');
const root=path.resolve(__dirname,'..');
function extract(src,name){const start=src.indexOf('function '+name+'(');assert(start>=0,name);let i=src.indexOf('{',start),depth=1;for(++i;depth&&i<src.length;i++){if(src[i]==='{')depth++;else if(src[i]==='}')depth--;}return src.slice(start,i)}
const browse=fs.readFileSync(path.join(root,'qml/pages/BrowsePage.qml'),'utf8'),home=fs.readFileSync(path.join(root,'qml/pages/HomePage.qml'),'utf8');
const model=vm.createContext({});vm.runInContext(fs.readFileSync(path.join(root,'qml/components/BrowseModel.js'),'utf8'),model);
let calls=[],rebuilds=0,noticeRestarts=0,snapshot={cached:true,libraryVersion:1,items:[{id:'1',name:'A'},{id:'2',name:'B'}]};
const ctx=vm.createContext({kind:'favorites',argument:'',libraryCollection:true,libraryFingerprint:'',searchMode:false,offlineBrowse:false,requestToken:-1,receivedInitialResult:false,errorText:'',loading:true,groups:[],tracks:[],rows:[],libraryDirty:false,detail:false,page:{detail:false},Browse:model,engine:{cachedLibrary(k){calls.push(['cache',k]);return snapshot;},requestLibrary(k,force){calls.push(['request',k,force]);return calls.length;}},rebuild(){rebuilds++;ctx.rows=ctx.tracks;},noticeTimer:{restart(){noticeRestarts++;}}});
for(const name of ['load','apply','receive'])vm.runInContext(extract(browse,name),ctx);
ctx.load();assert.deepStrictEqual(calls,[['cache','favorites'],['request','favorites',false]]);assert.strictEqual(ctx.loading,false);assert.strictEqual(ctx.rows.length,2);assert.strictEqual(rebuilds,1);
ctx.receive(ctx.requestToken,{tracks:snapshot.items,libraryVersion:1});assert.strictEqual(rebuilds,1,'identical reply must not reset rows');
ctx.load(true);assert.deepStrictEqual(calls.at(-1),['request','favorites',true]);ctx.receive(ctx.requestToken,{error:'Unavailable'});assert.strictEqual(ctx.rows.length,2);assert.strictEqual(noticeRestarts,1);
ctx.load(true);ctx.receive(ctx.requestToken,{tracks:[{id:'3',name:'C'}],libraryVersion:2});assert.strictEqual(ctx.rows.length,1);assert.strictEqual(ctx.rows[0].id,'3');assert.strictEqual(rebuilds,2);
// Cold load and successful empty collection must be distinct from a missing cache.
snapshot={};ctx.receivedInitialResult=false;ctx.libraryFingerprint='';ctx.rows=[];ctx.load();assert.strictEqual(ctx.loading,true);ctx.receive(ctx.requestToken,{tracks:[]});assert.strictEqual(ctx.loading,false);assert.strictEqual(ctx.libraryFingerprint,'[]');
const requests=[];let timer=0,stops=0,refreshes=0;
const h=vm.createContext({engine:{connected:true,busy:true,requestLibrary(k,force){requests.push([k,force]);return requests.length;}},Browse:model,homeScroll:{moving:false,dragging:false},status:1,PageStatus:{Active:1},albumDirty:true,playlistDirty:true,artistDirty:true,shelfDirty:false,forceShelfRefresh:false,albumToken:-1,playlistToken:-1,artistToken:-1,albums:[],playlists:[],artists:[],albumShelf:[],playlistShelf:[],artistShelf:[],refreshShelves(){refreshes++;},shelfTimer:{restart(){timer++;},stop(){stops++;}}});
for(const name of ['refreshLibraryShelves','fetchNextShelf','receiveShelf','resetShelves'])vm.runInContext(extract(home,name),h);
h.fetchNextShelf();assert.strictEqual(requests.length,0);h.engine.busy=false;h.homeScroll.moving=true;h.fetchNextShelf();assert.strictEqual(requests.length,0);h.homeScroll.moving=false;
h.fetchNextShelf();assert.deepStrictEqual(requests,[['profileAlbums',false]]);h.fetchNextShelf();assert.strictEqual(requests.length,1);
h.status=2;h.receiveShelf(1,{items:[{id:'1'}]});assert.strictEqual(refreshes,0);h.fetchNextShelf();assert.strictEqual(requests.length,1);
h.status=1;h.fetchNextShelf();assert.deepStrictEqual(requests,[['profileAlbums',false],['playlists',false]]);
h.receiveShelf(2,{items:[{id:'2'}]});h.fetchNextShelf();assert.deepStrictEqual(requests,[['profileAlbums',false],['playlists',false],['profileArtists',false]]);
h.fetchNextShelf();assert.strictEqual(requests.length,3);h.receiveShelf(3,{items:[{id:'3'}]});assert.strictEqual(h.artists[0].id,'3');
h.refreshLibraryShelves(true);assert(h.albumDirty&&h.playlistDirty&&h.artistDirty&&h.forceShelfRefresh);
h.artistToken=12;h.receiveShelf(12,{error:'offline'});assert.strictEqual(h.artists[0].id,'3');
h.artistToken=13;h.engine.connected=false;h.resetShelves();h.receiveShelf(13,{items:[{id:'4'}]});assert.strictEqual(h.artists.length,0);assert.strictEqual(h.artistShelf.length,0);assert.strictEqual(stops,1);assert(timer>=2);
console.log('Cached collection, refresh failure, deduplication and three-shelf idle scheduling fixtures passed.');

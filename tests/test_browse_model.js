// Host-side fixtures for the same presentation code used in QML.
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const assert = require('assert');
const root = path.resolve(__dirname, '..');
const context = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(root, 'qml/components/BrowseModel.js'),'utf8'),context);
const plain = x=>JSON.parse(JSON.stringify(x));
const fixture = { tracks:Array.from({length:8},(_,i)=>({id:String(i+1),name:'Song '+(i+1),artistLine:'Artist'})),artists:[{id:'30',name:'Artist'}],albums:[{id:'40',name:'Album',artists:[{id:'30',name:'Artist'}]}],playlists:[{id:'50',name:'Playlist'}] };
const g = context.groups('search',fixture);
const all = plain(context.rows(g,'all',true,4,''));
assert.deepStrictEqual(all.filter(r=>r.type==='section').map(r=>r.label),['Songs','Artists','Albums','Playlists']);
assert.strictEqual(all.filter(r=>r.type==='track').length,4);
assert.strictEqual(all[0].count,8);
assert.strictEqual(all[0].more,true);
assert.strictEqual(context.rows(g,'track',true,4,'').length,8);
assert.deepStrictEqual(plain(context.rows(g,'artist',true,4,'')).map(r=>r.item.id),['30']);
assert.strictEqual(context.rows(g,'album',true,4,'')[0].item.id,'40');
assert.strictEqual(context.rows(g,'track',false,0,'Song 7')[0].trackIndex,6);
assert.strictEqual(context.subtitle(fixture.albums[0],'album'),'Artist');
assert.strictEqual(context.groupCount(g,'all'),11);
assert.strictEqual(context.rows(context.groups('profileAlbums',{items:fixture.albums}),'all',false,0,'').length,1);
assert.strictEqual(context.rows(context.groups('profileArtists',{items:fixture.artists}),'all',false,0,'')[0].type,'artist');
assert.strictEqual(context.rows(context.groups('offline',{items:fixture.tracks}),'all',false,0,'')[7].trackIndex,7);
assert.strictEqual(context.rows(context.groups('artist',{top:fixture.tracks,albums:fixture.albums,related:fixture.artists}),'all',true,6,'').filter(r=>r.type==='track').length,6);
assert.strictEqual(context.rows(context.groups('podcasts',{items:[{id:'60',name:'Show'}]}),'all',false,0,'')[0].type,'podcast');
assert.strictEqual(context.rows(context.groups('search',{tracks:[null,{}, {id:null},{id:'1',name:'valid'}]}),'all',true,4,'').filter(r=>r.type==='track').length,1);

// New ranking, sorting, and offline grouping fixtures.
const ranked=plain(context.searchRows(g,'all','Artist'));
assert.strictEqual(ranked[0].label,'Best match');
assert.strictEqual(ranked[1].item.id,'30');
assert.strictEqual(ranked.filter(x=>x.item&&x.item.id==='30').length,1);
assert.strictEqual(context.searchRows(g,'all','Song 7')[1].item.id,'7');
assert.strictEqual(context.searchRows(g,'album','Album')[0].item.id,'40');
assert.deepStrictEqual(plain(context.sortRows([{type:'album',item:{name:'Z'}},{type:'album',item:{name:'A'}}],1)).map(x=>x.item.name),['A','Z']);
assert.strictEqual(context.allSaved(fixture.tracks,id=>id==='1'),false);
assert.strictEqual(context.allSaved([fixture.tracks[0]],id=>id==='1'),true);
const saved=plain(context.downloadSelection([{id:'1',albumId:'9',albumName:'Record'},{id:'2',albumId:'9',albumName:'Record'}],'playlist',{id:'31',name:'My playlist'}));
const groupsOffline=plain(context.offlineCollections(saved));
assert.strictEqual(groupsOffline.albums[0].trackCount,2);
assert.strictEqual(groupsOffline.playlists[0].trackCount,2);
assert.strictEqual(context.offlineTracks(saved.slice(1),'playlist:31').length,1);
assert.strictEqual(context.offlineRows(saved,'track','').length,2);
assert.strictEqual(context.offlineRows(saved,'offlineAlbum','')[0].item.id,'album:9');
console.log('Best match, sorting, and offline collection fixtures passed.');

assert.deepStrictEqual(plain(context.groups('artist',{top:[{id:'1'}],albums:[{id:'2'}],related:[{id:'3'}]})).map(g=>g.type),['track','album','artist']);
console.log('Artist discography precedes related artists.');

// Extract the actual QML request lifecycle functions, not a reimplementation.
const source=fs.readFileSync(path.join(root,'qml/pages/BrowsePage.qml'),'utf8');
function extract(name) {
 const start=source.indexOf('function '+name+'(');
 assert(start>=0,name); const brace=source.indexOf('{',start);let depth=1,i=brace+1;
 for(;depth&&i<source.length;i++){if(source[i]==='{')depth++;if(source[i]==='}')depth--;}
 return source.slice(start,i);
}
let calls=[], applied=[];
Object.assign(context,{
 initialised:true,searchMode:true,libraryCollection:false,libraryDirty:false,search:{text:''},requestToken:-1,requestQuery:'',completedQuery:'',loading:false,kind:'search',groups:[],tracks:[],rows:[],errorText:'',
 searchTimer:{running:false,stop(){this.running=false;},restart(){this.running=true;}},
 engine:{request(kind,q){calls.push(q);return calls.length;}},
 stopSelecting(){},
 apply(r){applied.push(r);context.loading=false;}
});
['clearResults','queryChanged','submitSearch','receive'].forEach(name=>vm.runInContext(extract(name),context));
context.search.text='a';context.queryChanged();assert.strictEqual(context.searchTimer.running,false);
const emptyRows=context.rows;
context.search.text='abba';context.queryChanged();assert.strictEqual(context.searchTimer.running,true);assert.strictEqual(calls.length,0);
assert.strictEqual(context.rows,emptyRows);
context.rows=[{type:'track',item:{id:'99'}}];const oldRows=context.rows;
context.search.text='abba a';context.queryChanged();assert.strictEqual(context.rows,oldRows);
context.search.text='abba';context.queryChanged();assert.strictEqual(context.rows,oldRows);
context.searchTimer.stop();context.submitSearch();assert.deepStrictEqual(calls,['abba']);
context.search.text='bowie';context.queryChanged();context.searchTimer.stop();context.submitSearch();assert.deepStrictEqual(calls,['abba']);
context.receive(1,{tracks:['obsolete']});assert.deepStrictEqual(calls,['abba','bowie']);assert.strictEqual(applied.length,0);
context.receive(2,{tracks:['current']});assert.strictEqual(applied.length,1);assert.strictEqual(context.completedQuery,'bowie');
context.search.text='radiohead';context.queryChanged();context.searchTimer.stop();context.submitSearch();context.search.text='';context.queryChanged();context.receive(3,{tracks:['obsolete']});assert.strictEqual(applied.length,1);assert.strictEqual(context.loading,false);assert.strictEqual(context.rows.length,0);
console.log('Browse model and search lifecycle fixtures passed.');

const datesFixture=[{type:'track',item:{id:'1',name:'Z'},trackIndex:0},{type:'track',item:{id:'2',name:'A'},trackIndex:1}];
assert.deepStrictEqual(plain(context.sortCollectionRows(datesFixture,0,{'1':'2025-01-01','2':'2026-01-01'},false,false)).map(r=>r.trackIndex),[1,0]);
assert.deepStrictEqual(plain(context.sortCollectionRows(datesFixture,1,{'1':'2025-01-01','2':'2026-01-01'},false,false)).map(r=>r.trackIndex),[0,1]);
assert.deepStrictEqual(plain(context.sortCollectionRows(datesFixture,2,{},false,false)).map(r=>r.trackIndex),[1,0]);
assert.deepStrictEqual(plain(context.sortCollectionRows(datesFixture,3,{},false,false)).map(r=>r.trackIndex),[0,1]);
const downloaded=[{id:'1',artistId:'8',artistLine:'Foals',albumId:'9',albumName:'Life',durationMs:20000},{id:'2',artistId:'8',artistLine:'Foals',albumId:'9',albumName:'Life',durationMs:40000}];
assert.strictEqual(context.offlineCollections(downloaded).artists[0].id,'artist:8');
assert.strictEqual(context.offlineTracks(downloaded,'artist:8').length,2);
assert.strictEqual(context.releaseDate('2026-07-02T00:00:00.000Z'),'2 July 2026');
assert.strictEqual(context.totalRuntime(downloaded),60000);
assert.strictEqual(context.runtimeLabel(60000),'1 min 0 sec');
console.log('Added-date and name sorting, artist groups, date and runtime fixtures passed.');

// Podcasts reuse the one-in-flight search lifecycle but a blank query is
// an actual saved-library request rather than an empty search result.
calls=[]; applied=[];
Object.assign(context,{kind:'podcasts',requestToken:-1,requestQuery:'',completedQuery:'',libraryDirty:false,search:{text:''},loading:false,engine:{request(kind,q){calls.push([kind,q]);return calls.length;}}});
context.submitSearch();assert.deepStrictEqual(calls,[['favoritePodcasts','']]);
context.search.text='science';context.queryChanged();context.searchTimer.stop();context.submitSearch();assert.strictEqual(calls.length,1);
context.receive(1,{items:[{id:'60',name:'Old shelf'}]});assert.deepStrictEqual(calls,[['favoritePodcasts',''],['podcasts','science']]);assert.strictEqual(applied.length,0);
context.receive(2,{podcasts:[{id:'61',name:'Science'}]});assert.strictEqual(applied.length,1);
context.search.text='';context.queryChanged();context.searchTimer.stop();context.submitSearch();assert.deepStrictEqual(calls[2],['favoritePodcasts','']);
context.receive(3,{items:[{id:'60',name:'Saved show'}]});assert.strictEqual(applied.length,2);assert.strictEqual(context.completedQuery,'');
context.search.text='s';context.queryChanged();context.searchTimer.stop();context.submitSearch();assert.deepStrictEqual(calls[3],['favoritePodcasts','']);context.receive(4,{items:[]});assert.strictEqual(applied.length,3);
console.log('Podcast saved-shelf and stale-response fixtures passed.');

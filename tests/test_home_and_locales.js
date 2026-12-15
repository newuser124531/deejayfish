const assert=require('assert'),vm=require('vm'),fs=require('fs'),path=require('path');
const root=path.resolve(__dirname,'..');
let system='en_US';const c=vm.createContext({Qt:{locale:()=>({name:system})}});
for(const name of ['BrowseModel.js','Locale.js'])vm.runInContext(fs.readFileSync(path.join(root,'qml/components',name),'utf8').replace(/^\.pragma.*$/gm,''),c);
const ids=xs=>Array.from(xs,x=>String(x.id));
const library=Array.from({length:24},(_,i)=>({id:String(i+1),name:'Item '+i,addedAt:1000+i}));
const recent=[4,7,4,9,12,100,3].map(id=>({albumId:String(id),homePlaylistId:String(id)}));
for(const type of ['album','playlist']){
 const a=ids(c.homeShelf(library,recent,type,42)),b=ids(c.homeShelf(library,recent,type,42)),d=ids(c.homeShelf(library,recent,type,43));
 assert.strictEqual(a.length,12);assert.strictEqual(new Set(a).size,12);assert.deepStrictEqual(a,b);assert.notDeepStrictEqual(a,d);
 assert.deepStrictEqual(a.slice(0,4),['4','7','9','12']);assert.deepStrictEqual(a.slice(4,8),['24','23','22','21']);
 assert.deepStrictEqual(ids(c.homeShelf(library.slice(0,2),recent,type,42)).sort(),['1','2']);
 assert.strictEqual(c.homeShelf([],recent,type,42).length,0);
}
const tracks=[{id:'10'},{id:'11'}];const copied=c.playlistPlaybackTracks(tracks,'5');assert.strictEqual(copied[0].homePlaylistId,'5');assert(!tracks[0].homePlaylistId);assert.strictEqual(c.playlistPlaybackTracks(tracks,'bad'),tracks);
for(const [locale,code] of [['en_US','en'],['en_GB','en'],['pt_BR','pt'],['pt_PT','pt'],['zh_CN','zh-Hans'],['fi_FI','fi'],['xx_XX','en']])assert.strictEqual(c.resolve('system',locale),code);
assert.strictEqual(c.resolve('pt','en_US'),'pt');assert.strictEqual(c.t('en','Favourite songs'),'Favourite songs');assert.notStrictEqual(c.t('pt','Favourite songs'),'Favourite songs');assert.strictEqual(c.t('pt','nonexistent source string'),'nonexistent source string');
console.log('Home shelves and locale resolution fixtures passed.');

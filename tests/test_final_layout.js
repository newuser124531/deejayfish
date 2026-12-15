'use strict';
const assert=require('assert'),fs=require('fs'),path=require('path'),vm=require('vm');
const c=vm.createContext({Qt:{locale:()=>({name:'en_GB'})}});
for(const file of ['DeezerLinks.js','Locale.js'])vm.runInContext(fs.readFileSync(path.join(__dirname,'../qml/components',file),'utf8').replace(/^\.pragma.*$/gm,''),c);
for(const [url,kind,id] of [
 ['https://www.deezer.com/en/track/123?utm_source=x','track','123'],['https://deezer.com/pt/album/44','album','44'],['deezer://playlist/42','playlist','42'],['https://www.deezer.com/artist/5','artist','5'],['https://www.deezer.com/show/8#test','episodes','8'],['https://deezer.com/podcast/19','episodes','19']]){
 const x=c.parse(url);assert(x,url);assert.strictEqual(x.kind,kind);assert.strictEqual(x.id,id);
}
for(const url of ['http://deezer.com/album/1','https://deezer.com.evil.test/album/1','https://evil.test/album/1','https://deezer.com@evil.test/track/1','https://evil.test@deezer.com/track/1','https://deezer.com:443/track/1','https://deezer.page.link/track/1','https://deezer.com/track/0','https://deezer.com/track/-1','https://deezer.com/track/1/extra','https://deezer.com/track/%31','https://deezer.com/track/999999999999999999999999','https://deezer.com/track/1?x='+('a'.repeat(2049)),'https://deezer.com\\evil/track/1'])assert.strictEqual(c.parse(url),null,url);
const sorted=Array.from(c.sortedLanguages(),x=>x.name);assert.deepStrictEqual(sorted,sorted.slice().sort((a,b)=>a.localeCompare(b)));
assert.strictEqual(c.languageName('en'),'English');assert.strictEqual(c.languageName('pt'),'Português');assert.notStrictEqual(c.t('pt','Accounts and profiles'),'Accounts and profiles');
console.log('Canonical Deezer link validation and native language order fixtures passed.');

// Synthetic cookie and principal fixtures only. No live account or browser.
'use strict';
const fs=require('fs'), vm=require('vm'), assert=require('assert');
const script=fs.readFileSync(require('path').join(__dirname,'../qml/pages/native-login-frame.js'),'utf8');
function run(opts={}){
 const attrs={privateBrowsingId:1,userContextId:0};
 const principal={URI:{scheme:'https',asciiHost:'www.deezer.com',port:-1},originAttributes:attrs};
 Object.assign(principal.URI,opts.uri||{}); if(opts.attrs)principal.originAttributes=opts.attrs;
 const contextContent={document:{nodePrincipal:principal}}; contextContent.top=opts.child?{}:contextContent;
 const cookie={name:'arl',host:'.deezer.com',path:'/',isSecure:true,isSession:true,originAttributes:attrs,value:'synthetic-example-token'};
 let handler=null,result=null,calls=0;
 const service={cookies:{getCookiesFromHost(host, scope){calls++;assert.strictEqual(host,'deezer.com');assert.strictEqual(scope,principal.originAttributes);if(opts.fail)throw Error('no API');return opts.cookies===null?null:(opts.cookies||[Object.assign({},cookie,opts.cookie||{})]);}}};
 vm.runInNewContext(script,{content:contextContent,Components:{utils:{import(){return{Services:service}}},interfaces:{}},addMessageListener(name,h){assert.strictEqual(name,'opendeezer:request-session');handler=h},sendAsyncMessage(name,value){assert.strictEqual(name,'opendeezer:session-result');result=value}});
 handler({data:{request:1}}); return {result,calls};
}
assert.strictEqual(run().result.session,'synthetic-example-token');
for(const opts of [{uri:{scheme:'http'}},{uri:{asciiHost:'evil.example'}},{uri:{asciiHost:'www.deezer.com.evil.example'}},{uri:{port:8080}},{attrs:{privateBrowsingId:0}},{child:true}]){const r=run(opts);assert.strictEqual(r.result.session,undefined);assert.strictEqual(r.calls,0);}
for(const opts of [{cookie:{host:'evil.deezer.com'}},{cookie:{name:'other'}},{cookie:{isSecure:false}},{cookie:{originAttributes:{privateBrowsingId:0}}},{cookie:{originAttributes:{privateBrowsingId:1,userContextId:7}}},{cookie:{path:'/different'}},{cookie:{isSession:false,expiry:0}},{cookie:{value:'synthetic;bad'}},{cookie:{value:'synthetic\nvalue'}},{cookie:{value:'x'.repeat(4097)}},{fail:true},{cookies:null}]) assert.strictEqual(run(opts).result.session,undefined);
const sample={name:'arl',host:'.deezer.com',path:'/',isSecure:true,isSession:true,originAttributes:{privateBrowsingId:1,userContextId:0},value:'synthetic'};
assert.strictEqual(run({cookies:[sample,sample]}).result.session,undefined);
assert.strictEqual(run({uri:{asciiHost:'account.deezer.com'}}).result.session,'synthetic-example-token');
assert.strictEqual(run({uri:{asciiHost:'account.deezer.com.evil.example'}}).result.session,undefined);
const page=fs.readFileSync(require('path').join(__dirname,'../qml/pages/NativeLoginPage.qml'),'utf8');
const origin=vm.runInNewContext('('+page.match(/function firstParty\(u\) \{[^\n]+\}/)[0]+')');
assert(origin('https://account.deezer.com/en/login/'));
for (const u of ['http://account.deezer.com','https://account.deezer.com.evil.example','https://account.deezer.com@evil.example','https://account.deezer.com:8443']) assert(!origin(u));
console.log('Native-login scope, cookie validation and fail-closed fixtures passed.');

// An absent ARL is retryable; a rejected cookie, unavailable cookie service,
// foreign origin or ambiguity is not. No session data is logged.
assert.strictEqual(run({cookies:[]}).result.pending,true);
assert.strictEqual(run({cookie:{name:'other'}}).result.pending,true);
for(const opts of [{cookie:{isSecure:false}},{cookie:{originAttributes:{privateBrowsingId:0}}},{cookie:{isSession:false,expiry:0}},{cookies:[sample,sample]},{uri:{asciiHost:'evil.example'}},{attrs:{privateBrowsingId:0}},{fail:true},{cookies:null}])assert.strictEqual(run(opts).result.pending,undefined);
console.log('Native-login missing-cookie retry classification passed.');

// Execute the actual QML JavaScript functions in a controlled model. The
// pointer grab, animations and native component loading require Sailfish.
'use strict';
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('assert');
const root=path.join(__dirname,'..');
function source(file){return fs.readFileSync(path.join(root,file),'utf8')}
function extract(s,marker){const start=s.indexOf(marker);assert(start>=0,marker);const brace=s.indexOf('{',start);let depth=1,i=brace+1;for(;depth&&i<s.length;i++){if(s[i]==='{')depth++;if(s[i]==='}')depth--;}assert.strictEqual(depth,0,marker);return s.slice(start,i)}
function install(s,ctx,names){for(const name of names)vm.runInContext(extract(s,'function '+name+'('),ctx)}
const q=source('qml/pages/QueuePage.qml');
let moves=[];
const queue=[{id:'1'},{id:'2'},{id:'3',name:'A'},{id:'4'},{id:'3',name:'A'}];
const state={engine:{queue,queueIndex:1,moveQueueItem(from,to,expected){moves.push([from,to,expected])}},canDrag:true,dragSource:-1,dragDestination:-1,dragExpected:{},dragY:0,queueView:{height:500,width:400,contentX:0,contentY:0,indexAt(x,y){return Math.floor(y/100)},cancelFlick(){}}};
Object.defineProperty(state,'dragging',{get(){return this.dragSource>=0}});
const ctx=vm.createContext(state);install(q,ctx,['rowAt','beginDrag','updateDrag','cancelDrag','finishDrag']);
assert.strictEqual(ctx.beginDrag(150),false); // playing track cannot move
assert.strictEqual(ctx.beginDrag(250),true);ctx.updateDrag(450);assert.strictEqual(ctx.dragDestination,4);assert.strictEqual(moves.length,0);ctx.finishDrag(450);assert.deepStrictEqual(moves,[[2,4,queue[2]]]);
ctx.beginDrag(450);ctx.finishDrag(20);assert.deepStrictEqual(moves[1],[4,0,queue[4]]); // cross current row; duplicate occurrence preserved
ctx.beginDrag(350);ctx.cancelDrag();ctx.finishDrag(250);assert.strictEqual(moves.length,2); // queue change or cancellation
ctx.beginDrag(350);ctx.finishDrag(350);assert.strictEqual(moves.length,2); // no-op
ctx.beginDrag(350);ctx.canDrag=false;ctx.finishDrag(450);assert.strictEqual(moves.length,2);assert.strictEqual(ctx.dragSource,-1);
ctx.canDrag=true;ctx.queueView.contentY=200;ctx.queueView.height=300;ctx.beginDrag(50);ctx.updateDrag(290);ctx.finishDrag(290);assert.deepStrictEqual(moves[2],[2,4,queue[2]]);
ctx.queueView.contentY=0;ctx.queueView.height=500;assert.strictEqual(ctx.beginDrag(30),true);ctx.finishDrag(150);assert.deepStrictEqual(moves[3],[0,1,queue[0]]); // move past current
assert.strictEqual(ctx.beginDrag(150),false);
console.log('Queue grip drag, both directions across current, duplicate occurrence, scrolling and cancellation fixtures passed.');
const n=source('qml/pages/NativeLoginPage.qml');
let requests=[],logins=[],pops=0;
const timer=()=>({running:false,restart(){this.running=true},stop(){this.running=false}});
const loginState={status:1,PageStatus:{Active:1},bridgeReady:true,blocked:false,waiting:false,attempts:0,attemptUrl:'',requestNumber:0,verifying:false,awaitingReply:false,notice:'',engine:{savedSession:false,connecting:false,connected:false,message:'',login(s){logins.push(s);this.connecting=true}},view:{url:'https://account.deezer.com/en/login/',loading:false,sendAsyncMessage(name,body){assert.strictEqual(name,'opendeezer:request-session');requests.push(body.request)}},deadline:timer(),settle:timer(),pageStack:{pop(){pops++}}};
const lc=vm.createContext(loginState);lc.page=lc;install(n,lc,['captureOrigin','cancelCapture','canCapture','requestCapture','startCapture']);
const receiver=extract(n,'onRecvAsyncMessage:').replace(/^onRecvAsyncMessage:\s*/, 'function received(message,data)');vm.runInContext(receiver,lc);
const account=extract(n,'onAccountChanged:').replace(/^onAccountChanged:\s*/, 'function accountChanged()');vm.runInContext(account,lc);
const reply=(id,data)=>lc.received('opendeezer:session-result',Object.assign({request:id},data));
lc.startCapture();lc.requestCapture();assert.deepStrictEqual(requests,[1]);reply(1,{pending:true});assert(lc.settle.running);assert(!lc.awaitingReply);reply(1,{session:'late-synthetic'});assert.strictEqual(logins.length,0);
lc.requestCapture();reply(1,{session:'stale-synthetic'});assert.strictEqual(logins.length,0);reply(2,{session:'synthetic-valid'});assert.deepStrictEqual(logins,['synthetic-valid']);assert(lc.verifying);assert.strictEqual(pops,0);
lc.accountChanged();assert.strictEqual(pops,0);lc.engine.connecting=false;lc.engine.message='Account not verified';lc.accountChanged();assert.strictEqual(pops,0);assert(!lc.verifying);assert.strictEqual(lc.notice,'Account not verified');
lc.startCapture();lc.requestCapture();reply(3,{pending:true});lc.requestCapture();reply(4,{pending:true});lc.requestCapture();reply(5,{pending:true});assert(!lc.waiting);assert.strictEqual(logins.length,1);assert.strictEqual(requests.length,5);
lc.startCapture();lc.requestCapture();reply(6,{});assert(!lc.waiting);assert.strictEqual(requests.length,6);assert.strictEqual(logins.length,1); // rejected result not retried
lc.startCapture();lc.requestCapture();lc.view.url='https://evil.example';reply(7,{session:'synthetic-valid'});assert(!lc.waiting);assert.strictEqual(logins.length,1);
lc.view.url='https://www.deezer.com/';lc.startCapture();lc.requestCapture();reply(8,{session:'synthetic-valid'});lc.engine.connecting=false;lc.engine.connected=true;lc.accountChanged();assert.strictEqual(pops,1);
console.log('Bounded private login retry, stale replies, rejection and verified completion fixtures passed.');

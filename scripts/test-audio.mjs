import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const source=readFileSync(new URL('../public/copa-pro-audio.js',import.meta.url),'utf8');
let created=0,played=0,stored,dialog,timer;const nodes={},listeners={};
const param=()=>({value:0,setValueAtTime(){},linearRampToValueAtTime(){},exponentialRampToValueAtTime(){}});
class Audio{constructor(){created++;this.state='suspended';this.currentTime=10;this.destination={}}resume(){this.state='running';return Promise.resolve()}suspend(){this.state='suspended';return Promise.resolve()}createGain(){return {gain:param(),connect(){},disconnect(){}}}createOscillator(){return {frequency:param(),connect(){},disconnect(){},start(){played++},stop(){}}}}
function element(){return {textContent:'',setAttribute(){},focus(){},append(button){nodes[button.id]=button},querySelector(id){return nodes[id.slice(1)]??=(element())},showModal(){this.open=true;dialog=this},close(){this.open=false;this.onclose()},remove(){}}}
const container=element();const context={window:{AudioContext:Audio,addEventListener(name,fn){listeners[name]=fn}},document:{hidden:false,body:element(),querySelector:()=>container,getElementById:id=>nodes[id],createElement:element,addEventListener(name,fn){listeners[name]=fn}},localStorage:{getItem:()=>null,setItem(k,v){stored=JSON.parse(v)}},setInterval(fn){timer=fn;return 1},clearInterval(){timer=null}};
vm.createContext(context);vm.runInContext(source,context);const api=context.window.CopaProAudio;
api.bind();assert.ok(nodes.proSound);assert.equal(created,0);api.play('goal');assert.equal(played,0);
nodes.proSound.onclick();assert.equal(created,0);
await dialog.querySelector('#audioEnable').onclick();assert.equal(created,1);assert.ok(timer);assert.ok(played>0);
let before=played;timer();assert.ok(played>before);
dialog.querySelector('#audioMusic').onchange({target:{checked:false}});assert.equal(timer,null);assert.equal(stored.music,false);
dialog.querySelector('#audioEffects').onchange({target:{checked:false}});before=played;api.play('goal');assert.equal(played,before);
dialog.querySelector('#audioEffects').onchange({target:{checked:true}});api.play('goal');assert.equal(played,before+4);
dialog.querySelector('#audioVolume').oninput({target:{value:'20'}});assert.equal(stored.volume,.2);
context.document.hidden=true;listeners.visibilitychange();before=played;api.play('whistle');assert.equal(played,before);assert.equal(timer,null);
context.document.hidden=false;listeners.visibilitychange();await Promise.resolve();
dialog.querySelector('#audioMusic').onchange({target:{checked:true}});assert.ok(timer);
api.mute();before=played;api.play('reward');assert.equal(played,before);assert.equal(timer,null);
dialog.querySelector('#audioClose').onclick();assert.equal(dialog.open,false);
assert.ok(!source.includes('fetch('));assert.ok(!source.includes('supa'));
console.log('audio: explicit activation, generated notes, effects, independent toggles, volume, persistence, hidden-tab pause and mute passed');

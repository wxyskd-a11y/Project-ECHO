// Run with node tests/Moonlit.mjs from the repository root.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import fs from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';
const sha=p=>createHash('sha256').update(fs.readFileSync(p)).digest('hex');
const sources=['site/live2d','src/Echo.Desktop/live2d'];
const models=['site/live2d/model/Moonlit','runtime/live2d/model/Moonlit'];
const list=p=>fs.readdirSync(p,{recursive:true}).filter(x=>fs.statSync(path.join(p,x)).isFile()).sort();
const files=list(models[0]);
assert.deepEqual(files,list(models[1]));
assert.equal(files.length,10);
for(const k of files) assert.equal(...models.map(d=>sha(path.join(d,k))),k);
for(const d of sources){
  const stage=fs.readFileSync(d+'/stage.html','utf8');
  assert.match(stage,/<script src="moonlit\.js/);
  assert.doesNotMatch(stage,/<script src="gpt-dragon-/);
}
assert.equal(...sources.map(d=>sha(d+'/moonlit.js')));
for (const k of ['','Folded/']){
  const dir=models[0]+'/'+k;
  const {FileReferences:r}=JSON.parse(fs.readFileSync(dir+'Moonlit.model3.json'));
  assert.equal(fs.readFileSync(dir+r.Moc).subarray(0,4).toString(),'MOC3');
  for (const name of [r.Physics,r.DisplayInfo,...r.Textures])assert(fs.existsSync(dir+name));
}
console.log('PASS 10 model file pairs + controller SHA-256 and two stage entry points');
// Exercise the event and timing contract separately from the real WebGL audit.
const urls=[];
class Container {scale={x:1,y:1};x=0;y=0;children=[];addChild(m){this.children.push(m)}}
const from=async url=>{
  urls.push(url);
  return {update(){},internalModel:{coreModel:{_model:{parameters:{ids:[]},drawables:{count:25}}},on(){},update(){}}};
};
const context={window:{},document:{baseURI:'https://example.invalid/'},URL,PIXI:{Container,live2d:{Live2DModel:{from}}}};
vm.runInNewContext(fs.readFileSync(sources[0]+'/moonlit.js','utf8'),context);
const rig=await context.window.EchoGptRig.create({manifestUrl:'https://echo.model/GptDragon/GptDragon.rig.json'});
assert.deepEqual(urls,['https://echo.model/Moonlit/Moonlit.model3.json','https://echo.model/Moonlit/Folded/Moonlit.model3.json']);
const run=(n,state={})=>{for(let i=0;i<n;i++)rig.step(1/60,state);return rig.params;};
run(1);
for(const [x,y,area] of [[455,213,'head'],[428,290,'cheekL'],[503,266,'cheekR'],[348,110,'hornL'],[545,88,'hornR'],[810,290,'cloud'],[770,1100,'tail']]){
  assert.equal(rig.hitTest(667+(x-470.5)*1.16,1000+(y-836)*1.16,1334,2000).area,area);
}
rig.beginHeadPat(.6);
assert(run(24).ParamEyeBallY>.8);
assert(run(42).ParamEyeLOpen>.5);
assert(run(60).ParamCheek>.35);
assert(run(86).ParamEyeROpen<.01);
rig.endHeadPat();
assert(run(69).ParamEyeLOpen>.86 && rig.params.ParamCheek>.38);
assert(run(102).ParamCheek<.02);
const speech={speaking:true,mouthTrack:{levels:[5600,6600],hz:40,text:'お',elapsedMs:6}};
assert(run(10,speech).ParamMouthOpenY>.6);
assert(run(16,{...speech,speechPending:true}).ParamMouthOpenY<.01);
const vowels=[...'あイうエお'].map(text=>{
  const state=run(45,{speaking:true,mouthTrack:{...speech.mouthTrack,text}});
  return [state.ParamMouthOpenY,state.ParamMouthRound,state.ParamMouthWidth,
          state.ParamUpperLip,state.ParamLowerLip,state.ParamLipCorner];
});
const [A,I,U,E,O]=vowels;
assert(vowels.flat().every(Number.isFinite));
assert(A[0]>O[0] && O[0]>E[0] && E[0]>U[0] && U[0]>I[0]);
assert(I[2]>E[2] && E[2]>A[2] && O[2]>U[2] && U[1]>O[1]);
assert(A[4]>I[4] && E[3]>U[3] && I[5]>U[5]);
const timed=run(45,{speaking:true,mouthTrack:{...speech.mouthTrack,vowels:[{vowel:'i',startMs:0,endMs:20}]}});
assert(Math.abs(timed.ParamMouthWidth-I[2])<.01);
assert(run(25,{speaking:true,mouthTrack:{...speech.mouthTrack,levels:[0,0]}}).ParamMouthOpenY<.001);
console.log('PASS AIUEO articulation, timed override and silence');
run(1,{stance:'folded'});
assert.equal(rig.container.children[1].visible,true);
rig.play('wave');run(25);assert.equal(rig.container.children[0].visible,true);
run(165);assert.equal(rig.container.children[1].visible,true);
rig.leaveToClaude();assert(rig.behavior.snapshot().leaveToClaudeActive);
rig.behavior.cancelInteractions();assert.equal(rig.action,'idle');
console.log('PASS hit regions, pat, release, speech gate, pose, wave, cancel and legacy URL mapping');
const physics='Hair Drift HairL HairR Fringe Tassel SleeveR SleeveL RippleR RippleL Wind Skirt Wing WingL WingR Tail Curl Tip'.split(' ');
for(const pose of ['','Folded/']){
  const params=JSON.parse(fs.readFileSync(models[0]+'/'+pose+'Moonlit.cdi3.json')).Parameters;
  for (const key of physics) assert(params.some(p=>p.Id==='Param'+key),pose+key);
}
async function sample(action,fps,pose='relaxed') {
  const r=await context.window.EchoGptRig.create();
  const samples=[];
  const tick=()=>{
    r.step(1/fps,{stance:pose});
    for(const name of physics) {
      const v=r.params['Param'+name];
      assert(Number.isFinite(v)&&Math.abs(v)<=1,name);
    }
  };
  for(let i=0;i<fps;i++)tick();
  if(action)r.play(action);
  for(let j=0;j<5*fps;j++){
    tick();
    if(!((j+1)%(fps/30)))samples.push({...r.params});
  }
  r.step(.1,{reducedMotion:true});
  for(const k of physics)assert.equal(r.params['Param'+k],0);
  return samples;
}
const diff=(a,b,key)=>a.map((x,i)=>x['Param'+key]-b[i]['Param'+key]);
const absMax=a=>Math.max(...a.map(Math.abs));
const rest=await sample('',60);
for(const [action,part,threshold] of [['idleWing','Wing',.65],['touchTail','Tail',.29],['touchTail','Tip',.13],['wave','SleeveL',.19],['wave','RippleL',.15],['idleHair','Drift',.18]]){
  const motion=await sample(action,60);
  const delta=diff(motion,rest,part);
  assert(absMax(delta)>threshold,action+'/'+part+' range');
  assert(absMax(delta.slice(-8))<.1,action+'/'+part+' recovery');
  const at30=await sample(action,30),at120=await sample(action,120);
  assert(absMax(diff(at30,at120,part))<.15,action+'/'+part+' fps');
  console.log(action,part,'peak',absMax(delta).toFixed(3),'max 30/120 fps deviation',absMax(diff(at30,at120,part)).toFixed(3));
}
const folded=await sample('idleWing',60,'folded');
assert(folded.some(p=>p.ParamWing>.55));
assert(rest.some(p=>Math.abs(p.ParamHairL-p.ParamHairR)>.035));
assert(rest.some(p=>Math.abs(p.ParamTip-p.ParamTail)>.13));
console.log('PASS independent motion, both stances, settling, reduced motion and timing');

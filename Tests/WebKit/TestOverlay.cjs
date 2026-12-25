const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict');
for(const f of ['pose','rig','clips','controller'])require(require('path').resolve(process.argv[2] || 'ThirdParty/CatCursor',f+'.js'));
let t=0, frame;
const ctx={scale(){},clearRect(){}};
const box={CatController,CatClips,CatPose,CatRig, document:{querySelector:()=>({getContext:()=>ctx})},matchMedia:()=>({matches:false}),performance:{now:()=>t}};
CatRig.draw=(_,pose,opts)=>{frame={pose,...opts}};
vm.runInNewContext(fs.readFileSync('Resources/overlay.js','utf8')+';this.paint=paint;this.paws=paws',box);
let count=0;
for(const scale of [.5,1,1.5])for(const gap of [0,60])for(const edge of [-1,0,1]){
 for(let i=0;i<130;i++){
  t+=16.67;
  const state=box.paint(100000+i*23,100000+Math.sin(i/3)*250,i===1?1:0,i===0,true,scale,gap,i>=4&&i<100,0,0,'',edge);
  assert(Number.isFinite(frame.x));assert.equal(frame.coat,'orange');
  if(i>=10&&i<100){
   const a=box.paws(frame.pose);
   assert.equal(state,'stretch');
   assert(Math.hypot(frame.x+a.x*scale-240,frame.y+a.y*scale-240)<.001);
   count++;
  }
  if(i>102)assert.notEqual(state,'stretch');
 }
}
console.log(count,'drag frames aligned');
for(const [hit,scroll,action,expected] of [[1,0,'','pawLeft'],[2,0,'','pawRight'],[3,0,'','pawBoth'],[0,70,'','roll'],[0,0,'meow','meow'],[0,0,'loading','loading'],[0,0,'spinFall','spinFall'],[0,0,'purr360','purr360'],[0,0,'','sleep']]){
 const seen=new Set();
 for(let i=0;i<420;i++){
  t+=16.67;
  seen.add(box.paint(500,500,i===1?hit:0,i===0,false,1,0,false,0,i<15?scroll:0,i===1?action:'',0));
 }
 console.log(expected,[...seen]);assert(seen.has(expected));
}

// Lock only the two front paws. A translated still frame would pass the hotspot test.
function traceDrag(vx,vy,{scale=1.15,gap=42,edge=0,hz=60,first=true,seconds=1.7}={}) {
 const rows=[];
 let x=first?100000:box.lastPoint.x,y=first?100000:box.lastPoint.y;
 for(let i=0;i<Math.ceil(seconds*hz);i++){
  t+=1000/hz;
  x+=vx/hz; y+=vy/hz;
  const state=box.paint(x,y,0,first&&i===0,false,scale,gap,true,0,0,'',edge);
  assert.equal(state,'stretch');
  if(i<hz*.35)continue;
  const sk=CatRig.solve(frame.pose);
  const anchor=box.paws(frame.pose);
  assert(Math.hypot(frame.x+anchor.x*scale-240,frame.y+anchor.y*scale-240)<.001);
  const foot=k=>CatRig.project(sk[k].foot);
  rows.push({yaw:Math.sin(frame.pose.root.yaw),rearL:foot('legBL').y,rearR:foot('legBR').y,
   left:frame.pose.legBL.y,right:frame.pose.legBR.y,
   tail:CatRig.project(sk.tail.at(-1)).x,head:CatRig.project(sk.head).y});
 }
 box.lastPoint={x,y};
 return rows;
}
function range(rows,k) {
 const values=rows.map(r=>r[k]);
 return Math.max(...values)-Math.min(...values);
}
for(const [vx,vy,opts] of [[120,0,{}],[-120,0,{first:false}],[0,220,{}],[0,-200,{}],
  [800,0,{scale:.5,hz:30}],[90,0,{edge:-1,scale:1.5,gap:60}],[-400,0,{edge:1,hz:120}]]){
 const rows=traceDrag(vx,vy,opts);
 for(const k of ['left','right','rearL','rearR']) assert(range(rows,k)>3,'Frozen hind leg '+k+' at '+vx+','+vy);
 assert(rows.some(r=>r.left>r.right+2) && rows.some(r=>r.right>r.left+2),'Hind legs should alternate');
 if(vx && !opts.edge) assert(rows.at(-1).yaw*Math.sign(vx)>.6,'Cat did not turn with drag');
}
const holding=traceDrag(0,0,{seconds:5});
assert(range(holding,'tail')>3 && range(holding,'head')>.3,'Long hold should breathe and sway');
assert(range(holding.slice(-60),'left')<1,'Stopped cat should plant its back feet');
console.log('Drag gait, reversal, stationary hold and hotspot checks passed');

// Taking over a long chase must not leave the cat outside its 480 pt panel.
for(let i=0;i<80;i++) {
 t+=1000/60;
 box.paint(1000+(i>=20 ? 1350 : 0),400,0,i===0,false,1.15,42,i>=20,0,0,'',0);
 assert(Math.abs(frame.x-240)<200 && Math.abs(frame.y-240)<200,'Cat outside panel on drag takeover');
}
for(const scale of [.5,1.15,1.5]) {
 let ran=0;
 for(let i=0;i<=240;i++) {
  t+=1000/60;
  const state=box.paint(200+Math.min(i,120)*5,400,0,i===0,false,scale,42,false,0,0,'',0);
  if(state==='run' && i<120)ran++;
  if(i===240)assert(['idle','sit','lieDown'].includes(state));
 }
 assert(ran>45,'Limited follow speed should still animate running');
}
console.log('Run, catch-up from rest and long-distance grab passed');

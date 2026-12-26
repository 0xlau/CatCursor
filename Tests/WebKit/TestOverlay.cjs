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

// Idle gesture uses the real local hotspot, even with a shifted panel origin.
// Reduced motion, taps and drag still take priority over the idle sequence.
Object.assign(ctx,{save(){},restore(){},beginPath(){},fill(){},arc(){}});
const read=expr=>vm.runInNewContext(expr,box);
const dims=CatRig.DIM.skull.slice();
for(const scale of [.5,.695,1,1.5]) for(const stop of ['finish','click','drag','nudge','reduced']){
  const hx=18,hy=-11, diameter=scale>1?8:4;
  read('motion.matches='+(stop==='reduced'));
  const seen=new Set();
  let contact=false;
  for(let i=0;i<225;i++){
    t+=1000/60;
    const interrupt=i>=75 && !['finish','reduced'].includes(stop);
    const age=i<60 || interrupt ? -1 : (i-60)/60;
    const hit=i===75 && stop==='click'?1:0;
    const shift=interrupt && stop==='nudge'?2:0;
    const state=box.paint(4000+shift,5000,hit,i===0,scale===1,scale,0,
      stop==='drag' && interrupt,0,0,'',0,[800,800,500,500],true,hx+shift,hy,true,hx+shift,hy,age,diameter);
    seen.add(state);
    const b=read('catchBall');
    assert.deepEqual(CatRig.DIM.skull,dims);
    if(i<60 || i>=107 || interrupt || stop==='reduced'){
      assert(!b && !read('oldBall'),'stale ball '+[stop,scale,i]);
    } else {
      assert(b && Number.isFinite(b.x+b.y));
      if(i===60)assert.deepEqual([b.x,b.y,b.radius],[240+hx,240+hy,diameter/2]);
      if(i>=60 && i<=85) assert.deepEqual([b.x,b.y],[240+hx,240+hy],'premature roll');
      if(i===74 || i===81){
        const foot=CatRig.project(CatRig.solve(frame.pose)[b.key].foot);
        assert(Math.hypot(b.x-frame.x-scale*foot.x,b.y-frame.y-scale*foot.y)<5*scale);
        contact=true;
      }
    }
  }
  if(stop!=='reduced') assert(contact);
  if(stop==='finish') assert(seen.has('sit') && seen.has('sleep'));
}
read('motion.matches=false');
console.log('Gather, interrupt, reduced motion and sleep transition passed');

// A settled walk can still be labelled "walk" at the idle edge.
for(const hz of [30,60]) for(const [vx,vy] of [[1100,0],[-1100,0],[0,850],[0,-850],[65,0],[-55,10],[0,6],[0,0]]) for(const gap of [0,60]){
  let x=100000,y=100000,frames=0,pin=0,roll=0;
  for(let i=-hz;i<2.2*hz;i++){
    t+=1000/hz;
    if(i<=0){x+=vx/hz;y+=vy/hz}
    box.paint(x,y,0,i===-hz,false,.695,gap,false,0,0,'',0,[900,900,600,600],
      true,0,0,true,0,0,i>=hz?(i-hz)/hz:-1,6);
    const b=read('catchBall');
    if(i>=hz && b){
      frames++;
      const age=(i-hz)/hz-b.extra;
      if(age<=.417) assert.deepEqual([b.x,b.y],[240,240],'ball ran away before the tap');
      if(age>=.24 && age<=.38) {
        const pad=CatRig.project(CatRig.solve(frame.pose)[b.key].foot);
        assert(Math.hypot(frame.x+pad.x*frame.scale-b.x,frame.y+pad.y*frame.scale-b.y)<2*frame.scale);
        pin++;
      }
      if(age>.50 && age<.62 && Math.hypot(b.x-240,b.y-240)>1)roll++;
    }
  }
  assert(pin>=4 && roll>=2 && frames>=.77*hz && frames<1.06*hz,'Incomplete gather '+[vx,vy,hz,gap,frames]);
}
console.log('32 directional and stationary catches passed');

// The ground roll ends between the paws and the belly. A slow escape
// gets one playful pat; a fast escape or real click owns the next frame.
for (const mode of ['near','fast','click','drag','reduce']) {
  const scale=.695;
  let contact,stroke=0,wasPatting=false,peak=0;
  for(let i=0;i<=300;i++) {
    t+=1000/60;
    const wake=i>=246;
    if(i===246 && mode==='reduce') read('motion.matches=true');
    const distance=mode==='fast'?18:mode==='near'?1:0;
    const x=5000-(wake?Math.min(18,i-245)*distance:0);
    box.paint(x,5000,i===246&&mode==='click'?1:0,i===0,false,scale,0,wake&&mode==='drag',
       0,0,'',0,[500,500,500,500],true,0,0,true,0,0,i>=60&&!wake?(i-60)/60:-1,6);
    if(i===74) contact=read('catchBall.x');
    if(i===101){
      const b=read('catchBall');
      assert(b.behind>.95 && b.opacity===0 && b.x>contact);
      assert(Math.abs(b.y-frame.y)<scale*3,'ball lifted above the floor');
      assert(Math.abs(b.x-frame.x)<scale*7,'missed the belly');
    }
    if(i===245)assert(read("orbit.guarding && catFrame.state==='sleep' && !oldBall"));
    if(wake){
      assert(!read("orbit.guarding || oldBall || catchBall"));
      const pat=read("orbit.search?.pat || 0");
      if(pat>.1 && !wasPatting)stroke++;
      wasPatting=pat>.1;peak=Math.max(peak,pat);
    }
  }
  assert(mode==='near' ? stroke===1 && peak>.9 : peak===0,mode+' '+[stroke,peak]);
  read('motion.matches=false');
}
console.log('Ground roll, sleeping cover, gentle pat, fast chase and input priority passed');

// The other side must be an equally valid entry point at the right edge.
for(const side of [1,-1])for(const hz of [30,60]){
  const margins=side>0?[600,600,500,500]:[1100,10,500,500];
  const xs=[],paws=[];
  for(let i=0;i<hz;i++){
    t+=1000/hz;
    const age=Math.max(0,i/hz-.135);
    box.paint(5000,5000,0,!i,false,.695,0,false,0,0,'',0,margins,true,0,0,true,0,0,-1,6,age);
    if(age<=0)continue;
    xs.push((frame.x-240)*side);
    paws.push(frame.pose.legFL.z);
  }
  assert(xs[0]-xs.at(-1)>40 && xs.at(-1)>25);
  // Still running during the opacity ramp, still stepping after it.
  const range=values=>Math.max(...values)-Math.min(...values);
  assert(range(paws.slice(0,Math.floor(.24*hz)))>10);
  assert(range(paws.slice(Math.ceil(.43*hz),Math.floor(.75*hz)))>8);
  assert(xs[Math.ceil(.45*hz)]-xs.at(-1)>9);
  assert(frame.pose.head.pitch>.16);
  assert(xs.every((x,i)=>!i || (x<=xs[i-1]+.5 && x>xs[i-1]-11)));
  assert(Math.max(...paws)-Math.min(...paws)>12);
}
console.log('Paw pin before roll and stride-driven arrival from both sides passed');

// Some stops stay in walk longer. None should return to a tall sitting pose
// after the paw closes. Sample both the screen-space gesture and rig state.
for(const hz of [30,60,120])for(const scale of [.5,.695,1,1.5])
for(const [vx,vy] of [[1100,0],[-1100,0],[0,850],[0,-850],[65,0],[-55,10],[0,6],[0,0]])
for(const gap of [0,60]){
  let x=100000,y=100000,extra=null,asleep=false;
  for(let i=-hz;i<3*hz;i++){
    t+=1000/hz;
    if(i<=0){x+=vx/hz;y+=vy/hz}
    const age=i>=hz?(i-hz)/hz:-1;
    const state=box.paint(x,y,0,i===-hz,false,scale,gap,false,0,0,'',0,[900,900,600,600],
      true,0,0,true,0,0,age,6);
    if(age>=0 && extra===null)extra=read('catchBall?.extra ?? null');
    if(extra!==null && age>=.66+extra){
      assert(frame.pose.head.y<34 && frame.pose.chest.y<17,'sat back up '+[hz,scale,vx,vy,gap,age]);
      if(age<1.61+extra && state==='sleep')asleep=true;
    }
  }
  assert(extra!==null && asleep,'missed nap '+[hz,scale,vx,vy,gap]);
}
console.log('192 moving and stationary stops flowed directly from scoop into sleep');

for(const kind of ['tiny','gentle','fast','accelerate']) {
  let x=5000,down,up,dip,runAt;
  for(let i=0;i<246;i++){
    const wake=i-201;
    t+=wake===0?125:1000/60;
    if(wake>=0){
      if(kind==='fast'||(kind==='accelerate' && wake>=9)) x-=16;
      else if(kind==='tiny') x-=wake===0?1:0;
      else if(wake<15)x-=.6;
    }
    const state=box.paint(x,5000,0,i===0,false,.695,0,false,0,0,'',0,
      [700,700,600,600],true,0,0,true,0,0,i>=60&&wake<0?(i-60)/60:-1,6);
    if(wake===-1)assert.equal(state,'sleep');
    if(wake<0)continue;
    if(state==='run' && runAt==null)runAt=wake;
    if(wake===10)down=frame.pose;
    if(wake===6)dip=frame.pose.head.y;
    if(wake===29)up=frame.pose;
    if(kind==='fast')assert(!read('orbit.search'));
    if(kind==='accelerate' && wake>15)assert(!read('orbit.search'));
  }
  if(kind==='tiny'||kind==='gentle'){
    assert(down.head.y<dip && down.head.pitch>.38 && down.eyes.lookY<-.55);
    assert(down.chest.y<16 && up.head.y>43 && up.eyes.open>.65);
    assert(up.head.yaw<down.head.yaw-.45);
  } else assert(runAt<=(kind==='fast'?13:22),kind+' took too long to chase '+runAt);
}
console.log('One-point wake, eyes under paws, head lift, immediate chase and acceleration passed');

// Sweep intermediate bearings too. An overshoot should look back along
// the sprint. A slow stop should keep the approach, including through ±π.
let checks=0;
for(const hz of [30,60,120]) for(const speed of [70,290,1080]) for(let deg=-180;deg<180;deg+=15) {
  const a=deg*Math.PI/180, ux=Math.sin(a),uy=Math.cos(a);
  const scale=hz===30 ? .5 : hz===60 ? .695 : 1.5;
  const gap=hz===120?24:0;
  let yaw,base,previous,pressed=false,slept=false,ran=false;
  const target=speed>680?a+Math.PI:a;
  const label=[hz,speed,deg].join('/');
  for(let i=-hz;i<=4.2*hz;i++) {
    const s=i/hz,wake=s>=3.3;
    t+=i===Math.ceil(3.3*hz)?125:1000/hz;
    const d=Math.min(0,s)*speed+(wake?Math.min(5,(s-3.3)*25+1):0)-Math.max(0,s-3.9)*680;
    const state=box.paint(5000+d*ux,5000+d*uy,0,i===-hz,false,scale,gap,false,0,0,'',0,
      [650,650,650,650],true,0,0,true,0,0,s>=1&&!wake?s-1:-1,6);
    const angle=frame.pose.root.yaw;
    if(i===Math.round(.9*hz)) {
      yaw=angle;
      base={x:frame.x,y:frame.y};
      assert(Math.abs(CatPose.wrap(yaw-target))<.45,'lost approach '+[label,yaw,target]);
      const dot=(240-frame.x)*Math.sin(target)+(240-frame.y+7*scale)*Math.cos(target);
      assert(dot>15*scale,'wrong side of pointer '+[label,dot]);
    }
    if(yaw!=null && s<3.9) {
      assert(Math.abs(CatPose.wrap(angle-yaw))<.17,'rotated during rest '+[label,s,angle,yaw]);
      const b=s>=1 && s<2.2 && read('catchBall');
      if(b && s-1-b.extra>=.24 && s-1-b.extra<=.38) {
        const pad=CatRig.project(CatRig.solve(frame.pose)[b.key].foot);
        assert(Math.hypot(frame.x+pad.x*scale-b.x,frame.y+pad.y*scale-b.y)<2*scale,'missed pin '+label);
        pressed=true;
      }
      if(state==='sleep'&&!wake) {
        assert(Math.hypot(frame.x-base.x,frame.y-base.y)<2,'slid while asleep '+label);
        slept=true;
      }
    }
    if(s>=3.9) {
      assert(Math.abs(CatPose.wrap(angle-previous))<.51,'turn skipped frames '+[label,s]);
      if(state==='run') ran=true;
    }
    previous=angle;
  }
  assert(pressed&&slept&&ran,'incomplete sequence '+[label,pressed,slept,ran]);
  checks++;
}
console.log(checks,'multi-angle stops, paw contacts, naps, nudges and reversals passed');

// Pass along a reserved Dock edge, pause over an icon, and drag away.
// A protected click must not re-center the body over the active icon.
let dockFrames=0;
for(const side of [-1,0,1]) for(const scale of [.5,.695,1,1.5]) for(const gap of [0,60]){
  const inset=59, dock=[side===1?inset:0,side===-1?inset:0,side?0:inset];
  for(let i=0;i<195;i++){
    const off=Math.max(12,190-i*3)+(i>177?(i-177)*3:0);
    const slide=355+Math.min(i,100)*2;
    const x=side===1?off:side===-1?1512-off:slide;
    const y=side?slide:982-off;
    const held=i>=164;
    t+=1000/60;
    box.paint(x,y,+(i===115),i===0,false,scale,gap,held,0,0,'',0,
      [x,1512-x,y,982-y],true,0,0,true,0,0,-1,6,-1,dock);
    if(off<inset && !held){
      const clearance=off+(side?side*(frame.x-240):240-frame.y)-inset;
      assert(clearance>=(side?54:17)*scale,'body in Dock '+[i,side,scale,gap,clearance]);
      dockFrames++;
    }
    if(held && i>170){
      const a=box.paws(frame.pose);
      assert(Math.hypot(frame.x+a.x*scale-240,frame.y+a.y*scale-240)<.001,'Dock drag drift');
    }
  }
}
console.log(dockFrames,'Dock clearance frames plus drag handoff passed');

// A link gets one glance. It must not move the hotspot or fight a click.
function linkHover(enabled) {
  const rows=[];
  for(let i=0;i<88;i++) {
    t+=1000/60;
    const state=box.paint(800,600,+(i===82),i===0,false,.695,0,false,0,0,'',0,
      [800,600,500,500],true,0,0,true,0,0,-1,6,-1,null,enabled&&i>=22?1:0);
    rows.push({x:frame.x,y:frame.y,h:frame.pose.head.y,state});
  }
  return rows;
}
const regular=linkHover(false), link=linkHover(true);
for(const i of [22,30,49,80,83]) {
  assert.equal(regular[i].x,link[i].x);
  assert.equal(regular[i].y,link[i].y);
  assert.equal(regular[i].state,link[i].state);
}
assert(link[30].h<regular[30].h-1.5);
assert(Math.abs(link[49].h-regular[49].h)<.1);
assert(link.some(row=>row.state==='pawLeft'));
console.log('One-shot link glance, same hotspot and click priority passed');

// The last diagonal move can leave the controller anchor just over two
// units away. A stationary cat must not wake as the ball passes under it.
const kinds=new Set();
for(const deg of [-76,-24,54]) {
  const a=deg*Math.PI/180;
  let dream=false,rest;
  for(let i=-85;i<240;i++){
    t+=i<155 ? 1000/60 : 125;
    const d=Math.min(0,i)*2;
    const age=i<60 ? -1 : (Math.min(i,154)-60)/60+Math.max(0,i-154)/8;
    const state=box.paint(5000+d*Math.sin(a),5000+d*Math.cos(a),0,i===-85,false,1,0,false,
      0,0,'',0,[600,600,600,600],true,0,0,true,0,0,age,7);
    if(i===114){
      rest=read('orbit.rest');
      assert.equal(state,'lieDown');
      kinds.add(rest.kind);
      const original=read('catFrame.pose');
      const pose=frame.pose;
      if(rest.kind===0)assert(Math.abs(pose.head.roll)>Math.abs(original.head.roll)+.1);
      if(rest.kind===1)assert(pose.eyes.open<.05 && Math.max(pose.earL.splay,pose.earR.splay)>.35);
      if(rest.kind===2)assert(Math.abs(pose.tail.side)>Math.abs(original.tail.side)+.12);
    }
    if(i>=150){
      assert.equal(state,'sleep');
      const base=read('catFrame.pose');
      const twitch=frame.pose.earL.splay+frame.pose.earR.splay-base.earL.splay-base.earR.splay>.12 ||
        Math.abs(Math.abs(frame.pose.tail.curlSide)-Math.abs(base.tail.curlSide))>.12;
      if(twitch) {
        assert(Math.abs(age-rest.start-6-2*rest.kind)<1.25);
        dream=true;
      }
    }
  }
  assert(dream);
}
assert.equal(kinds.size,3);
console.log('Three settling gestures, diagonal stops and low-rate sleep flicks passed');

'use strict';
const canvas=document.querySelector('canvas'), ctx=canvas.getContext('2d');
ctx.scale(2,2);
let cat, last, px, py, dragging=false, pull=0, facing=0, gap=0;
const motion=matchMedia('(prefers-reduced-motion: reduce)');
function paws(pose) {
  const sk=CatRig.solve(pose);
  const l=CatRig.project(sk.legFL.foot), r=CatRig.project(sk.legFR.foot);
  return {x:(l.x+r.x)/2,y:(l.y+r.y)/2};
}
// The panel tracks the screen. Only local displacements go into the rig.
// Limit a single pose step, never the actual mouse or the native dot.
let worldX,worldY,orbit;
const limit=(x,lo,hi)=>Math.max(lo,Math.min(hi,x));
// The resting clips curl towards the camera for a left-facing cat. Reflect
// local joints for a right-facing cat, keeping markings and Zzz upright.
function restPose(p, weight) {
  if(weight<.001) return p;
  const q={...p};
  for(const key of ['chest','pelvis','head']) {
    const part=p[key];
    q[key]={...part,x:-part.x,roll:-part.roll};
  }
  q.head.yaw=-p.head.yaw;
  q.tail={...p.tail,side:-p.tail.side,curlSide:-p.tail.curlSide};
  q.eyes={...p.eyes,lookX:-p.eyes.lookX};
  q.earL=p.earR; q.earR=p.earL;
  for(const [a,b] of [['legFL','legFR'],['legBL','legBR']]) {
    q[a]={...p[b],x:-p[b].x}; q[b]={...p[a],x:-p[a].x};
  }
  return weight>.999 ? q : CatPose.lerp(p,q,weight);
}
// At a rear view take a small offset on the approach side. Keep that side
// through vertical jitter so the dot stays clear of the ears and tail.
function viewYaw(dx,dy,side) {
  const yaw=Math.atan2(dx,dy);
  const angle=yaw-.14*Math.sin(yaw);
  const back=ease((Math.abs(yaw)-2.10)/.81);
  return CatPose.wrap(angle+CatPose.wrap(side*2.74-angle)*back);
}
// Remember the approach over a short length of trail, independent of frame
// rate. Sub-threshold movement (including a waking nudge) keeps the last view.
function approach(o,x,y,travel,scale,dt,velocity,blocked) {
  const a=o.trail??(o.trail={x,y,quiet:0,mix:0});
  if(blocked || (!travel && a.quiet>.12)) {a.x=x;a.y=y;}
  a.quiet=travel ? 0 : a.quiet+dt;
  const dx=x-a.x,dy=y-a.y,d=Math.hypot(dx,dy);
  const length=Math.max(14,21*scale);
  if(!blocked && travel && d>=length*.8) {
    if(Math.abs(dx)>.24*d) a.side=Math.sign(dx);
    else if(a.side==null) a.side=-o.side;
    o.restYaw=viewYaw(dx,dy,a.side);
    if(d>length) {a.x=x-dx*length/d; a.y=y-dy*length/d;}
  }
  // Keep the chasing orbit at speed. Gradually shorten its last step onto
  // the floor at the same bearing, even if the controller enters sit early.
  const mix=blocked || o.restYaw==null ? 0 : 1-ease((velocity-30)/135);
  a.mix+=(mix-a.mix)*(1-Math.exp(-dt/(mix>a.mix ? .065 : .042)));
  if(Math.abs(mix-a.mix)<.001) a.mix=mix;
}
// Screen-space footprint of the final stance. Allow extra space for the
// head and ears when looking away, leaving the dot visible above the back.
function stance(yaw,span,scale) {
  const depth=Math.cos(yaw);
  const clearance=12*scale*ease((-depth-.56)/.34);
  return {x:-Math.sin(yaw)*span*(.86+.28*Math.max(0,-depth)**3)-Math.sign(yaw)*clearance,
    y:7*scale-depth*span*(.50+.32*Math.max(0,-depth))};
}
// Remember a short, straight sprint. A pause after a slow approach, a tap,
// or a reversal between two samples must not start a run past the pointer.
function updateCoast(o,x,y,mx,my,speed,dt,scale,span,lift,margins,cancel) {
  if(cancel || o.watch>.1 || o.bend>.28) {
    o.sprint=null; o.coast=null;
    return;
  }
  if(o.coast) {
    const a=o.coast;
    a.time+=dt;
    if(Math.hypot(x-a.x,y-a.y)<2 && a.time<a.duration+.42) return;
    o.coast=null;
  }
  let r=o.sprint;
  if(speed>=680) {
    const travel=speed*dt,ux=mx/travel,uy=my/travel;
    if(!r || ux*r.ux+uy*r.uy<.88)
      r=o.sprint={distance:0,age:0};
    r.ux=ux; r.uy=uy; r.speed=speed;
    r.distance+=travel; r.age+=dt; r.slow=0;
    return;
  }
  if(!r) return;
  r.slow+=dt;
  if(r.slow>.078 || mx*r.ux+my*r.uy< -1.5) {o.sprint=null;return;}
  if(o.still<.024) return;
  o.sprint=null;
  if(r.distance<Math.max(72,105*scale) || r.age<.046) return;
  const b=o.body,dx=b.x-x,dy=b.y-y;
  const side=Math.abs(r.ux)>.24 ? Math.sign(r.ux) : o.side;
  const along=(dx*r.ux+(dy-lift)*r.uy);
  if(along> -12*scale) return;
  const restYaw=viewYaw(-r.ux,-r.uy,-side);
  const {x:endX,y:endY}=stance(restYaw,span,scale);
  if(margins) {
    const [left,right,top,bottom]=margins;
    if((side>0?right:left)<Math.abs(endX)+46*scale ||
       top<Math.max(104*scale,86*scale-endY) || bottom<Math.max(75*scale,endY+35*scale) || (left<210 && top<162)) return;
  }
  const power=limit((r.speed-680)/900,0,1);
  const passX=endX+side*scale*(2+6*power)*Math.abs(r.ux);
  const passY=endY+scale*r.uy*(r.uy>0?15:11);
  const duration=limit(Math.hypot(dx-passX,dy-passY)/(440+power*145),.19,.32);
  const strideX=passX-dx,strideY=passY-dy;
  const easeIn=(d,step)=>Math.abs(d)<3 ? 0 : d*limit(step/dt*duration/d,1.25,2.15);
  const arc=Math.abs(r.ux)*Math.min(scale*29,Math.max(0,scale*14+dy*.45));
  const diagonal=limit(-r.uy*1.55,0,1);
  const startX=easeIn(strideX,b.stepX),startY=easeIn(strideY,b.stepY);
  const heading=o.heading??Math.atan2(r.ux,r.uy/floorDepth);
  const turn=CatPose.wrap(restYaw-heading);
  o.restYaw=restYaw;
  o.coast={x,y,dx,dy,side,heading,turn,passX,passY,endX,endY,time:dt,duration,
    startX,startY,arcY:arc*(1-diagonal*1.65),arcX:side*arc*.57*diagonal,
    ux:r.ux,uy:r.uy,lift,
    head:o.lastHead??0};
  o.landed=0;
  o.plant=null;
}
function coastBody(o,dt) {
  const a=o.coast,b=o.body;
  // A Hermite curve keeps the incoming velocity and eases to rest.
  // Bow the path around the hotspot while the native dot stays fixed.
  const t=limit(a.time/a.duration,0,1);
  const ease=t*t*(3-2*t), tangent=t*(1-t)*(1-t);
  const settle=limit((a.time-a.duration-.045)/.245,0,1);
  const back=settle*settle*(3-2*settle);
  const arc=16*t*t*(1-t)*(1-t);
  const x=a.x+a.dx+(a.passX-a.dx)*ease+a.startX*tangent+a.arcX*arc+(a.endX-a.passX)*back;
  const y=a.y+a.dy+(a.passY-a.dy)*ease+a.startY*tangent
    -a.arcY*arc+(a.endY-a.passY)*back;
  b.stepX=x-b.x; b.stepY=y-b.y;
  b.vx=b.stepX/dt; b.vy=b.stepY/dt;
  b.x=x; b.y=y;
  // Ease the cadence after passing the point, before stepping round to face it.
  a.braking=t<1 && (x-a.x)*a.ux+(y-a.y-a.lift)*a.uy>0;
  if((a.braking || t>=1) && !o.landed) {
    o.angle=Math.atan2(a.endY-a.lift,a.endX);o.side=a.side;o.omega=0;
    o.landed=a.side;
  }
  const pivot=limit((a.time-a.duration+.015)/.29,0,1);
  a.pivot=pivot*pivot*(3-2*pivot);
  const look=limit((a.time-a.duration+.058)/.13,0,1);
  a.look=look*look*(3-2*look);
}
function glance(o,p) {
  const a=o.coast;
  const lead=limit(a.turn,-.86,.86)*a.look*(1-a.pivot);
  const fade=limit((a.time-a.duration-.265)/.12,0,1);
  const yaw=a.head*(1-limit(a.time/.12,0,1))+lead;
  return {...p,head:{...p.head,yaw:yaw+(p.head.yaw-yaw)*fade},
    eyes:{...p.eyes,lookX:p.eyes.lookX+(Math.sign(a.turn)*a.look-p.eyes.lookX)*(1-a.pivot)}};
}

function facePointer(o,p,dx,scale,state,dt,drag) {
  const resting=['sit','lieDown','sleep','loading','wake'].includes(state);
  const standing=['idle','walk','run'].includes(state) && (o.still>.075 || o.gentle);
  const walking=['walk','run','idle'].includes(state);
  const aim=(resting || standing || ((o.watch>.25 || o.trail.mix>.7) && walking)) && !drag;
  if(Math.abs(dx)>6*scale) o.lookSide=-Math.sign(dx);
  const rest=motion.matches ? null : o.restYaw;
  const bearing=o.rail>.5 ? o.railYaw : rest;
  const side=bearing!=null && Math.abs(Math.sin(bearing))>.13 ? Math.sign(bearing) : o.lookSide ?? -o.side;
  // Lead with the gaze, then turn the shoulders towards the path in floor space.
  // Keep enough of the original pose for the tilt on a fast turn.
  let turn=aim ? (rest ?? side*1.13) : p.root.yaw;
  if(walking && !aim && !drag && !motion.matches) {
    const body=o.body;
    const weight=o.bend*.72,k=weight/dt;
    const bearing=Math.atan2(o.vx*(1-weight)+k*body.stepX,(o.vy*(1-weight)+k*body.stepY)/.375);
    const steer=limit((Math.hypot(o.vx,o.vy)-35)/150,0,.64);
    turn+=CatPose.wrap(bearing-turn)*Math.max(steer,o.bend);
  }
  if(o.landed && state.startsWith('paw')) turn=-o.landed*Math.abs(CatPose.wrap(turn));
  if(aim && o.rail) turn+=CatPose.wrap(o.railYaw-turn)*o.rail;
  const current=o.heading ?? p.root.yaw;
  const delta=CatPose.wrap(turn-current);
  // Follow the arc as it settles, preserving a continuous yaw when waking.
  const limitStep=(aim?10:walking?14+2*o.bend:20)*Math.min(.024,dt);
  const special=['spinFall','roll','purr360'].includes(state);
  const next=aim || walking ? delta*(1-Math.exp(-dt/(aim ? .065 : .033))) : delta;
  o.heading=drag||special ? p.root.yaw : CatPose.wrap(current+limit(next,-limitStep,limitStep));
  if(aim && Math.abs(delta)<.0001) o.heading=turn;
  if(o.coast) o.heading=CatPose.wrap(o.coast.heading+o.coast.turn*o.coast.pivot);
  const mirror=o.coast ? (o.coast.side<0 ? o.coast.pivot : 0) : aim && side>0 ? 1 : 0;
  o.reflect=(o.reflect||0)+(mirror-(o.reflect||0))*(1-Math.exp(-dt/.067));
  if(drag || special) o.reflect=0;
  const q=restPose(p,o.reflect);
  // Curl the chin towards the paws in a frontal view. In profile the
  // original clip already places the cheek on the near paw.
  const front=ease((Math.cos(o.heading)-.62)/.38);
  if(front && resting) return {...q,root:{...q.root,yaw:o.heading},
    head:{...q.head,yaw:q.head.yaw*(1-.77*front),roll:q.head.roll*(1-.52*front)}};
  return {...q,root:{...q.root,yaw:o.heading}};
}
// Keep the cat's origin in screen space. A small motion changes the distance
// to the pointer first; it doesn't translate a sleeping cat with its window.
function followBody(o,tx,ty,dt,scale,state,direct) {
  const b=o.body;
  const oldX=b.x, oldY=b.y;
  const distance=Math.hypot(tx-b.x,ty-b.y);
  const resting=['sit','lieDown','sleep','wake'].includes(state);
  if(resting) b.rise=0;
  else b.rise=Math.min(1,(b.rise??1)+dt/.23);
  if(direct) {
    b.x=tx; b.y=ty; b.vx=b.vy=0;
  } else if((resting && distance<118*scale) ||
            (distance<2.6 && Math.hypot(b.vx,b.vy)<1)) {
    b.vx=b.vy=0;
  } else {
    // Critically damped integration with a shorter response on a long run.
    const fast=limit((distance/scale-52)/112,0,1)*(1-.48*o.bend);
    const chasing=limit((Math.hypot(o.vx,o.vy)-125)/365,0,1);
    const rate=state.startsWith('paw') ? 46 :
      (14+7*b.rise)+fast*(10+46*b.rise)+chasing*13*b.rise;
    const decay=Math.exp(-dt*rate);
    for(const [key,vel,target] of [['x','vx',tx],['y','vy',ty]]) {
      const d=b[key]-target, c=b[vel]+rate*d;
      b[key]=target+(d+c*dt)*decay;
      b[vel]=(b[vel]-rate*c*dt)*decay;
    }
  }
  // The native panel already caps large jumps. Bound the residual on this
  // finite canvas, without clipping the first steps after a small movement.
  const lag=Math.hypot(tx-b.x,ty-b.y);
  const budget=Math.max(44,Math.min(72,90*scale));
  if(lag>budget) {
    const k=budget/lag;
    b.x=tx+(b.x-tx)*k; b.y=ty+(b.y-ty)*k;
    b.vx*=k; b.vy*=k;
  }
  b.stepX=b.x-oldX; b.stepY=b.y-oldY;
}
// The last short steps after the mouse stops still need a gait. Use the
// original walking poses, advancing by distance travelled, including backing up.
function shortSteps(o,p,state,dt,scale,drag) {
  const b=o.body, yaw=p.root.yaw;
  const stride=(b.stepX*Math.sin(yaw)+b.stepY*Math.cos(yaw)/.375)/scale;
  const speed=Math.abs(stride)/dt;
  const enabled=!drag && !motion.matches && ['idle','walk','run'].includes(state);
  const strength=enabled && (o.gentle || o.still>.045) ? limit(speed/33,0,1)*limit((290-speed)/100,0,1) : 0;
  o.steps+=(strength-o.steps)*(1-Math.exp(-dt/(strength>o.steps ? .033 : .062)));
  if(!enabled) o.steps=0;
  const hold=enabled && o.still<.18 && (o.excursion<4 || o.watch>.2) &&
      Math.hypot(b.stepX,b.stepY)<dt*12 && Math.abs(o.omega)<1;
  o.settle=enabled ? (o.settle||0)+((hold?1:0)-(o.settle||0))*(1-Math.exp(-dt/.05)) : 0;
  if(o.steps<.005 && o.settle<.005) return p;
  o.phase=(o.phase+limit(stride/40,-dt*4.5,dt*4.5)+1)%1;
  const gait=CatClips.clips.walk.pose(o.phase);
  const quiet=o.settle>.005 ? CatClips.clips.idle.pose(0) : null;
  const q={...p};
  for(const key of ['legFL','legFR','legBL','legBR','chest','pelvis']) {
    const weight=o.steps*(key.startsWith('leg')?1:.55);
    const part=q[key]={...p[key]};
    for(const field in part) {
      part[field]+=(gait[key][field]-part[field])*weight;
      if(quiet && key.startsWith('leg')) part[field]+=(quiet[key][field]-part[field])*o.settle;
    }
  }
  return q;
}
// A small change of direction gets a glance. A close, playful reversal perks
// one ear; sustained runs flatten the ears and a stop compresses the forequarters.
function attention(o,p,state,scale,dt,dx,dy,speed) {
  const running=state==='run';
  const a=o.attention??(o.attention={vx:0,vy:0,ear:0,focus:0,brake:0,run:0,cool:0,look:0,pitch:0});
  const speed0=Math.hypot(a.vx,a.vy);
  const reversal=(o.vx*a.vx+o.vy*a.vy)<-.28*speed*speed0;
  a.cool-=dt;
  if(a.cool<=0 && speed0>8 && speed>8 && reversal) {
    a.ear=1;a.side=o.vx>0;a.cool=.55;
  }
  const follow=1-Math.exp(-dt/.085);
  a.vx+=(o.vx-a.vx)*follow;a.vy+=(o.vy-a.vy)*follow;
  a.ear*=Math.exp(-dt/.15);
  a.brake+=(limit((speed0-speed-85)/370,0,1)-a.brake)*(1-Math.exp(-dt/.054));
  a.run+=((running?limit(speed/470,0,1):0)-a.run)*follow;

  const target=Math.atan2(-dx+o.vx*.036,(7*scale-dy)/floorDepth+o.vy*.04);
  const angle=CatPose.wrap(target-p.root.yaw);
  const close=limit(1-speed/260,0,1);
  const engaged=Math.max(o.watch,limit(speed/24,0,1)*close);
  a.focus+=(engaged-a.focus)*(1-Math.exp(-dt/(engaged>a.focus ? .04 : .23)));
  a.look+=(limit(angle,-.64,.64)-a.look)*(1-Math.exp(-dt/.048));
  a.pitch+=(limit((dy/scale+14)/65,-.36,.4)-a.pitch)*follow;
  const focus=a.focus;
  if(focus+a.ear+a.run+a.brake<.005) return p;
  const q={...p},brake=a.brake;
  // Keep the hips raised and give only the tip of the tail a quick twitch.
  const stalk=state==='sit'?0:o.watch;
  const twitch=Math.sin(o.beat)*stalk;
  q.head={...p.head,yaw:p.head.yaw*(1-.7*focus)+a.look*focus,
    pitch:p.head.pitch+a.pitch*focus+.085*brake,
    y:p.head.y-3.1*brake-1.4*focus-5.2*stalk,z:p.head.z+2.4*stalk,roll:p.head.roll+.085*a.ear*(a.side?1:-1)};
  q.chest={...p.chest,y:p.chest.y-2.3*brake-1.1*focus-4.8*stalk};
  q.eyes={...p.eyes,lookX:limit(p.eyes.lookX*(1-focus)+a.look*1.5*focus,-1,1)};
  const ear=a.side?'earL':'earR';
  for(const k of ['earL','earR']) q[k]={...p[k],pitch:p[k].pitch+.17*a.run,
    splay:p[k].splay+(k===ear ? .32 : .07)*a.ear};
  q.tail={...p.tail,curlUp:p.tail.curlUp+.24*brake+.16*a.ear+.18*twitch,curlSide:p.tail.curlSide+.38*twitch};
  return q;
}

// Reproject the supporting paws after the follow and turn adjustments. Release
// on lift or at the reach limit rather than pinning an overextended leg.
const legs=['legFL','legFR','legBL','legBR'];
function groundPaws(o,p,walking,x,y,scale,dt) {
  if(!walking || p.root.y>2 || Math.abs(p.root.roll)>.1) {o.contacts=null;return p;}
  const c=Math.cos(p.root.yaw),s=Math.sin(p.root.yaw);
  const feet=o.contacts??(o.contacts={});
  let out=p;
  for(const key of legs){
    const l=p[key],f=feet[key];
    const u=x+scale*(c*l.x+s*l.z),v=y+.375*scale*(c*l.z-s*l.x);
    if(!f){feet[key]={u,v,lift:l.y};continue}
    if(l.y<1.1 && f.lift<1.1){
      const du=(f.u-u)/scale,dv=(f.v-v)/(.375*scale);
      const weight=limit(1-l.y/1.1,0,1)*Math.min(.94,7.5/Math.max(.01,Math.hypot(du,dv)));
      if(out===p) out={...p};
      out[key]={...l,x:l.x+weight*(c*du-s*dv),z:l.z+weight*(s*du+c*dv)};
      f.u=u+(f.u-u)*weight;f.v=v+(f.v-v)*weight;
    }else {f.u=u;f.v=v}
    f.lift=l.y;
  }
  return out;
}
// The controller's foot placements precede orbit steering and the drag anchor.
// Use the displayed transform for a diagonal trot on bends and alternating
// hind steps while both forepaws hold the pointer.
const floorDepth=Math.sin(CatRig.ELEVATION);
function cornerSteps(o,p,x,y,scale,dt,drag,walking,swat) {
  if(motion.matches || (!walking && !drag && !swat)) {o.trot=null;return p;}
  const yaw=p.root.yaw;
  const t=o.trot??(o.trot={x,y,yaw,phase:.025,mix:0,feet:null,speed:0});
  if(swat && !drag) {
    t.x=x; t.y=y; t.yaw=yaw; t.mix=0; t.feet=null; t.speed=0;
    return p;
  }
  const turn=CatPose.wrap(yaw-t.yaw);
  const dx=(x-t.x)/scale,dz=(y-t.y)/(floorDepth*scale);
  t.x=x; t.y=y; t.yaw=yaw;
  const turning=o.bend>.14 || (Math.abs(turn)>dt*7 && o.still<.05 && !o.plant);
  const active=drag || !!o.coast || (turning && o.watch<.12 && !o.gentle);
  if(!active && !t.mix) return p;
  const c=Math.cos(yaw),s=Math.sin(yaw);
  const lateral=c*dx-s*dz,forward=s*dx+c*dz;
  const distance=Math.hypot(lateral-(drag?20*turn:0),forward,turn*(drag?11:19));
  const speed=distance/dt;
  const blend=1-Math.exp(-dt/(active ? .023 : .055));
  t.mix+=((active?1:0)-t.mix)*blend;
  if(t.mix<.01 && !active) {t.feet=null;t.speed=0;t.mix=0;return p;}
  t.feet??={};
  t.speed+=(Math.min(2000,speed)-t.speed)*(1-Math.exp(-dt/.05));
  const length=drag ? 36+18*limit(t.speed/210,0,1) : 80;
  const rate=limit((t.speed+speed)*.5/length,0,o.coast?.braking ? 5.5 : 6.1);
  const step=Math.min(.23,dt*rate);
  t.phase=(t.phase+step)%1;
  const stride=limit(Math.max(speed,t.speed)/Math.max(rate,.1),0,225);
  const duty=limit(41/Math.max(1,stride),.22,.46);
  const strength=limit(Math.max(t.speed,.45*speed)/90,0,1);
  const weight=t.mix;
  const q={...p};
  // Shift weight toward the loaded diagonal. Keep the drag anchor unchanged.
  const pulse=Math.cos((t.phase-duty/2)*Math.PI*2);
  const bob=(1-pulse*pulse)*strength;
  const bank=limit(-turn/dt*.011,-.13,.13);
  const hip=drag?-21:-16;
  const hips=p.pelvis;
  q.pelvis={...hips,y:hips.y+weight*((drag?30:26)+3*bob-hips.y),
    roll:hips.roll+weight*(pulse*.065*strength+bank*.6-hips.roll)};
  if(!drag) {
    q.pelvis.z+=weight*(hip-hips.z);
    q.chest={...p.chest,y:p.chest.y+weight*(27+3.5*bob-p.chest.y),
      z:p.chest.z+weight*(14-p.chest.z),roll:p.chest.roll+weight*(bank-p.chest.roll)};
    q.head={...p.head,y:p.head.y+weight*(47+3*bob-p.head.y)};
    q.root={...p.root,y:p.root.y*(1-weight)};
  }
  const cos=Math.cos(turn),sin=Math.sin(turn);
  // Stagger hind and fore contact slightly on tighter turns.
  const stagger=drag ? 0 : limit(Math.abs(turn)/dt*.005,0,.055);
  for(let i=drag?2:0;i<4;i++) {
    const key=legs[i],leg=p[key],side=i%2?-1:1;
    const ax=side*(i<2?8:9),az=i<2?19:hip;
    const phase=(t.phase+((i===0 || i===3) ? .5 : 0)+(i<2?stagger:0))%1;
    const f=t.feet[key]??(t.feet[key]={x:ax,z:az,down:false});
    const vx=lateral+ax*(1-cos)+az*sin,vz=forward+az*(1-cos)-ax*sin;
    const cap=Math.min(duty/(2*Math.max(step,.001)),20/Math.max(.01,Math.hypot(vx,vz)));
    const leadX=limit(vx*cap,-12,12),leadZ=vz*cap;
    let lx,lz,lift=0,curl=0;
    // If braking forced an early lift, finish that swing before landing again.
    if(phase>=duty || !o.coast) f.early=false;
    let onGround=phase<duty && !f.early;
    if(onGround) {
      // Transform a fixed floor point back into this frame's local coordinates.
      if(f.down) {
        lx=f.x*cos-f.z*sin-lateral;
        lz=f.x*sin+f.z*cos-forward;
        // A toe must leave the floor when the next support point would
        // overextend the limb, even on a delayed frame or an abrupt turn.
        if(Math.abs(lx-ax)>14 || Math.abs(lz-az)>22) {
          onGround=false;
          f.early=!!o.coast;
          lift=limit(Math.hypot(lx-ax,lz-az)-18,1,5);
          curl=lift*.05;
        }
      } else {
        lx=ax+leadX*(1-2*phase/duty);
        lz=az+leadZ*(1-2*phase/duty);
      }
    } else {
      const u=limit((phase-duty)/(1-duty),0,1),wave=Math.sin(Math.PI*u);
      // Match ground velocity at toe-off and touchdown. This keeps the
      // foot moving backwards relative to the body just before landing.
      const a=u*u*(3-2*u);
      const path=2*a-1-2*(1-duty)/duty*u*(1-u)*(1-2*u);
      lx=ax+leadX*path;
      lz=az+leadZ*path;
      if(f.down) {
        f.offX=f.x*cos-f.z*sin-lateral-lx;
        f.offZ=f.x*sin+f.z*cos-forward-lz;
      }
      // Ease out of the actual print when a pivot changes the stride.
      const carry=limit(1-u*2,0,1)**2;
      lx+=(f.offX||0)*carry;
      lz+=(f.offZ||0)*carry;
      lift=f.early?2:wave*strength*(drag?9:12);
      curl=.66*wave*strength;
    }
    f.down=onGround;
    f.x=ax+limit(lx-ax,-14,14);f.z=az+limit(lz-az,-23,23);
    q[key]={...leg,x:leg.x+(f.x-leg.x)*weight,z:leg.z+(f.z-leg.z)*weight,
      y:leg.y+(lift-leg.y)*weight,curl:leg.curl+(curl-leg.curl)*weight};
  }
  return q;
}

// Animate only three small composited glyphs between low-rate body frames.
const marks=document.getElementById?.('sleep-marks');
let marksAnchor;
function sleepMarks(p,state,x,y,scale) {
  if(!marks) return p;
  const show=!motion.matches && p.fx.zzz>.01 && ['lieDown','sleep','wake'].includes(state);
  if(!show) {
    if(marksAnchor) {marks.hidden=true;marksAnchor=null;}
    return p;
  }
  const side=Math.sign(p.root.yaw);
  if(!marksAnchor || x!==marksAnchor.x || y!==marksAnchor.y ||
     scale!==marksAnchor.scale || side!==marksAnchor.side) {
    const head=CatRig.project(CatRig.solve(p).head);
    marks.style.transform='translate('+ (x+head.x*scale)+'px,'+(y+head.y*scale)+'px) scale('+scale+')';
    marksAnchor={x,y,scale,side};
    marks.hidden=false;
  }
  if(p.fx.zzz!==marksAnchor.opacity) {
    marks.style.opacity=p.fx.zzz;
    marksAnchor.opacity=p.fx.zzz;
  }
  return {...p,fx:{...p.fx,zzz:0}};
}
// During sustained sleep reuse one cycle of body poses. Discard the sheet on wake.
let nap;
function drawNap(p,x,y,scale,coat) {
  const w=Math.ceil(158*scale)+4,h=Math.ceil(114*scale)+4;
  const ox=Math.floor(w/2),oy=Math.floor(h*.65);
  const yaw=p.root.yaw;
  // 6 by 5 tiles, at Retina density. Fall back to the rig for larger coats.
  if(w*h*30*16>8*1024*1024 || !ctx.drawImage ||
    p.spinner.alpha || p.fx.meow || p.fx.hearts || p.fx.stars || p.fx.purr) return false;
  if(!nap || nap.scale!==scale || nap.coat!==coat || nap.yaw!==yaw) {
    const sheet=document.createElement('canvas');
    sheet.width=w*12; sheet.height=h*10;
    const pen=sheet.getContext('2d');
    if(!pen) return false;
    pen.scale(2,2);
    nap={scale,coat,yaw,sheet,pen,tiles:new Set()};
  }
  const tile=Math.round(p.fx.phase*30)%30;
  const u=tile%6*w,v=Math.floor(tile/6)*h;
  if(!nap.tiles.has(tile)) {
    drawCat(nap.pen,p,{x:u+ox,y:v+oy,scale,coat,fx:false});
    nap.tiles.add(tile);
  }
  ctx.drawImage(nap.sheet,u*2,v*2,w*2,h*2,x-ox,y-oy,w,h);
  CatRig.drawFx(ctx,p,{x,y,scale});
  return true;
}
// The rig projects a shallower skull in profile. Adjust its public dimensions
// only during the synchronous draw so the eyes, fur and silhouette agree.
function drawCat(pen,p,options) {
  const skull=CatRig.DIM.skull;
  const yaw=p.root.yaw+p.head.yaw, sin=Math.sin(yaw), side=sin*sin;
  // Offset the tips in depth as the ears overlap. Ease out again toward
  // the back of the head and preserve the original ear flicks.
  const tip=.21*side*sin*limit((Math.cos(yaw)+.19)/.21,0,1);
  if(Math.abs(tip)>.001) p={...p,earL:{...p.earL,pitch:p.earL.pitch-tip},
    earR:{...p.earR,pitch:p.earR.pitch+tip}};
  const height=skull[1],depth=skull[2];
  skull[1]=height+1.7*side;
  skull[2]=depth+3.3*side;
  try { return CatRig.draw(pen,p,options); }
  finally { skull[1]=height; skull[2]=depth; }
}

// The ball lies still until the near paw has landed AND held its weight.
// Only the cat closes the gap. Anchor the projected pad in screen space,
// including when the native cursor has moved within the stationary panel.
const ease=t=>{t=limit(t,0,1);return t*t*(3-2*t);};
let catchBall, oldBall, releasePaw;
let nextRest=0;
function gather(p,age,diameter,hx,hy,x,y,scale,blocked) {
  if(age<0 || motion.matches || blocked) {catchBall=null;return p;}
  if(!catchBall) {
    const side=orbit.reflect>.5?-1:1;
    const key=side>0?'legFL':'legFR';
    const clip=CatClips.clips[side>0?'pawLeft':'pawRight'].pose(.55,p.root.yaw);
    const rear=Math.max(0,-Math.cos(p.root.yaw));
    const pin={...p,root:{...p.root,yaw:p.root.yaw+side*.16*rear},
      head:{...clip.head,pitch:.32,yaw:side*.12,z:23,y:46},
      chest:{...clip.chest,y:23,z:21},
      [key]:{...clip[key],x:side*(3+rear*5),y:10,z:47,curl:.14}};
    const pad=CatRig.project(CatRig.solve(pin)[key].foot);
    const fromX=240+hx,fromY=240+hy;
    const pinX=fromX-pad.x*scale, pinY=fromY-pad.y*scale-1.2*scale;
    const step=Math.hypot(pinX-x,pinY-y)/scale;
    const last=orbit.approachHead??p.head;
    catchBall={key,side,rear,pin,pinX,pinY,fromX,fromY,r:diameter/2,
      pitch:last.pitch,height:last.y,
      extra:limit((step-22)/425,0,.24),step};
  }
  const b=catchBall, t=age-b.extra;
  if(t>=.78) {catchBall=null;return p;}
  const lift=ease(t/.14)*(1-ease((t-.14)/.095));
  const extend=ease(t/.235);
  const scoop=ease((t-.38)/.285);
  const settle=ease((t-.62)/.16);
  const lean=extend*(1-scoop);
  const close=ease(age/(b.extra+.235))*(1-scoop);
  b.shiftX=(b.pinX-x)*close;
  b.shiftY=(b.pinY-y)*close;
  // Large user-selected spacing needs an approach step before the tap.
  if(b.extra>0) {
    const weight=limit(b.extra/.09,0,1)*ease(age/.08)*(1-ease((t-.01)/.2));
    if(weight>0) {
      const walk=CatClips.clips.walk.pose(b.step*close/CatClips.strideLength.walk);
      for(const k of legs) p={...p,[k]:CatPose.lerp({[k]:p[k]},walk,weight)[k]};
    }
  }
  const key=b.key,arm=p[key],pin=b.pin;
  const front=CatPose.lerp({head:p.head,chest:p.chest,root:p.root,[key]:arm},pin,lean);
  const q={...p,...front};
  // Carry the downward gaze across the last approach step into the tap.
  const focus=1-ease(age/.175);
  q.head.pitch+=focus*(b.pitch-p.head.pitch);
  q.head.y+=focus*(b.height-p.head.y);
  q[key].y+=lift*13;
  q[key].curl+=lift*.32;
  const curl=scoop*(1-settle);
  q[key].z-=curl*10;
  q[key].x*=1-curl*.68;
  q[key].curl+=curl*.42;
  // Follow the paw down rather than lifting back into the seated clip.
  q.head.pitch+=.13*curl;
  q.head.y-=4*extend*(1-scoop);
  if(t>.38) {
    q.head.y=Math.min(q.head.y,42-13*scoop);
    q.chest.y=Math.min(q.chest.y,23-10*scoop);
  }
  q.eyes={...p.eyes,lookY:p.eyes.lookY-.62*lean};
  // A 145 ms pin precedes the pull. Let the paw start curling before the
  // ball rolls, then transfer it behind the paw as it passes underneath.
  const roll=ease((t-.417)/.265);
  b.x=b.fromX+(x-b.fromX)*roll;
  b.y=b.fromY+(y-b.fromY)*roll;
  b.radius=b.r;
  const occlusion=.52*ease((t-.19)/.055)*(1-ease((t-.39)/.095))+.98*ease((t-.525)/.11);
  // In rear views the ball rolls behind the foreleg, never over the back.
  b.opacity=(1-limit(occlusion+ease((t-.63)/.02),0,1))*(1-ease((b.rear-.24)/.48)*ease((t-.39)/.08));
  b.behind=(1-b.opacity)*(1-ease((t-.695)/.085));
  if(t>=.64 && !orbit.guarding) {
    orbit.guarding=true;
    orbit.coverSide=b.side;
    orbit.rest={kind:nextRest, start:b.extra+.64};
    nextRest=(nextRest+1)%3;
  }
  b.pose=q;
  return q;
}
function drawBall(b,opacity=b.opacity) {
  if(opacity<=0) return;
  const r=b.radius;
  ctx.save();
  ctx.globalAlpha=opacity;
  ctx.fillStyle='rgba(255,255,255,.65)';
  ctx.beginPath();ctx.arc(b.x,b.y,r+.5,0,Math.PI*2);
  ctx.arc(b.x,b.y,r-.25,0,Math.PI*2,true);ctx.fill('evenodd');
  ctx.fillStyle='black';
  ctx.beginPath();ctx.arc(b.x,b.y,r,0,Math.PI*2);ctx.fill();
  ctx.restore();
  oldBall={x:Math.floor(b.x-r-2),y:Math.floor(b.y-r-2),size:Math.ceil(2*r)+6};
}

// Use only the descending part of the original lie-down after the paw
// closes. These are shared controller settings: scope them to this step.
function advanceCat(dt,now,age,travel,interrupt) {
  const b=catchBall, api=cat._;
  const fold=b && age>=0 && cat.state==='sit';
  const wake=orbit?.guarding && age<0 && travel>0;
  const rising=orbit?.quickRise && cat.state==='wake';
  if(orbit && !rising) orbit.quickRise=0;
  if(!api || interrupt || motion.matches || (!fold && !wake && !rising)) return cat.update(dt,now);
  const {TUNE:t,facts}=api;
  const {sleepAfter,wakePx,runWakePx,fastWake}=t, sitAt=facts.sitAt;
  try {
    if(fold) {
      // A lingering walk may yield to sit late. Enter the matching point
      // of the crouch rather than restarting it at a fixed frame.
      const elapsed=age-b.extra-.34;
      t.sleepAfter=elapsed<0 ? Infinity : 0;
      facts.sitAt=.505+limit(elapsed/CatClips.clips.lieDown.duration,0,.18);
    }
    if(wake) {
      // Even a tiny escape must not start the long demonstration stretch.
      t.wakePx=t.runWakePx=.05;
      orbit.quickRise=.27;
    }
    if(wake || rising) {
      if(travel/Math.max(dt,1/120)>360 || travel>10) orbit.quickRise=.14;
      t.fastWake=orbit.quickRise;
    }
    return cat.update(dt,now);
  } finally {
    Object.assign(t,{sleepAfter,wakePx,runWakePx,fastWake});
    facts.sitAt=sitAt;
  }
}

// Layer one small gesture over the descent. Never move the planted feet,
// extend the clip or queue a second action that would delay waking.
function settleWithBall(o,p,age,state) {
  const rest=o.rest;
  if(!rest) return p;
  const t=age-rest.start, side=o.coverSide;
  const ear=side>0?'earL':'earR';
  const pulse=(v,up,down)=>ease(v/up)*(1-ease((v-up)/down));
  if(t>=0 && t<.70 && state==='lieDown') {
    const press=pulse(t,.24,.39);
    const tuck=pulse(t-.12,.28,.30);
    switch(rest.kind) {
      case 0: // Nestle one cheek against the paw.
        return {...p,head:{...p.head,x:p.head.x+side*3.7*press,
          roll:p.head.roll+side*.20*press,yaw:p.head.yaw-side*.18*tuck,
          pitch:p.head.pitch+.14*press,y:p.head.y-2.1*press}};
      case 1: // One ear folds back, then the other, with a slow blink.
        const other=side>0?'earR':'earL';
        return {...p,[ear]:{...p[ear],splay:p[ear].splay+.46*press,pitch:p[ear].pitch+.29*press},
          [other]:{...p[other],splay:p[other].splay+.32*tuck},
          eyes:{...p.eyes,open:p.eyes.open*(1-press)},
          head:{...p.head,pitch:p.head.pitch+.19*tuck}};
      case 2: // Sweep the tail out, then wind the tip around the body.
        return {...p,tail:{...p.tail,side:p.tail.side+side*(.36*press-.18*tuck),
          curlSide:p.tail.curlSide+side*(.54*tuck-.35*press)},
          head:{...p.head,roll:p.head.roll-side*.12*press}};
    }
  }
  if(state!=='sleep') return p;
  // Use the existing 8 Hz sleep clock. Bypass the breathing atlas only
  // during the flick itself, without invalidating or writing its tiles.
  const dream=t-6-rest.kind*2;
  if(dream<0 || dream%17>=1.25) return p;
  const flick=pulse(dream%17,.38,.87);
  if((Math.floor(dream/17)+rest.kind)%2===0) {
    return {...p,[ear]:{...p[ear],pitch:p[ear].pitch+.36*flick,splay:p[ear].splay+.28*flick}};
  }
  return {...p,tail:{...p.tail,curlSide:p.tail.curlSide-side*.33*flick}};
}

// Keep the curled body down for the first glance. The gaze goes from the
// hiding place to the dot before the shoulders rise. Never delay input.
function findBall(o,p,state,now,dx,dy,scale,speed,travel,age,cancel) {
  if(cancel) {o.guarding=false;o.search=o.coveredPose=null;return p;}
  if(o.guarding && age>=0) {
    o.coveredPose=p;
    return p;
  }
  if(o.guarding && age<0) {
    o.guarding=false;
    const base=o.coveredPose||p;
    o.coveredPose=null;
    const nearLeft=o.coverSide>0;
    o.search={start:now,path:0,base,curled:base.head.y<33,
      side:nearLeft?-1:1,key:nearLeft?'legFL':'legFR'};
  }
  const s=o.search;
  if(!s) return p;
  const t=(now-s.start)/1000;
  s.path+=travel;
  if(t>.9 || age>=0 || !['idle','walk','run','wake','sit','lieDown','sleep'].includes(state)){
    o.search=null;return p;
  }
  if(speed>360 || travel>10 || s.path>49*scale || state==='run') {
    if(!s.last) {o.search=null;return p;}
    s.chasing ??= now;
  }
  if(s.chasing!=null) {
    const back=ease((now-s.chasing+10)/95);
    if(back>=1) {o.search=null;return p;}
    s.pat=0;
    const chase=CatPose.lerp(s.last,p,back);
    // The body turn is already rate-limited. A second easing here would
    // hold the shoulders back and then rush them through a reversal.
    chase.root.yaw=p.root.yaw;
    return chase;
  }
  const target=Math.atan2(-dx,(7*scale-dy)/floorDepth);
  const angle=limit(CatPose.wrap(target-p.root.yaw),-.52,.52);
  const gaze=limit(Math.sin(p.root.yaw)*.5+angle*1.4,-1,1);
  const bell=(v,w)=>Math.sin(Math.PI*limit(v/w,0,1))**2;
  const scan=bell(t-.17,.49);
  let q={...p,head:{...p.head,yaw:p.head.yaw+angle*.7*scan,
    pitch:p.head.pitch+.15*scan,y:p.head.y+1.3*scan},
    eyes:{...p.eyes,lookX:limit(p.eyes.lookX+gaze*scan,-1,1)}};
  if(s.curled && t<.50) {
    const open=ease(t/.095),down=ease((t-.045)/.122),up=ease((t-.195)/.305);
    const peek=restPose(CatClips.clips.wake.pose(.15),s.side>0?1:0);
    peek.root.yaw=s.base.root.yaw;
    peek.head.pitch=.05+.46*down;
    peek.head.y=24-4*down;
    peek.head.z=21-5*down;
    peek.head.yaw=-s.side*(.60+.33*down)*(.38+.62*Math.abs(Math.sin(s.base.root.yaw)));
    peek.eyes.open=.78;
    peek.eyes.lookY=-.92*down;
    peek.eyes.lookX=-s.side*.45*down;
    const low=CatPose.lerp(s.base,peek,open);
    // Eyes leave the paws slightly ahead of the nose.
    low.eyes.lookX+=(gaze-low.eyes.lookX)*ease((t-.185)/.115);
    low.eyes.lookY*=1-ease((t-.19)/.10);
    low.fx.zzz=0;
    q=CatPose.lerp(low,q,up);
    // On a sudden escape start the turn from the pose actually on screen.
    o.heading=CatPose.wrap(q.root.yaw);
  }
  const delay=s.curled ? .49 : .14;
  const near=Math.hypot(dx,dy-7*scale)<90*scale;
  if(s.reach==null && t>=delay) s.reach=near && s.path>6 && state!=='wake';
  const a=s.pat=s.reach ? bell(t-delay,.33) : 0,leg=q[s.key];
  if(a) q={...q,chest:{...q.chest,y:q.chest.y-4*a,z:q.chest.z+3*a},
    head:{...q.head,pitch:q.head.pitch+.14*a,y:q.head.y-5*a,z:q.head.z+3*a},
    [s.key]:{...leg,x:leg.x+limit(angle*28-leg.x,-12,12)*a,
      y:leg.y+5*a,z:leg.z+23*a,curl:leg.curl+.2*a}};
  s.last=q;
  return q;
}
function paint(screenX,screenY,hit,reset,orange,scale,distance,drag,scrollX,scrollY,action,edge,margins,clear=false,hx=0,hy=0,dotVisible=false,anchorX=0,anchorY=0,idleAge=-1,diameter=6,entry=-1,dock=null,hint=0) {
  const now=performance.now();
  if(reset || !cat) {
    px=screenX; py=screenY;
    worldX=worldY=100000;
    cat=CatController.create({x:worldX,y:worldY,scale,reducedMotion:motion.matches});
    if(cat._?.TUNE) {
      // The overlay places the feet and turns the body. A second, hidden
      // walk to the controller's default portrait angle delays lying down.
      cat._.TUNE.faceAfter=Infinity;
      // Keep the full stretch for a tiny nudge, but get up promptly on a continued move.
      cat._.TUNE.runWakePx=10;
      // A stop may leave up to 2.5 units of travel in the controller's
      // anchor. A lower threshold would wake the cat mid-scoop at rest.
      // advanceCat lowers it only when new movement actually arrives.
      cat._.TUNE.wakePx=2.5;
      // The controller measures speed in cat units. At the largest size
      // keep the lowest 300 pt/s chase setting above the running threshold.
      cat._.TUNE.runOn=Math.min(235,277.5/scale);
      cat._.TUNE.runOff=155;
    }
    orbit=null; catFrame=null; last=now-16; dragging=false; pull=0; gap=distance;
  }
  const elapsed=limit((now-last)/1000,.001,.15);
  const dt=Math.min(elapsed,.05);
  // The controller integrates at most 50 ms per step. Maintain the breathing
  // rhythm during low-rate sleep without drawing any intermediate frames.
  if(catFrame?.state==='sleep' && elapsed>.05) {
    for(let t=elapsed-dt;t>.0001;t-=.05) cat.update(Math.min(.05,t),now-Math.max(dt,t));
  }
  last=now;
  const mx=screenX-px, my=screenY-py;
  px=screenX; py=screenY;
  const travel=Math.hypot(mx,my);
  const ratio=Math.min(1,Math.min(74,2300*dt)/Math.max(.001,travel));
  worldX+=mx*ratio; worldY+=my*ratio;
  const x=worldX, y=worldY;
  cat.setScale(scale);
  if(drag && !dragging) {
    if(!pull) facing=orbit?.heading ?? catFrame?.pose.root.yaw ?? -Math.PI/4;
    if(orbit && (orbit.coast || orbit.landed)) {
      // The displayed cat may already be on the other side of the dot.
      orbit.pickup={dx:orbit.body.x-screenX,dy:orbit.body.y-screenY,side:orbit.landed};
    }
    if(!cat.grab({height:2,dy:0})) {
      cat=CatController.create({x,y,scale,heading:facing,reducedMotion:motion.matches});
      cat.grab({height:2,dy:0});
    }
  }
  if(!drag && dragging) cat.drop();
  dragging=drag;
  if(travel) cat.pointerMove(x,y,now);
  if(!drag) {
    if(hit) cat.press(['','left','right','both'][hit],x,y,now);
    if(scrollX || scrollY) cat.scroll(scrollX,scrollY,now);
    if(action) cat.trigger(action);
  }
  const c=catFrame=advanceCat(dt,now,idleAge,travel,hit||drag||scrollX||scrollY||action);
  // The original rig lets the yarn trail the pointer. A real drag has a fixed hotspot.
  // Lock the projected midpoint, even when the controller lags behind a fast pointer.
  pull=motion.matches ? +drag : Math.max(0,Math.min(1,pull+dt*(drag?12:-6)));
  const w=pull*pull*(3-2*pull);
  if(!w && orbit) orbit.pickup=null;
  const interaction=hit || c.state.startsWith('paw');
  gap+=((interaction?0:distance)-gap)*(1-Math.exp(-dt/.065));
  // Track the body centre rather than the feet. Follow the short arc when the
  // pointer reverses so the cat goes around the target instead of across it.
  const rawX=c.x-x, rawY=c.y-y;
  const lift=38*scale;
  const span=55*scale+4+gap;
  const moving=travel/dt;
  if(!orbit) {
    const arriving=entry>=0 && !motion.matches;
    const side=arriving && margins && margins[1]<span+145*scale && margins[0]>margins[1] ? -1 : 1;
    const angle=Math.atan2(-.62,side);
    orbit={angle,radius:span,side,weight:1,vx:0,vy:0,omega:0,still:0,steps:0,phase:0,
      body:{x:screenX+Math.cos(angle)*span,y:screenY+Math.sin(angle)*span+lift,vx:0,vy:0},
      baseX:screenX,baseY:screenY,excursion:0,gentle:true};
  }
  const o=orbit;
  if(reset && entry>=0 && !motion.matches) {
    o.heading=-1.13*o.side;
    o.entry={side:o.side,distance:Math.max(0,Math.min(106*scale,
      230-70*scale-span*.85,(margins?.[o.side===1?1:0]??1000)-span*.85-66*scale))};
  }
  // Two nearby reversals indicate play. Never delay steering for an isolated
  // direction change, a long stroke, a swipe or a real click.
  const cancel=drag || interaction || motion.matches || scrollX || scrollY || action;
  if(o.watch==null || cancel) {
    o.watch=0; o.beat=0; o.watchUntil=0; o.turnTime=-1000;
    o.extreme=screenX; o.direction=0; o.turnY=screenY;
  }
  if(!o.direction && Math.abs(screenX-o.extreme)>4) o.direction=Math.sign(screenX-o.extreme);
  const reversal=(o.extreme-screenX)*o.direction;
  if(reversal<0) o.extreme=screenX;
  const playRange=Math.max(36,85*scale);
  if(reversal>6) {
    if(now-o.turnTime<420 && Math.abs(screenY-o.turnY)<20 &&
       Math.abs(o.extreme-o.priorTip)<playRange && Math.abs(o.extreme-o.priorTip)>10) {
      o.watchUntil=now+360;
      o.watchX=(o.extreme+o.priorTip)/2; o.watchY=screenY;
      if(o.watch<.12) { o.waitX=o.body.x; o.waitY=o.body.y; }
    }
    o.turnTime=now; o.priorTip=o.extreme; o.turnY=screenY;
    o.extreme=screenX; o.direction*=-1;
  }
  if(o.watchUntil>now && (travel>playRange ||
    Math.hypot(screenX-o.watchX,screenY-o.watchY)>playRange)) o.watchUntil=0;
  const alert=now<o.watchUntil && !['sleep','wake','lieDown','roll','spinFall'].includes(c.state);
  o.watch+=((alert?1:0)-o.watch)*(1-Math.exp(-dt/(alert ? .056 : .045)));
  o.beat=(o.beat+dt*22)%(2*Math.PI);
  // Filter the direction, never the native pointer. Hold the current side on
  // nearly vertical paths, even if individual mouse samples drift left or right.
  const oldVX=o.vx,oldVY=o.vy;
  const alpha=1-Math.exp(-dt/.027);
  o.vx+=(mx*ratio/dt-o.vx)*alpha;
  o.vy+=(my*ratio/dt-o.vy)*alpha;
  const velocity=Math.hypot(o.vx,o.vy);
  // A sustained arc has a changing tangent. A single straight reversal does not.
  const cross=oldVX*o.vy-oldVY*o.vx;
  const dot=oldVX*o.vx+oldVY*o.vy;
  const arc=!drag && !interaction && !motion.matches && velocity>130 && dot>0 && o.watch<.05 ?
    limit(Math.atan2(cross,dot)/dt,-14,14) : 0;
  o.curve=(o.curve||0)+(arc-(o.curve||0))*(1-Math.exp(-dt/.045));
  const bend=limit((Math.abs(o.curve)-1.1)/2.5,0,1);
  o.bend=(o.bend||0)+(bend-(o.bend||0))*(1-Math.exp(-dt/(bend>o.bend ? .038 : .08)));
  o.still=moving>24?0:o.still+dt;
  // Test the actual side of the cat before changing sides. A small reversal
  // of input velocity alone is not a request to orbit the pointer.
  const separation=o.body.x-screenX;
  if(separation*o.side < -Math.max(4,9*scale)) o.side=-o.side;
  const reach=Math.hypot(screenX-o.baseX,screenY-o.baseY);
  o.excursion=Math.max(o.excursion,reach);
  const vertical=velocity>0 ? Math.abs(o.vy)/velocity : 0;
  const intent=limit((o.excursion-10*scale)/(29*scale),0,1);
  if(o.still>.10) {
    o.baseX=screenX; o.baseY=screenY;
    o.excursion=0;
  }
  const along=vertical<.35;
  o.gentle=(velocity<195 || intent<.7) && along;
  approach(o,screenX,screenY,travel,scale,dt,velocity,cancel || o.watch>.12);
  const rest=Math.atan2(-.62,o.side);
  let desired=o.restYaw==null || motion.matches ? rest : o.angle;
  if(velocity>24 && o.still<.05) {
    const bias=o.vy<0 ? .98 : .42;
    const sideBias=limit(1-Math.abs(o.vx)/(velocity*.42),0,1);
    const angle=Math.atan2(-o.vy,-o.vx+o.side*bias*sideBias*vertical**3*velocity);
    const drive=along ? limit((velocity-130)/165,0,1) : 1;
    const entering=along && o.vx*o.side>0 && o.excursion<span;
    if(!entering) desired=rest+CatPose.wrap(angle-rest)*intent*drive;
  }
  // Integrate a damped turn in substeps. Preserve velocity across reversals,
  // limit total arc travel on delayed frames, and settle without overshoot.
  const frameDt=Math.min(dt,.022);
  const steps=Math.ceil(frameDt*180), h=frameDt/steps;
  const rate=o.still>.05?28:35;
  const maxRate=Math.min(13.2,560*scale/.641/Math.max(o.radius,1));
  for(let k=0;k<steps;k++) {
    const diff=CatPose.wrap(desired-o.angle);
    o.omega=limit(o.omega+(rate*rate*diff-2*rate*o.omega)*h,-maxRate,maxRate);
    o.angle=CatPose.wrap(o.angle+o.omega*h);
  }
  const stretch=Math.min(15*scale,velocity*.018)*intent;
  o.radius+=(span+stretch-o.radius)*(1-Math.exp(-dt/.055));
  // Let the paws reach the real click location; do not delay a click or a drag.
  const goal=interaction || motion.matches ? 0 : 1;
  o.weight+=(goal-o.weight)*(1-Math.exp(-dt/(goal ? .085 : .029)));
  if(moving>55 || drag || motion.matches || (o.landed && o.landed!==o.side)) o.landed=0;
  const reachX=interaction && o.landed ? o.landed*Math.abs(rawX) : rawX;
  let dx=reachX+(Math.cos(o.angle)*o.radius-reachX)*o.weight;
  let dy=rawY+(Math.sin(o.angle)*o.radius+lift-rawY)*o.weight;
  // A pointer coming toward the paws should be able to pass underneath.
  // Remember the ground contact until it passes, or leaves the area.
  if(drag || interaction || !along || o.still>.09) o.plant=null;
  if(along && vertical<.20 && o.vx*o.side>6 && !o.plant && !drag && !interaction)
    o.plant={x:o.body.x,side:o.side};
  if(o.plant) {
    const s=o.plant.side,offset=(o.plant.x-screenX)*s;
    if(offset>span || offset < -span || o.vx*s < -30) o.plant=null;
    else {
      const clear=limit(1-Math.abs(offset)/(.85*span),0,1);
      const strength=limit((span-offset)/(.35*span),0,1);
      dx+=(offset*s-dx)*strength;
      dy-=clear*clear*scale*20;
    }
  }
  // Do not backtrack while the steering angle catches up after passing.
  if(along && !o.plant && dx*o.side<0 && !drag && !interaction && o.gentle)
    dx=o.side*Math.abs(dx);
  if(o.bend>.01 && o.watch<.05 && !drag && !interaction && !motion.matches) {
    // Cut inside a turn instead of flinging the body across the pointer.
    const lag=Math.min(.043,o.radius/Math.max(1,velocity));
    const inside=limit(o.curve*.0058,-.052,.052)*limit((velocity-155)/310,0,1);
    dx+=(-o.vx*lag-o.vy*inside-dx)*o.bend;
    dy+=(lift-o.vy*lag+o.vx*inside-dy)*o.bend;
  }
  if(o.trail.mix && !cancel && !o.plant) {
    const stand=stance(o.restYaw,span,scale);
    dx+=(stand.x-dx)*o.trail.mix;
    dy+=(stand.y-dy)*o.trail.mix;
  }
  if(o.watch>.005 && !drag && !interaction && !motion.matches) {
    dx+=((o.waitX-screenX)-dx)*o.watch;
    dy+=((o.waitY-screenY)-dy)*o.watch;
  }
  // Walk along the outside of the Dock. Ease into the reserved band
  // before the hotspot reaches an icon. Keep drag contacts in pointer space.
  let railX=0,railY=0,rail=0,look;
  if(clear && dock && margins && !w) {
    const [left,right,bottom]=dock;
    const side=left>0 ? 1 : right>0 ? -1 : 0;
    const space=side>0 ? margins[0]-left : side<0 ? margins[1]-right : margins[3]-bottom;
    rail=ease(1-space/(68*scale+gap));
    if(side) {
      railX=side*(54*scale+6-space);
      dx+=side*Math.max(0,(railX-dx)*side)*rail;
      look=-side*1.4;
    } else {
      railY=space-17*scale-3;
      dy+=Math.min(0,railY-dy)*rail;
      look=Math.atan2(-dx,Math.max(12*scale,-dy/floorDepth));
    }
  }
  o.rail=rail;
  o.railYaw=look;
  const walking=['idle','walk','run'].includes(c.state);
  const coasting=!!o.coast;
  updateCoast(o,screenX,screenY,mx,my,moving,dt,scale,span,lift,margins,cancel || !walking || w>0 || rail>.12);
  if(coasting && !o.coast) o.recover=.12;
  if(o.coast) coastBody(o,dt);
  else followBody(o,screenX+dx,screenY+dy,dt,scale,c.state,
    drag || w>0 || motion.matches);
  dx=o.body.x-screenX; dy=o.body.y-screenY;
  if(margins) {
    // Keep the body visible even when the pointer lands against a screen edge.
    const [left,right,top,bottom]=margins, pad=40*scale;
    dx=limit(dx,pad-left,right-pad);
    dy=limit(dy,pad+lift-top,bottom-pad+lift);
    // Apply the final bound to incoming momentum as well as the target.
    if(rail && railX) dx+=(railX>0 ? Math.max(0,railX-dx) : Math.min(0,railX-dx))*rail;
    if(rail && railY) dy+=Math.min(0,railY-dy)*rail;
  }
  // Steer down and right before reaching the screen's menu and window buttons.
  // Screen geometry only: the app never needs to read other windows' contents.
  const ramp=t=>{t=limit(t,0,1);return t*t*(3-2*t)};
  const corner=clear && margins ? ramp((210-margins[0])/95)*ramp((162-margins[2])/78) : 0;
  const safeX=Math.max(54*scale+12,span*.8),safeY=Math.max(105*scale+24,span+lift);
  if(corner>0) {
    dx+=(Math.max(dx,safeX)-dx)*corner;
    dy+=(Math.max(dy,safeY)-dy)*corner;
  }
  // The head and shoulders lean into the arc while the body is moving.
  // Blend out before the paw, drag or special animations take over.
  let pose=c.pose;
  const lead=walking && !drag && !motion.matches ? limit(-o.omega*.023,-.27,.27) : 0;
  o.lean=(o.lean||0)+(lead-(o.lean||0))*(1-Math.exp(-dt/.045));
  if(walking && !drag) pose={...pose,root:{...pose.root,yaw:pose.root.yaw+o.lean}};

  pose=facePointer(o,pose,dx,scale,c.state,dt,drag);
  pose=shortSteps(o,pose,c.state,dt,scale,drag);
  if(!motion.matches && !drag && (walking || c.state==='sit')) {
    pose=attention(o,pose,c.state,scale,dt,dx,dy,velocity);
    if(o.trot?.mix>.97) o.contacts=null;
    else pose=groundPaws(o,pose,walking,screenX+dx,screenY+dy,scale,dt);
  } else { o.contacts=null; o.attention=null; }
  if(w>0) {
    // Anchor the reaching paws before computing the hind steps.
    const reach=CatClips.stretchAt(0,2);
    const yaw=pose.root.yaw;
    const grip=o.pickup;
    if(grip && moving>55) grip.side=0;
    const target=edge && edge*Math.sin(yaw)<.35 ? edge*.88 :
      grip?.side ? -grip.side*Math.abs(CatPose.wrap(yaw)) : yaw;
    const turn=CatPose.wrap(target-facing);
    facing+=limit(turn,-dt*13,dt*13);
    if(grip && drag) {
      dx=grip.dx; dy=grip.dy;
      o.heading=CatPose.wrap(facing);
    }
    pose={...pose,root:{...pose.root,yaw:grip && drag ? o.heading : yaw+CatPose.wrap(facing-yaw)*w}};
    for(const key of ['legFL','legFR']) {
      const leg={...pose[key]};
      for(const axis of ['x','y','z','curl']) leg[axis]+=(reach[key][axis]-leg[axis])*w;
      pose[key]=leg;
    }
    const anchor=paws(pose);
    dx=dx*(1-w)-anchor.x*scale*w;
    dy=dy*(1-w)-anchor.y*scale*w;
  }
  if(drag && w>.999 && !motion.matches) {
    // Release from the same side as the fully extended paws.
    o.body.x=screenX+dx; o.body.y=screenY+dy;
    if(Math.abs(dx)>6*scale) o.side=Math.sign(dx);
    o.angle=Math.atan2(dy-lift,dx);
    o.omega=0;
  }
  if(w>0 && corner>0) {
    dx+=(Math.max(dx,safeX)-dx)*corner;
    dy+=(Math.max(dy,safeY)-dy)*corner;
  }
  pose=cornerSteps(o,pose,screenX+dx,screenY+dy,scale,dt,w>0,walking,interaction);
  if(o.coast) pose=glance(o,pose);
  else if(o.recover>0) {
    // Let an interrupted glance blend into the new action.
    const delta=CatPose.wrap(pose.head.yaw-o.lastHead);
    pose={...pose,head:{...pose.head,yaw:o.lastHead+limit(delta,-dt*7,dt*7)}};
    o.recover-=dt;
  }
  if(o.entry) {
    const a=o.entry;
    if(entry<0 || entry>=.865 || cancel || idleAge>=0) o.entry=null;
    else {
      // Integrate a steady run, a short deceleration, a measured walk
      // and the final weight transfer. The fade ends during the run.
      const brake=(lo,hi)=>entry<lo ? 0 : entry>hi ? entry-(lo+hi)/2 :
        (entry-lo)**2/(2*(hi-lo));
      const u=limit((entry-.68*brake(.24,.42)-.32*brake(.72,.865))/.478,0,1);
      const units=a.distance/scale;
      const covered=units*u;
      const slow=ease((entry-.275)/.165);
      const bound=CatClips.clips.run.pose((.935+covered/CatClips.strideLength.run)%1);
      const walk=CatClips.clips.walk.pose((1.17-(units-covered)/CatClips.strideLength.walk+3)%1);
      const step=CatPose.lerp(bound,walk,slow);
      step.root.yaw=(-1.39+.26*slow)*a.side;
      step.head.pitch=.10+.19*u;
      step.head.yaw=-.08*a.side;
      step.head.y-=5*u;
      step.eyes.lookX=-.60*a.side;
      step.eyes.lookY=-.68*u;
      if(travel>.1 && a.release==null) a.release=entry;
      const follow=a.release==null ? 1 : 1-ease((entry-a.release)/.16);
      const weight=follow*(1-ease((entry-.715)/.15))*limit(units/28,0,1);
      const aim=follow*ease((entry-.68)/.16);
      pose={...pose,head:{...pose.head,pitch:pose.head.pitch+.25*aim,
        y:pose.head.y-5*aim},eyes:{...pose.eyes,lookY:pose.eyes.lookY-.55*aim}};
      pose=CatPose.lerp(pose,step,weight);
      dx+=a.side*a.distance*(1-u)*follow;
      if(!follow) o.entry=null;
    }
  }
  // Notice a clickable target once. A small ear flick and downward
  // glance leave the existing press and drag clips free to take over.
  if(hint===1 && !o.link && walking && !cancel) o.noticeAt=now;
  o.link=hint===1;
  if(cancel || !walking || !o.link) o.noticeAt=null;
  if(o.noticeAt!=null && now-o.noticeAt<410) {
    const u=(now-o.noticeAt)/410, notice=ease(u/.28)*(1-ease((u-.28)/.72));
    const ear=dx>0?'earL':'earR';
    pose={...pose,head:{...pose.head,pitch:pose.head.pitch+.115*notice,y:pose.head.y-2.6*notice},
      [ear]:{...pose[ear],splay:pose[ear].splay+.14*notice}};
  }
  if(idleAge<0) o.approachHead=pose.head;
  o.lastHead=pose.head.yaw;
  // Clear only the previous footprint, including the tail, shadow and effects.
  let cx=240+anchorX+dx, cy=240+anchorY+dy;
  // Leave the text line by moving the entire silhouette, never cutting a
  // transparent hole through it. Keep the same side while dragging a line.
  if(clear && hint===8 && dotVisible && idleAge<0) {
    const top=margins?.[2]??Infinity;
    const room=116*scale+14;
    if(o.belowText==null || top<room || top>room+44) o.belowText=top<room;
    const y=cy-240-hy;
    const correction=o.belowText ? Math.max(0,101*scale+12-y) : Math.min(0,-21*scale-12-y);
    const proximity=1-ease((Math.abs(cx-240-hx)-58*scale-14)/(18*scale));
    const target=correction*proximity;
    const blend=reset || motion.matches ? 1 : 1-Math.exp(-dt/.038);
    o.textShift=(o.textShift||0)+(target-(o.textShift||0))*blend;
  } else if(o.textShift) {
    o.belowText=null;
    o.textShift*=motion.matches ? 0 : Math.exp(-dt/.058);
    if(Math.abs(o.textShift)<.05) o.textShift=0;
  }
  cy+=o.textShift||0;
  if(oldBall) {ctx.clearRect(oldBall.x,oldBall.y,oldBall.size,oldBall.size);oldBall=null;}
  // Give the hotspot back on the first frame of input. Let just the paw
  // and neck settle for a few frames on a nudge; clicks take over immediately.
  if(catchBall && idleAge<0) releasePaw={start:now,...catchBall};
  if(releasePaw) {
    const a=releasePaw, amount=limit((now-a.start)/95,0,1);
    if(amount>=1 || reset || drag || hit || action || scrollX || scrollY || motion.matches ||
       idleAge>=0 || moving>320) releasePaw=null;
    else {
      cx+=a.shiftX*(1-amount)**2;cy+=a.shiftY*(1-amount)**2;
      const from={head:a.pose.head,chest:a.pose.chest,root:a.pose.root,[a.key]:a.pose[a.key]};
      pose={...pose,...CatPose.lerp(from,pose,1-(1-amount)**2)};
    }
  }
  if((idleAge>=0 && idleAge<=.08) || catchBall) {
    // The upstream walk clip can outlast the last planted step. Use the
    // actual body velocity so both directions can collect after a stop.
    const settled=walking && o.still>.14 && Math.hypot(o.body.vx,o.body.vy)<15;
    const resting=c.state==='sit' || c.state==='idle' || (catchBall && c.state==='lieDown');
    const blocked=reset || drag || hit || scrollX || scrollY || action || o.coast ||
      (!settled && !resting) || Math.hypot(hx-anchorX,hy-anchorY)>3;
    pose=gather(pose,idleAge,diameter,hx,hy,cx,cy,scale,blocked);
    if(catchBall) {cx+=catchBall.shiftX;cy+=catchBall.shiftY;}
  }
  let varied=false;
  if(o.guarding && idleAge>=0 && !cancel) {
    const tucked=settleWithBall(o,pose,idleAge,c.state);
    varied=tucked!==pose;
    pose=tucked;
  }
  if(o.guarding || o.search) {
    pose=findBall(o,pose,c.state,now,dx,dy,scale,moving,travel,idleAge,cancel);
  }
  if(oldBounds) ctx.clearRect(oldBounds.x,oldBounds.y,oldBounds.w,oldBounds.h);
  else ctx.clearRect(0,0,480,480);
  const r=Math.ceil(164*scale+14);
  oldBounds={x:Math.floor(cx)-r,y:Math.floor(cy)-r,w:2*r+2,h:2*r+2};
  const coat=orange?'orange':'black';
  // Hand the ball to the back layer as the paw comes down. The original
  // sleep loop keeps the ball completely covered, with zero extra redraws.
  if(catchBall) drawBall(catchBall,catchBall.behind);
  if(marksAnchor || pose.fx.zzz>.01) pose=sleepMarks(pose,c.state,cx,cy,scale);
  const cacheable=c.state==='sleep' && elapsed>=.08 && !motion.matches && !travel && !hit && !drag;
  if(!cacheable || varied || !drawNap(pose,cx,cy,scale,coat)) {
    if(!cacheable || !varied) nap=null;
    drawCat(ctx,pose,{x:cx,y:cy,scale,coat});
  }
  if(catchBall) drawBall(catchBall);
  // Only the native pointer needs a cutout. Custom cursors are on top.
  if(clear && !dotVisible && hint!==8 && Math.abs(hx)<260 && Math.abs(hy)<260) {
    ctx.save();
    ctx.globalCompositeOperation='destination-out';
    ctx.translate(240+hx,240+hy);
    if(!halo) {
      halo=ctx.createRadialGradient(0,0,12,0,0,20);
      halo.addColorStop(0,'black');halo.addColorStop(1,'transparent');
    }
    ctx.fillStyle=halo;ctx.fillRect(-21,-21,42,42);
    ctx.restore();
  }
  return drag?'stretch':c.state;
}
let catFrame,halo,oldBounds;
function preview(orange,scale,distance,hideCursor=false,diameter=6) {
  const width=innerWidth,height=innerHeight;
  canvas.style.width=width+'px'; canvas.style.height=height+'px';
  canvas.width=width*2; canvas.height=height*2;ctx.scale(2,2);
  const pose=CatClips.clips.idle.pose(.12);
  pose.root.yaw=-.8;
  const x=width/2-30*scale-distance/2,y=height/2+38*scale;
  drawCat(ctx,pose,{x:x+distance+30*scale,y:y-10*scale,scale,coat:orange?'orange':'black'});
  if(hideCursor) {
    for(const [extra,color] of [[.5,'rgba(255,255,255,.65)'],[0,'black']]) {
      ctx.beginPath();ctx.arc(x,y,diameter/2+extra,0,2*Math.PI);
      ctx.fillStyle=color;ctx.fill();
    }
    return;
  }
  ctx.translate(x,y);ctx.beginPath();
  for(const [a,b] of [[0,0],[1,21],[6,16],[10,24],[14,22],[10,14],[18,14]])ctx.lineTo(a,b);
  ctx.closePath();ctx.lineJoin='round';ctx.lineWidth=3;ctx.strokeStyle='white';ctx.stroke();ctx.fillStyle='#171717';ctx.fill();
}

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
function paint(x,y,hit,reset,orange,scale,distance,drag,scrollX,scrollY,action,edge) {
  const now=performance.now();
  const jump=Math.hypot(x-px,y-py)>145;
  if(reset || !cat || (jump && !dragging)) {
    cat=CatController.create({x,y,scale,reducedMotion:motion.matches});
    catFrame=null; last=now-16; dragging=false; pull=0; gap=distance;
  }
  cat.setScale(scale);
  const dt=Math.min(.05,Math.max(.001,(now-last)/1000));
  last=now;
  if(drag && !dragging) {
    if(!pull) facing=catFrame?.pose.root.yaw ?? -Math.PI/4;
    if(!cat.grab({height:2,dy:0})) {
      cat=CatController.create({x,y,scale,heading:facing,reducedMotion:motion.matches});
      cat.grab({height:2,dy:0});
    }
  }
  if(!drag && dragging) cat.drop();
  dragging=drag;
  if(x!==px || y!==py) cat.pointerMove(x,y,now);
  px=x; py=y;
  if(!drag) {
    if(hit) cat.press(['','left','right','both'][hit],x,y,now);
    if(scrollX || scrollY) cat.scroll(scrollX,scrollY,now);
    if(action) cat.trigger(action);
  }
  const c=catFrame=cat.update(dt,now);
  // The original rig lets the yarn trail the pointer. A real drag has a fixed hotspot.
  // Lock the projected midpoint, even when the controller lags behind a fast pointer.
  pull=motion.matches ? +drag : Math.max(0,Math.min(1,pull+dt*(drag?12:-6)));
  const w=pull*pull*(3-2*pull);
  const interaction=hit || c.state.startsWith('paw');
  gap+=((interaction?0:distance)-gap)*(1-Math.exp(-dt/.065));
  const length=Math.hypot(c.x-x,c.y-y);
  let dx=c.x-x+gap*(length>2?(c.x-x)/length:1);
  let dy=c.y-y+gap*(length>2?(c.y-y)/length:0);
  let pose=c.pose;
  if(w>0) {
    // grab() already animates the spine, rear gait, turning, ears and tail.
    // Stabilize just the two reaching paws while the body follows the drag.
    const reach=CatClips.stretchAt(0,2);
    const yaw=pose.root.yaw;
    const target=edge && edge*Math.sin(yaw)<.35 ? edge*.88 : yaw;
    const turn=CatPose.wrap(target-facing);
    facing+=Math.max(-dt*17,Math.min(dt*17,turn));
    pose={...pose,root:{...pose.root,yaw:yaw+CatPose.wrap(facing-yaw)*w}};
    for(const key of ['legFL','legFR']) {
      const leg={...pose[key]};
      for(const axis of ['x','y','z','curl']) leg[axis]+=(reach[key][axis]-leg[axis])*w;
      pose[key]=leg;
    }
    const anchor=paws(pose);
    dx=dx*(1-w)-anchor.x*scale*w;
    dy=dy*(1-w)-anchor.y*scale*w;
  }
  ctx.clearRect(0,0,480,480);
  CatRig.draw(ctx,pose,{x:240+dx,y:240+dy,scale,coat:orange?'orange':'black'});
  return drag?'stretch':c.state;
}
let catFrame;
function preview(orange,scale,distance,hideCursor=false) {
  const width=innerWidth,height=innerHeight;
  canvas.style.width=width+'px'; canvas.style.height=height+'px';
  canvas.width=width*2; canvas.height=height*2;ctx.scale(2,2);
  const pose=CatClips.clips.idle.pose(.12);
  pose.root.yaw=-.8;
  const x=width/2-30*scale-distance/2,y=height/2+38*scale;
  CatRig.draw(ctx,pose,{x:x+distance+30*scale,y:y-10*scale,scale,coat:orange?'orange':'black'});
  if(hideCursor) return;
  ctx.translate(x,y);ctx.beginPath();
  for(const [a,b] of [[0,0],[1,21],[6,16],[10,24],[14,22],[10,14],[18,14]])ctx.lineTo(a,b);
  ctx.closePath();ctx.lineJoin='round';ctx.lineWidth=3;ctx.strokeStyle='white';ctx.stroke();ctx.fillStyle='#171717';ctx.fill();
}

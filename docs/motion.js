// Pico.swift Gait, blendFlight, steer and groundStride.
// Screen Y runs downwards. Keep step in cycles, heading in radians.
const gait={mode:'walk',speed:0,pace:0,lift:0,steps:0,launch:null,arrival:null,
 side:0,forward:0,yaw:0,blend:0,ax:0,ay:0,omega:0,push:0,land:0,
 sway:0,swingRate:0,tail:0,tailRate:0};
function tickGait(distance,enabled,cruise=false){
 const a=gait,old={...a},raw=enabled?min(3600,distance/dt):0;
 a.speed=approach(a.speed,raw,raw>a.speed?15:9);
 if(!enabled){a.mode='walk';a.speed=0}
 else if(a.speed>820||a.mode==='fly'&&a.speed>620)a.mode='fly';
 else a.mode=a.speed>245||a.mode!=='walk'&&a.speed>=175?'run':'walk';
 const fly=enabled&&(a.mode==='fly'||cruise&&a.speed<14);
 a.lift=approach(a.lift,+fly,13);
 a.pace=approach(a.pace,+(a.mode==='run'),13);
 a.steps=approach(a.steps,enabled&&!fly?ease((a.speed-3)/30):0,13);
 a.phase=null;a.land=a.push=0;
 if(!enabled){a.launch=a.arrival=null;a.ax=a.ay=a.omega=0;return}
 if(a.launch===null&&a.arrival===null){
  if(fly&&old.pace>.55&&old.steps>.6&&old.lift<.12){
   const q=p.step-Math.floor(p.step);
   a.launch=q>.4?q-1:q;a.pushPhase=q>.4?.18:max(q,.18)
  }else if(!fly&&old.lift>.6&&a.mode==='run')a.arrival=.23;
 }
 if(a.launch!==null){
  if(!fly&&a.launch<.17){a.launch=null;return}
  const q=a.launch+dt*(a.launch<0?3.9:3.05),air=ease((q-a.pushPhase)/.34);
  a.phase=min(max(.39,a.pushPhase),q);
  a.lift=air;a.steps=1-air;a.pace=approach(old.pace,1,16);
  a.push=sin(PI*air);a.launch=air<1?q:null
 }else if(a.arrival!==null){
  if(fly&&a.arrival<.46){a.arrival=null;return}
  const q=a.arrival+dt*2.35,land=ease((q-.23)/.31);
  a.lift=(1-land)*min(1,old.lift/max(.001,1-ease((a.arrival-.23)/.31)));
  a.steps=land;a.pace=1;a.phase=q;
  a.land=ease((q-.25)/.25)*(1-ease((q-.59)/.17));
  a.arrival=q<.76?q:null
 }
}
function groundStride(before,enabled){
 const a=gait,k=1-exp(-dt*24);
 a.blend+=(+enabled-a.blend)*k;
 if(!enabled){a.side*=1-k;a.forward*=1-k;a.yaw*=1-k}
 else{
  const units=180/sizePx(),dx=(p.x-before.x)*units,dy=(before.y-p.y)*units;
  const yaw=diff(p.yaw,before.yaw),angle=p.yaw-yaw*.5;
  const lateral=dx*cos(angle)+dy*sin(angle),forward=dx*sin(angle)-dy*cos(angle);
  const path=hypot(lateral,forward,28*yaw),speed=path/dt;
  const hz=mix(min(5.6,speed/55),min(speed/92,(2.25+.95*ease((speed-320)/850))*coatPace),ease(p.run));
  p.step=before.step+dt*hz;
  const gain=min(.5*(.59-.18*p.run)/max(1.1,hz)/dt,(15+9*p.run)/max(.01,path));
  a.side+=(lateral*gain-a.side)*k;a.forward+=(forward*gain-a.forward)*k;a.yaw+=(yaw*gain-a.yaw)*k
 }
 if(a.phase!==null)p.step=a.phase
}
function followSpring(unit,d,r,moving){
 const a=gait,omega=(moving?12:8)+p.walk*4;
 const damping=omega*min(.99,.64+.22*p.walk+.16*p.fly);
 const w=Math.sqrt(omega*omega-damping*damping),s=sin(w*dt),c=cos(w*dt),decay=exp(-damping*dt);
 const cap=(moving?1200:850)*coatPace;
 const pull=min(max(0,d-.62*r),cap*1.55/omega);
 const step={};
 for(const axis of ['x','y']){
  const offset=-unit[axis]*pull,b=(v[axis]+damping*offset)/w;
  step[axis]=decay*(offset*c+b*s)-offset;
  v[axis]=decay*(v[axis]*c-(damping*b+w*offset)*s)
 }
 const k=min(1,cap*dt/max(.001,hypot(step.x,step.y)));
 Object.assign(p,limit(point(p.x+step.x*k,p.y+step.y*k)));
 a.ax=approach(a.ax,v.x/r,18*coatPace);a.ay=approach(a.ay,v.y/r,18*coatPace);
 if(hypot(a.ax,a.ay)>.2)a.desired=atan2(a.ax,a.ay*1.35);
 const goal=a.desired??p.yaw,short=diff(goal,p.yaw),out=diff(goal,0)-diff(p.yaw,0);
 const delta=abs(short)>2.35&&abs(out)<4.05?out:short;
 a.omega=approach(a.omega,clamp(delta*12*coatPace,-10,10),26);
 p.yaw+=a.omega*dt;p.turn=approach(p.turn,a.omega/10,12)
}
function swing(desired){
 const a=gait;
 a.swingRate+=(105*(desired-a.sway)-10*a.swingRate)*dt;
 a.sway+=a.swingRate*dt;
 a.tailRate+=(62*(desired*.78-a.tail)-9*a.tailRate)*dt;
 a.tail+=a.tailRate*dt;
 return a.sway
}

// rig.swift, contact goals in local shoulder and hip coordinates.
function contactPose(p,z,weight,wave){
 const a=gait,run=p.run,duty=.59-.18*run;
 if(weight>0)for(let j=9;j<=12;j++){
  const front=j<11,side=j%2?-1:1,i=4*j;
  const phase=p.step+(side>0?.5:0)+(front?0:.24),q=phase-Math.floor(phase);
  const swing=clamp((q-duty)/(1-duty)),travel=q<duty?1-2*q/duty:2*ease(swing)-1;
  const ax=side*(front?16:14),az=front?25:z;
  const sx=a.side+a.yaw*az,sz=a.forward-a.yaw*ax;
  const k=travel*min(1,24/max(.01,hypot(sx,sz)));
  let x=ax+sx*k,y=48-sin(PI*swing)**2*(9+6*run),depth=az+sz*k;
  if(run>0){
   const cycle=p.step+(front?.5:0)+side*.023,r=cycle-Math.floor(cycle);
   const air=clamp((r-.24)/.76),sweep=r<.24?1-2*r/.24:2*ease(air)-1;
   const arc=sin(PI*air),height=arc**2*(front?19:16)+max(0,wave)*arc*13;
   const span=18+5*ease((a.speed-260)/460),dz=span*clamp(a.forward/20,.55,1.15)-a.yaw*ax;
   const stretch=(front?10:-16)*max(0,wave)*arc*2;
   x=mix(x,ax+clamp(sx,-12,12)*sweep,ease(run));
   y=mix(y,48-height-stretch*.08,ease(run));
   depth=mix(depth,(front?27:-28)+dz*sweep+stretch,ease(run))
  }
  U[i]=mix(U[i],x,weight);U[i+1]=mix(U[i+1],y,weight);U[i+2]=mix(U[i+2],depth,weight)
 }
 const {land,push}=a;
 U[9]+=5*land-8*push;U[10]+=6*push;
 for(let i=20;i<=32;i+=4){
  const rear=(i-20)/12;
  U[i+1]+=(4-10*rear)*land-(8-4*rear)*push;U[i+2]+=(1-2*rear)*4*push
 }
 for(let i=36;i<=40;i+=4){
  U[i+1]+=(48-U[i+1])*land-7*push;U[i+2]+=4*push;U[i+9]-=8*land+5*push
 }
 if(weight<=0)return;
 function compression(root,pair){
  const drop=max(U[pair+1],U[pair+5])-U[root+1]-42;
  return 4+.5*(drop+hypot(drop,2))
 }
 const shoulders=compression(20,36),hips=compression(32,44);
 for(let i=20;i<=32;i+=4)U[i+1]+=mix(shoulders,hips,(i-20)/12)*weight;
 U[9]+=(3+.7*(shoulders-4))*weight;
 for(let j=9;j<=12;j++){
  const front=j<11,i=4*j,root=front?20:32;
  const dx=U[i]-U[root]-(j%2?-1:1)*(front?13:10),dz=U[i+2]-U[root+2],dy=U[i+1]-U[root+1];
  const length=(front?43:42)+(p.coat==='black'?2:0);
  const reach=hypot(dx,dz),excess=max(0,reach-Math.sqrt(max(64,length**2-dy**2))+5);
  const trim=(excess-5*tanh(excess/5))*weight/max(1,reach);
  U[i]-=trim*dx;U[i+2]-=trim*dz
 }
}

// Cat.bend. Integrate at <= 1/240 s even when rendering more slowly.
const spine={momentum:0,stretch:0,rate:0,phase:0,
 flow:Array.from({length:9},()=>({x:0,y:0,vx:0,vy:0})),
 tail:new Float64Array(12),velocity:new Float64Array(12)};
function bend(vx,vy){
 const a=spine,steps=Math.ceil(dt*240),h=dt/steps;
 const speed=hypot(vx,vy),norm=hypot(speed,.85),drive={x:-vx/norm,y:vy/norm},pace=tanh(speed/3.2);
 const flight=(1-p.type)*(1-p.sleep)*(1-p.sit)*p.fly;
 a.phase+=dt*mix(2.3+pace*1.5,3,p.hang);
 for(let n=0;n<steps;n++){
  a.momentum+=(pace-a.momentum)*(1-exp(-h*4));
  const goal=pace+.68*(pace-a.momentum);
  a.rate+=(190*(goal-a.stretch)-18*a.rate)*h;a.stretch+=a.rate*h;
  for(let i=0;i<9;i++){
   const f=a.flow[i],target=i?a.flow[i-1]:drive,w=42-i*2.7;
   f.vx+=((target.x-f.x)*w*w-1.54*w*f.vx)*h;
   f.vy+=((target.y-f.y)*w*w-1.54*w*f.vy)*h;
   f.x+=f.vx*h;f.y+=f.vy*h
  }
  const bias=flight*a.flow[6].x+.92*(1-a.momentum*flight);
  const heading=atan2(a.flow[6].y*.4*flight-.46,bias)+.26;
  for(let i=0;i<12;i++){
   const target=i?a.tail[i-1]:heading,w=47-15*i/11;
   a.velocity[i]+=h*((target-a.tail[i])*w*w-1.48*w*a.velocity[i]);
   a.tail[i]+=h*a.velocity[i]
  }
 }
}
function tailPose(p,moving,air,bank){
 let x=U[32],y=U[33],z=U[34];
 const root=.46*tanh(atan2(x-U[28],max(.01,U[30]-z))/.46);
 const trail=ease(max(moving,p.run)*(1-p.sit)*(1-p.sleep)*2.5);
 const phase=spine.phase,lift=ease(p.hang),bendAngle=tanh(gait.omega/5);
 for(let j=0;j<12;j++){
  const s=j/11,wave=sin(phase*1.56-s*5.6)*(.3+.52*s);
  const angle=spine.tail[j],local=angle+(.88-2.6*s)*tanh(2.3*(angle+1.32))+wave;
  const segment=5.7-.95*clamp(.25+spine.stretch*air*.85),freedom=ease((s-.24)/.76);
  const sway=.46*sin(phase*1.32-s*3.8)+.32*bendAngle+.22*sin(angle);
  const a=mix(root,sway,freedom),rise=.24+.28*(1-air)+freedom*(.26+.32*sin(.3+3*s-phase*.52));
  const idle=(1-trail)*ease((s-.16)/.68);
  const lateral=mix(sin(a)*cos(rise),cos(local),idle),vertical=mix(-sin(rise),sin(local),idle);
  const rear=(1-idle)*cos(a)*cos(rise),norm=max(.01,hypot(lateral,vertical,rear));
  const lag=gait.tail-s*gait.tailRate*.055,turn=bank-lag+.07*sin(phase*1.4-s*3);
  const curl=1.45*exp(-s*3.6)-.14*s*s,side=sin(turn)*cos(curl);
  const dx=side*cos(p.yaw)-sin(curl)*sin(p.yaw),dz=side*sin(p.yaw)-sin(curl)*cos(p.yaw);
  x+=segment*mix(lateral/norm,dx,lift);
  y+=segment*mix(vertical/norm,cos(turn)*cos(curl),lift);
  z+=segment*mix(-rear/norm,dz,lift);
  if(j%2)set(13+(j-1)/2,x,y,z)
 }
}

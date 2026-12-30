if (location.protocol === 'file:') document.getElementById('download').href = '../../Pico-7.30-arm64.dmg';
const $=id=>document.getElementById(id),pet=$('pet'),dock=$('dock'),house=$('house');
const W=()=>innerWidth,H=()=>innerHeight,now=()=>performance.now()/1000;
const point=(x,y)=>({x,y}),copy=a=>point(a.x,a.y),dist=(a,b)=>hypot(a.x-b.x,a.y-b.y);
const lerp=(a,b,u)=>point(mix(a.x,b.x,u),mix(a.y,b.y,u));
const place=(el,a)=>{el.style.left=a.x+'px';el.style.top=a.y+'px'};
const middle=el=>{let r=el.getBoundingClientRect();return point(r.left+r.width/2,r.top+r.height/2)};
const p={x:W()/2,y:H()*.49,coat:'white',width:330,hang:1,hangLoop:true,grip:[0,-44],yaw:0};
const channels='feeding hang touch roll fly walk run step sit bow lick wash type joy sleep sprawl stand paw turn glance pitch tilt stretch impact nod curl aim tap lag chew windX windY edgeX edgeY shadow'.split(' ');
for(const key of channels)p[key]??=0;
p.edgeTime=-10;
let t=now(),last=t,dt=.016,mode='hang',since=t,activity=t,quiet=t,mouse=copy(p),prev=copy(p),v=point(0,0),pin=null;
let size=2,scale=1,coatPace=1,followDelay=0,lookTime=t,held=null,drag=null,transition=null,meal=null,toss=null,home=null,flips=0,rollSign=1,spinSpeed=0;
let target=null,targetMove=0,shakeAt=-9,shakeHistory=[],lastMotion=point(0,0),lastStep=0,typingAt=-9,typingPlace=null,impactAt=-10,heartAt=-10;
let queue=[],drops=[],snackIndex=0,call=null,idle=null,edge=false,hidden=false,wasTyping=false,spinAnchor=null;
const sizePx=()=>[66,96,138][size]*min(1,W()/500+.19,mode==="hang"&&!pin?max(.42,(H()-200)/250):1);
const limit=(a,r=sizePx()*.4)=>point(clamp(a.x,r,W()-r),clamp(a.y,r,H()-r));
const approach=(a,b,k)=>mix(a,b,1-exp(-dt*k));
const diff=(a,b)=>atan2(sin(a-b),cos(a-b));
const face=(a,k=11)=>{let d=diff(a,p.yaw);let turn=clamp(d,-1,1);p.turn=approach(p.turn,turn,12);p.yaw+=d*(1-exp(-k*dt))};
const gaze=(a)=>atan2(a.x-p.x,(a.y-p.y)*1.32);
const age=()=>t-since;
function state(next){
 if(next!=='free')p.airborne=false;
 mode=next;pet.dataset.mode=next;since=t;idle=null;
 p.hangLoop=next==='hang';
 pet.setAttribute('aria-label',next==='hang'?'Pico, drag to release':'Pico, click to pet or drag');
 house.dataset.tip=$('send').textContent=['home','enter'].includes(next)?'Release':'Send home';
 pet.style.zIndex=['home','enter','exit'].includes(next)?'5':'3';
}
function rest(){state('free');activity=t;v=point(0,0);followDelay=t+.18}
function hang(a){
 state('hang');pin=a;quiet=t;activity=t;v=point(0,0);p.roll=0;flips=0;spinSpeed=0;
 p.hookHeading=p.yaw;typingPlace=null;transition=null;
}
function easeTo(a,seconds,h=0,kind='move'){
 transition={a:copy(p),b:a,start:t,duration:seconds,h,kind}
}
function path(){
 let z=transition,q=clamp((t-z.start)/z.duration),u=ease(q);
 Object.assign(p,lerp(z.a,z.b,u));p.y-=4*z.h*u*(1-u);p.shadow=4*z.h*u*(1-u)/sizePx();
 if(q===1)transition=null;
 return q
}
function react(){
 heartAt=t;quiet=activity=t;
 $('heart').animate([{opacity:0,transform:'translateY(6px) scale(.3)'},{opacity:1,offset:.2,transform:'scale(1.15)'},{opacity:0,transform:'translateY(-38px) scale(.9)'}],{duration:820});
}
function clearFood(){for(const f of queue)f.el.remove();queue=[];meal=null;call=null;if(mode==='eat'){transition=null;rest()}}
function ring(a){
 const el=document.createElement('span');place(el,a);el.className='snack';el.style.cssText+=';width:24px;height:24px;border:2px solid #62cfb6;box-shadow:0 0 2px #555;border-radius:50%';
 $('snacks').append(el);el.animate([{scale:'.4',opacity:1},{scale:'2',opacity:0}],380).onfinish=()=>el.remove()
}
function feed(a){
 if(mode==='hang'&&pin)return;
 if(mode==='hang')releaseFromHook();
 if(!['free','eat','watch','type','stow'].includes(mode))return;
 if(!$('food').checked){
  ring(a);if(!call&&!meal&&dist(p,a)>sizePx()*.9)call=a
 }else{
  drops=drops.filter(s=>t-s<1);
  if(queue.length>=3||drops.length>=3)return;
  const el=document.createElement('span');el.className='snack';el.textContent=['🐟','🍪','🍬'][snackIndex++%3];
  place(el,a);$('snacks').append(el);el.animate([{translate:'0 -25px',opacity:.2},{translate:'0 0',opacity:1}],260);
  queue.push({...a,el});drops.push(t)
 }
 if(mode==='type'){transition=null;state('stow')}
}
function beginMeal(){
 const item=queue[0]||call;if(!item)return;
 const a=gaze(item),r=sizePx();
 const goal=item.el?feedingGoal(item,a):item;
 const d=dist(p,goal),length=d/r,jump=ease((length-1.1)/.45);
 const duration=mix(.32+.38*length,min(2.2,.38+d/2450),jump)/coatPace;
 meal={item,a,jump,reached:null,duration};
 state('eat');easeTo(goal,duration,max(0,min(r*min(.96,.34+.08*length),min(p.y,goal.y)-r*.32))*jump);
 transition.start+=.34
}
function foodMotion(g){
 const {a,jump,item}=meal;
 face(a,12);
 if(item.el){
  g.feeding=1;
  const goal=feedingGoal(item,a);
  if(transition)transition.b=goal;
  else {p.x=approach(p.x,goal.x,24);p.y=approach(p.y,goal.y,24)}
 }
 const launch=age()-.34,contact=launch-meal.duration;
 if(transition){
  const q=path();
  g.walk=(1-jump)*sin(PI*q);
  g.stretch=jump*ease(q/.32)*(1-ease((q-.64)/.36));
  g.fly=jump*4*ease(q)*(1-ease(q));
  g.impact=jump*ease((launch+.26)/.19)*(1-ease((launch+.07)/.14));
  g.touch=jump*ease((q-.56)/.36);
  if(!transition)meal.reached=t+.26*jump;
  return
 }
 g.touch=jump*(1-ease(contact/.17));
 g.impact=jump*ease((contact+.015)/.095)*(1-ease((contact-.08)/.18));
 let e=t-meal.reached;
 if(e<0)return;
 if(item.el){
  g.bow=ease(e/.34)*(1-ease((e-.96)/.36));g.chew=Math.pow(sin(PI*3*clamp((e-.34)/.62)),2);

 }
 if(e>(item.el?1.34:.08)){
  queue=queue.filter(f=>{if(dist(f,item)>=sizePx()*.36)return true;f.el.remove();return false});
  if(!item.el)call=null;meal=null;rest();
  if(dist(p,mouse)<sizePx()*1.2)followDelay=Infinity
 }
}
function drawBite(){
 const {item,reached}=meal;
 if(!item.el||reached===null||t<reached)return;
 const gap=dist(p.mouth,item)/sizePx();
 // Wait for actual contact before the snack disappears into the mouth.
 if(!meal.contact&&p.bow>.82&&gap<.08)meal.contact=t;
 const eaten=meal.contact?ease((t-meal.contact)/.12):0;
 for(const f of queue)if(dist(f,item)<sizePx()*.36){
  const target=lerp(f,item,ease((t-reached)/.32));
  place(f.el,lerp(target,p.mouth,eaten));
  f.el.style.scale=1-eaten;
  f.el.style.opacity=1-eaten
 }
}
function drop(){
 let speed=hypot(v.x,v.y),flung=speed>370;
 let power=1-exp(-speed/1400);
 const magnitude=flung?(300+1800*power)/speed:0;
 const duration=flung?.32+.43*power:.29;
 toss={vx:v.x*magnitude,vy:v.y*magnitude-710*duration,duration,flung};
 state('toss');p.hangLoop=false;impactAt=-9;
}
function throwMotion(g){
 let e=age(),q=clamp(e/toss.duration),land=e-toss.duration;
 if(q<1){
  let z=toss;z.vy+=dt*1420;
  p.x+=z.vx*dt;p.y+=z.vy*dt;
  let b=limit(p);if(b.x!==p.x||b.y!==p.y){
   bump(b.x-p.x,b.y-p.y);
   if(b.x!==p.x)z.vx*=-.64;if(b.y!==p.y)z.vy*=-.64;Object.assign(p,b)
  }
  z.vx*=exp(-dt);z.vy*=exp(-dt);
  if(z.flung)face(atan2(z.vx,z.vy));g.stretch=g.fly=sin(PI*q);p.shadow=.83*sin(PI*q)
 }else{
  p.shadow=0;g.impact=1-ease(land/.21);
  if(toss.flung){
    g.sprawl=(1-ease((land-.4)/.54));g.sleep=.86*(1-ease((land-.68)/.45));
    g.glance=.78*sin(land*24)*ease((land-.87)/.16)*(1-ease((land-1.31)/.3))
  }
  if(land>(toss.flung?1.62:.32)){rest();if(dist(p,mouse)<sizePx()*1.18)followDelay=Infinity}
 }
}
function bump(x,y){p.edgeTime=t;p.edgeX=Math.sign(x);p.edgeY=Math.sign(y)}
function sendHome(){
 clearFood();drag=held=null;target=null;transition=null;flips=spinSpeed=p.roll=0;spinAnchor=null;
 const b=middle(house),d=dist(p,b);home={start:copy(p),duration:.23+d/(sizePx()*3.7*coatPace)};
 state('enter');v=point(0,0)
}
function release(){
 if(mode==='enter'){rest();return}
 house.classList.add('open');state('exit');home={yaw:p.yaw};transition=null;
}
function homeMotion(g){
 let b=middle(house),e=age(),ratio=house.offsetWidth*.64/sizePx();
 if(mode==='enter'){
  let u=clamp(e/home.duration);
  let old=copy(p);Object.assign(p,lerp(home.start,b,ease(u)));
  let d=dist(old,p);face(atan2(b.x-home.start.x,b.y-home.start.y));
  scale=mix(1,ratio,ease(u));g.run=g.walk=ease(e/.15)*(1-ease((u-.8)/.2));p.step+=min(dt*3.8,d/sizePx()*.9);
  if(u>.75)house.classList.add('open');
  if(u===1){state('home');p.yaw=0}
 }else if(mode==='home'){
  Object.assign(p,b);p.y+=4;scale=ratio*(.45+.55*ease(e/.8));
  if(e>.45)house.classList.remove('open');
  g.walk=sin(PI*clamp(e/.8));p.step+=dt*2.5;
  g.glance=.8*tanh((mouse.x-p.x)/170);g.pitch=.3*tanh((p.y-mouse.y)/160);
  g.wash=ease((e%23-3)/.6)*(1-ease((e%23-6)/.7));g.sleep=ease((e%23-14)/.8)*(1-ease((e%23-21)/.6))
 }else if(e<.85){
  Object.assign(p,b);p.yaw=home.yaw+PI*ease((e-.08)/.52);g.impact=ease((e-.53)/.28);scale=ratio*(1-.4*g.impact)
 }else{
  if(!transition){house.classList.remove('open');easeTo(limit(dist(mouse,b)<160?point(b.x,H()*.52):point(mouse.x,mouse.y-60)),.82,70)}
  let q=path();scale=mix(ratio*.6,1,ease(q/.87));g.stretch=g.fly=sin(PI*q);
  if(!transition){rest();followDelay=Infinity}
 }
}
function targetMotion(){
 const gap=sizePx()*.22+22;
 let b=point(clamp(mouse.x,50,W()-50),mouse.y+(mouse.y<gap+25?gap:-gap));
 const el=$('targets');
 function pop(){
  target={...b,choice:0};place(el,b);el.hidden=false;
  el.animate([{translate:'0 '+(mouse.y-b.y)+'px',scale:'.1',opacity:0},{translate:'0 0',scale:'1',opacity:1}],200)
 }
 if(!target)pop();
 let dx=mouse.x-target.x,dy=mouse.y-target.y;
 target.choice=hypot(dx+23,dy)<21?1:hypot(dx-23,dy)<21?2:0;
 if(!target.choice&&t-targetMove>.17&&dist(target,b)>10){
   const old=el.cloneNode(true);old.removeAttribute('id');old.className='shrinking';el.after(old);
   old.animate([{opacity:1},{translate:(mouse.x-target.x)+'px '+(mouse.y-target.y)+'px',scale:'.1',opacity:0}],145).onfinish=()=>old.remove();
   pop()
 }
 [...el.children].forEach((c,i)=>c.classList.toggle('hot',i+1===target.choice))
}
function typing(){
 if(mode==='hang'&&pin)return;
 if(mode==='hang')releaseFromHook();
 if(!['free','type','stow'].includes(mode))return;
 typingAt=t;activity=t;
 if(mode==='type')return;
 state('type');let b=copy(p);
 typingPlace=limit(b);easeTo(typingPlace,.38,min(42,dist(p,b)*.4))
}
function hookMotion(g){
 const e=age(),s=t-quiet;
 g.hang=1;g.curl=ease((e-3.2)/1.4);g.sleep=ease((s-10)/4);
 g.wash=ease((s-6.5)/.55)*(1-ease((s-9.4)/.55));
 g.tilt=swing(g.curl*(.058*sin(2.7*e)+.013*sin(4.3*e)));
 p.yaw=p.hookHeading+diff(0,p.hookHeading)*ease((e-.44)/(.84+abs(diff(0,p.hookHeading))*.44));
 let attention=(1-g.sleep)*(1-g.wash);
 g.glance=clamp(diff(0,p.yaw)+attention*1.05*tanh((mouse.x-p.x)/(sizePx()+65))+g.wash*.15,-1.19,1.19);
 g.pitch=.41*tanh((p.y-mouse.y+sizePx()*.3)/(sizePx()+65))*attention-.24*g.wash-g.sleep*(.34+.07*sin(t*2));
}
function watchMotion(g){
 const e=age(),d=dist(mouse,p),close=d<sizePx()*.94;
 const relative=diff(gaze(mouse),p.yaw);
 const behind=abs(relative)>1.85&&d>24;
 let back=sin(PI*clamp(e/.58));
 p.step+=dt*2.7;g.walk=back;
 if(e<.58)Object.assign(p,limit(point(p.x-88*sin(p.yaw)*dt*back,p.y-68*cos(p.yaw)*dt*back)));
 g.glance=clamp(relative,-1,1);
 if(behind&&p.stand<.15&&e>.46)face(gaze(mouse),8);
 else if(!behind){
  g.stand=close?ease((e-.67)/.49):0;g.paw=ease((e-.82)/.52)*(1-g.stand);
  g.aim=tanh((mouse.x-p.x)/18);
 }
 if(t-activity>.38||(!close&&t-shakeAt>.57)){
  g.stand=g.paw=0;
  if(max(p.stand,p.paw)<.09&&e>.52){rest();if(d<sizePx()*1.14)followDelay=Infinity}
 }
}
function walkMotion(g){
 const r=sizePx(),d=dist(mouse,p),wait=t-activity,speed=hypot(v.x,v.y);
 const unit=point((mouse.x-p.x)/max(1,d),(mouse.y-p.y)/max(1,d));
 if(wait>1.38&&speed<24){
  if(!idle){
   let a=diff(p.yaw,0),radius=Math.sign(a)*r*.44;
   idle={a,radius,start:copy(p),time:t+1.72,duration:(.2+abs(a)*.94)/coatPace}
  }
  let {a,radius,start,time,duration}=idle;
  let q=clamp((t-time)/duration),after=t-time-duration;
  p.yaw=a*(1-ease(q));
  const old=copy(p);
  Object.assign(p,limit(point(start.x+radius*(cos(p.yaw)-cos(a)),start.y+radius*.76*(sin(p.yaw)-sin(a)))));
  p.step+=dist(p,old)/r*2.15;g.walk=sin(PI*q);g.sit=ease(after/.55);
  g.wash=ease((after-.78)/.48)*(1-ease((after-4.45)/.46));g.sleep=ease((after-8)/3);
  g.glance=clamp(diff(gaze(mouse),p.yaw),-.76,.76)*(1-ease(q));
  return
 }
 idle=null;
 if(t<followDelay||p.sit>.08||d<r*.55&&speed<48){
  v=point(0,0);g.glance=clamp(diff(gaze(mouse),p.yaw),-1,1);return
 }
 const trackingSpeed=cursorDistance/dt;
 followSpring(unit,d,r,trackingSpeed>0);
 if(speed<=25)g.glance=clamp(diff(gaze(mouse),p.yaw),-.96,.96);
 const edgeNow=min(mouse.x,mouse.y,W()-mouse.x,H()-mouse.y)<4&&d<r;
 if(edgeNow&&!edge)bump(-unit.x,-unit.y);edge=edgeNow;
 const cruise=p.airborne&&speed>380&&!(trackingSpeed>175&&trackingSpeed<620&&speed<650);
 tickGait(cruise?max(cursorDistance,dt*900):cursorDistance,true);
 following=true;
 p.airborne=gait.lift>.45;
 g.fly=gait.lift;g.walk=gait.steps;g.run=gait.pace;
 g.stretch=g.fly*.65;g.windX=g.fly*v.x/1100;g.windY=g.fly*v.y/1100;g.lag=tanh(v.x/380)
}
let following=false,cursorDistance=0,sample=copy(mouse);
function frame(ms){
 dt=clamp((ms/1000)-last,.001,.045);t=last=ms/1000;
 const before={x:p.x,y:p.y,yaw:p.yaw,step:p.step};
 following=false;cursorDistance=dist(mouse,sample);sample=copy(mouse);
 const g=Object.fromEntries(channels.map(k=>[k,0]));
 if(hidden){requestAnimationFrame(frame);return}
 scale=1;p.shadow=0;
 if((queue.length||call)&&['free','watch'].includes(mode)&&!flips)beginMeal();
 if(mode==='hang')hookMotion(g);
 else if(mode==='drag'){
  g.hang=1;g.tilt=swing(.59*tanh(v.x/700));g.glance=clamp(diff(0,p.yaw),-1.15,1.15);
  g.pitch=.16;targetMotion()
 }else if(mode==='eat')foodMotion(g);
 else if(mode==='toss')throwMotion(g);
 else if(['home','enter','exit'].includes(mode))homeMotion(g);
 else if(mode==='watch')watchMotion(g);
 else if(mode==='type'||mode==='stow'){
  const entering=mode==='type';
  if(entering&&transition){let q=path();g.stretch=sin(PI*q)*p.shadow}
  face(0);g.type=+(entering&&!transition);g.tap=+(t-typingAt<.17);
  g.sleep=ease((t-typingAt-6)/4);g.run=ease((t-typingAt-3)/2);
  if(!entering&&p.type<.04)rest()
 }else if(!spinAnchor&&!held)walkMotion(g);
 if(flips){
  spinSpeed=approach(spinSpeed,flips>1?3.3:2.3,21);
  p.roll+=spinSpeed*dt*rollSign;
  if(abs(p.roll)>=1){p.roll-=rollSign;if(!--flips){p.roll=0;spinAnchor=null;impactAt=t;rest();if(dist(mouse,p)<sizePx())followDelay=Infinity}}
 }
 const pat=t-heartAt;
 g.joy=pat<.58?1:0;g.nod=pat<.38?9*sin(20*pat)*exp(-pat*7):0;
 g.impact=max(g.impact,sin(PI*clamp((t-impactAt)/.28)));
 g.lick=g.wash*(.5-.5*cos(t*10.5))**2;
 if(!following){tickGait(0,false);p.airborne=false;gait.desired=p.yaw}
 for(let key of channels){
  if(following&&['walk','run','fly'].includes(key)||key==='tilt'&&g.hang){p[key]=g[key];continue}
  if(['step','roll','shadow','turn'].includes(key))continue;
  p[key]=approach(p[key],g[key],key==='sleep'?8:key==='glance'?9:key==='nod'||key==='lick'||key==='tap'?34:16);
 }
 groundStride(before,(following||g.walk>0)&&p.fly<.85&&p.hang<.5);
 p.turn=approach(p.turn,0,4);
 bend((p.x-before.x)/dt/sizePx(),(before.y-p.y)/dt/sizePx());
 p.width=renderWidth()*scale*(1+p.fly*.11);
 let dim=p.width/2.45;
 pet.style.width=pet.style.height=dim+'px';
 rig(p,t);
 if(mode==="eat"&&meal)drawBite();
 if((mode==='hang'&&pin)||mode==='drag'){
  const anchor=mode==='drag'?mouse:pin;
  p.x=anchor.x-p.grip[0];p.y=anchor.y-p.grip[1];
 }
 const hook=$('hook');hook.hidden=mode!=='hang';place(hook,point(dim/2+p.grip[0],dim/2+p.grip[1]+2));
 place(pet,p);
 for(const food of queue)food.el.style.fontSize=sizePx()*.16+'px';
 if(mode!=='drag'&&!$('targets').hidden){
  const controls=$('targets');controls.hidden=true;
  const old=controls.cloneNode(true);old.removeAttribute('id');old.className='shrinking';old.hidden=false;controls.after(old);
  old.animate([{opacity:1},{translate:(p.x-parseFloat(old.style.left))+'px '+(p.y-parseFloat(old.style.top))+'px',scale:'.1',opacity:0}],150).onfinish=()=>old.remove()
 }
 requestAnimationFrame(frame)
}
function move(a){
 const time=now(),elapsed=max(.005,time-lastStep),dx=a.x-mouse.x,dy=a.y-mouse.y,speed=hypot(dx,dy)/elapsed;
 prev=mouse;mouse=a;lastStep=time;
 if(dist(a,prev)<.3)return;
 activity=t;followDelay=0;
 if(mode==='hang'&&dist(p,mouse)<sizePx()*.85)quiet=t;
 if(held&&!drag&&dist(held,a)>4){
  drag=held;clearFood();state('drag');p.roll=flips=0;spinAnchor=null;target=null;
 }
 if(drag){
   if(hypot(dx,dy)>1)targetMove=t;
   v.x=mix(v.x,dx/elapsed,.54);v.y=mix(v.y,dy/elapsed,.54);return
 }
 if(mode==='type'){state('stow');transition=null}
 if(!['free','watch'].includes(mode)||flips||held)return;
 if(speed>710){
   if(dx*lastMotion.x+dy*lastMotion.y<-.5*hypot(dx,dy)*hypot(lastMotion.x,lastMotion.y))shakeHistory.push(t);
   lastMotion=point(dx,dy)
 }
 shakeHistory=shakeHistory.filter(at=>t-at<.58);
 if(shakeHistory.length>=2){shakeAt=t;shakeHistory=[]}
 if(mode==='free'&&(t-shakeAt<.19||(!p.airborne&&speed<145&&dist(p,a)<sizePx()*.44&&a.y>p.y+sizePx()*.11))){
  state('watch');v=point(0,0)
 }
}
const coords=e=>point(e.clientX,e.clientY);
window.addEventListener('pointermove',e=>{if(drag||!e.target.closest('aside,footer,nav,#menu,#paper,dialog'))move(coords(e))});
pet.onpointerdown=e=>{
 if(e.button!==0||mode==='home')return;
 e.preventDefault();e.stopPropagation();pet.setPointerCapture(e.pointerId);
 held=mouse=coords(e);v=point(0,0);lastStep=now();quiet=t
};
window.addEventListener('pointerup',e=>{
 if(!held)return;
 if(drag){
  let choice=target?.choice;
  if(choice===1||dist(mouse,middle(house))<42)sendHome();
  else if(choice===2)hang(point(target.x+23,target.y));
  else{if(now()-lastStep>.09)v=point(0,0);drop()}
 }else react();
 drag=held=null;target=null
});
window.onpointercancel=()=>{if(drag)drop();drag=held=null};
$('stage').onpointerdown=e=>{if(e.button===0){move(coords(e));feed(mouse)}};
window.addEventListener('wheel',e=>{
 if(e.target.closest('textarea,dialog')||abs(e.deltaY)<abs(e.deltaX))return;
 if(mode==='hang'&&pin)return;
 if(mode==='hang')releaseFromHook();
 if(!['free','watch'].includes(mode))return;
 e.preventDefault();activity=t;
 if(!flips){rollSign=Math.sign(e.deltaY)||1;state('free');v=point(0,0);spinAnchor=copy(p)}
 flips=min(3,flips+1)
},{passive:false});
window.onkeydown=e=>{
 if(e.metaKey||e.ctrlKey||e.altKey||e.isComposing||$('about').open)return;
 if(e.key==='Escape'){$('menu').hidden=$('paper').hidden=true;return}
 if(e.target===pet&&e.key==='Enter'){if(mode==='hang')releaseFromHook();else react();return}
 if(e.target.closest('button,input,a'))return;
 if(e.key.length===1||e.key==='Backspace'||e.key==='Enter')typing()
};
function choice(id,fn){
 const list=[...$(id).children];
 list.forEach((el,i)=>el.onclick=()=>{list.forEach(b=>b.setAttribute('aria-pressed',b===el));fn(i,el)})
}
choice('coat',(i,b)=>{p.coat=document.body.dataset.coat=b.title.toLowerCase();coatPace=[1,1.14,.82][i]});
choice('size',i=>size=i);
function releaseFromHook(){pin=null;spinAnchor=null;v=point(0,0);if(mode==='home')release();else{rest();followDelay=Infinity}}
$('finder').onclick=()=>$('about').showModal();
$('notes').onclick=()=>{$('paper').hidden=!$('paper').hidden;if(!$('paper').hidden){if(mode==='hang')releaseFromHook();
  const paper=$('paper');
  if(W()>720){
    const right=p.x<W()/2;
    paper.style.left=(right?W()*.74:W()*.26)+'px';
  }else paper.style.left='50%';
  document.querySelector('textarea').focus()}};
document.querySelectorAll('.close').forEach(b=>b.onclick=()=>{if(b.parentNode.close)b.parentNode.close();else b.parentNode.hidden=true});
$('trash').onclick=()=>{clearFood();$('trash').animate([{rotate:'-8deg'},{rotate:'9deg'},{rotate:'0deg'}],260)};
house.onclick=$('send').onclick=()=>{if(hidden)toggleHide();if(['home','enter'].includes(mode))release();else sendHome()};
function toggleHide(){pet.hidden=hidden=!hidden;$('hide').textContent=hidden?'Show Pico':'Hide Pico'}
$('hide').onclick=toggleHide;$('reset').onclick=()=>location.reload();
$('rename').onclick=()=>{const name=prompt('Name your cat',$('name').textContent)?.trim();if(name)$('name').textContent=name.slice(0,18)};
function menu(e){e.preventDefault();$('menu').hidden=false;place($('menu'),point(clamp(e.clientX,5,W()-177),clamp(e.clientY,5,H()-158)))}
pet.oncontextmenu=house.oncontextmenu=menu;
window.addEventListener('click',()=>{$('menu').hidden=true});
const icons=[...dock.querySelectorAll('button')];
let dockX=-1e4;
dock.onpointermove=e=>dockX=e.clientX;
dock.onpointerleave=()=>dockX=-1e4;
function magnify(){
 const base=W()<620?48:60;
 icons.forEach((b,i)=>{
  const x=W()/2+(i-1.5)*(base+6)+(i===3?6:-4);
  const next=base*(1+.55*exp(-1*((x-dockX)/60)**2));
  const value=mix(b.currentSize??base,next,.32);
  if(b.currentSize!==next){b.currentSize=abs(next-value)<.1?next:value;b.style.height=b.style.width=b.currentSize+"px"}
 });
 requestAnimationFrame(magnify)
}
// Keep the visible baseline above the guide. Bricolage's ink ends at
// 0.81em in the 1em line box. Preserve the aspect ratio on shallow screens.
function layout(){
 const title=document.querySelector('h1'),guide=$('guide');
 const w=W(),h=H(),pad=guide.offsetLeft;
 const footer=document.querySelector('footer').getBoundingClientRect();
 const available=footer.left<pad+224?footer.top-14:h-min(pad,24);
 const top=title.offsetTop;
 const full=w*.519;
 guide.classList.toggle('dense',available-top-full*.82<220);
 const wide=w>=900&&available-top-full*.82<165 || w>=450&&h<470;
 guide.classList.toggle('wide',wide);
 const underDock=pad+guide.offsetWidth+16>w/2-173;
 const bottom=min(available,underDock?h-(h<=480?84:113):h);
 const limitY=pad+guide.offsetWidth+8>footer.left?min(bottom,footer.top-9):bottom;
 const latest=limitY-guide.offsetHeight;
 const font=min(full,max(72,(latest-top-10)/.82));
 title.style.fontSize=font+'px';
 let y=min(latest,top+font*.82+clamp(w*.018,12,30));
 let catY=h*.49;
 if(guide.offsetWidth+pad>w/2-sizePx()*.52 && y<catY+sizePx()*.55){
  if(latest>=catY+sizePx()*.55)y=catY+sizePx()*.55;
  else {y=latest;catY=max(65,y-sizePx()*.6)}
 }
 guide.style.top=Math.round(y)+'px';
 if(mode==='hang'&&!pin){p.x=w/2;p.y=catY;mouse=copy(p)}
 else{if(pin)pin=limit(pin);Object.assign(p,limit(p))}
}
window.onresize=layout;
hang(null);layout();
document.fonts.ready.then(layout);
requestAnimationFrame(frame);magnify();

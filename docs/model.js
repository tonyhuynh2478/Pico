const canvas=document.querySelector('#model');
function renderer(){
 const gl=canvas.getContext('webgl2',{alpha:true,premultipliedAlpha:true});
 if(!gl)throw Error('WebGL 2 unavailable');
 const program=gl.createProgram();
 for(const [type,src] of [[gl.VERTEX_SHADER,`#version 300 es
 void main(){gl_Position=vec4(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.,0.,1.);}`],[gl.FRAGMENT_SHADER,fragment]]){
   const s=gl.createShader(type);gl.shaderSource(s,src);gl.compileShader(s);
   if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(s));
   gl.attachShader(program,s);
 }
 gl.linkProgram(program);
 if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));
 gl.useProgram(program);
 const ptr=gl.getUniformLocation(program,'u[0]');
 return (data,n)=>{
   if(canvas.width!==n){canvas.width=canvas.height=n;gl.viewport(0,0,n,n)}
   gl.uniform4fv(ptr,data);gl.drawArrays(gl.TRIANGLES,0,3);
 };
}
let draw;
try{draw=renderer()}catch(error){
 console.error(error);
 const message=document.createElement('p');
 message.id='compat';message.textContent='Enable WebGL 2 in your browser to play with Pico.';
 document.body.append(message);draw=()=>{};
}
const {sin,cos,abs,min,max,PI,hypot,atan2,exp,tanh}=Math, TAU=2*PI;
const clamp=(n,a=0,b=1)=>min(b,max(a,n)), mix=(a,b,f)=>a+(b-a)*f;
const ease=x=>{x=clamp(x);return x*x*(3-2*x)};
const palettes={
 white:['fffefe','d7d8e5','e3e2ef','f3f3fa','393449','f9a5b8','a59db6'],
 cream:['ffeac7','eac7a0','efd3ae','fbe3bd','493438','ff9986','c39478'],
 black:['302e3b','232331','272636','39374a','ffffff','d78790','9690a6']
};
const U=new Float32Array(136);
function set(i,x,y,z,w=0){U.set([x,y,z,w],4*i)}
// Inverse of shader.js model(), in CSS pixels. Both targeting and rendering
// use the same lens and model scale, independent of canvas pixel density.
const bite={view:.12+.85*.46,y:22,z:35,pitch:.80};
const renderWidth=()=>sizePx()*2.35;
function projectModel(x,y,z,yaw,spin,bank,width,shift=0){
 const X=x*cos(yaw)+z*sin(yaw),Z=z*cos(yaw)-x*sin(yaw);
 const Y=y*cos(spin)-Z*sin(spin),depth=Z*cos(spin)+y*sin(spin);
 const k=width/316*510/(510-depth);
 return [(X*cos(bank)+Y*sin(bank))*k,((Y*cos(bank)-X*sin(bank))*k+shift*width/316)]
}
function lipPoint(coat){
 const dark=coat==='black',lip=dark?12.4:11.1;
 return [lip,32*Math.sqrt(1-(lip/(dark?30:32))**2)]
}
function feedingGoal(item,yaw){
 const [lip,surface]=lipPoint(p.coat),c=cos(bite.pitch),s=sin(bite.pitch);
 const [dx,dy]=projectModel(0,bite.y+lip*c+surface*s,bite.z+surface*c-lip*s,yaw,-bite.view,0,renderWidth());
 return point(item.x-dx,item.y-dy)
}
function rig(p,t){
 const {coat,yaw,hang,roll,fly,walk,run,step,sit,bow,lick,wash,type,joy,sleep,sprawl,stand,paw,turn,glance,pitch,tilt,hangLoop,stretch}=p;
 const black=+(coat==='black'),cream=+(coat==='cream'), riding=hang>.01;
 const stride=step*TAU, pulse=cos(stride-TAU*.37),breath=sin(2.3*t);
 const air=fly*(1-hang),moving=max(walk,air)*(1-sit)*(1-hang);
 const radius=23+5*cream-4*black+breath*.65-4.7*spine.stretch*air;
 const weight=gait.blend*walk*(1-air)*(1-hang)*(1-type)*(1-sit)*(1-bow)*(1-wash)*(1-stand)*(1-paw);
 const bound=ease(run)*weight;
 const bounce=(1-bound)*(2.5*walk*abs(sin(stride))+walk*run*(3.8+3.8*sin(stride-.8)))+bound*(4+9*pulse+4*cos(2*stride-TAU*.74));
 const base=41-bounce-10*air+p.impact*9-stand*19;
 const view=mix(.12+.35*moving+.26*hang*cos(yaw)**2+.47*sprawl,bite.view,p.feeding);
 const spin=roll*TAU-view,bank=tilt+turn*air*.13;
 const n=max(100,min(560,Math.round(sizePx()*2.35*min(devicePixelRatio,1.5))));
 set(0,n,n,316/n,-12*sin(roll*PI)**2);
 set(1,cos(bank),-sin(bank),cos(spin),-sin(spin));
 let hx=sin(glance)*7,hy=base-48-7*black+3*cream+5*sit+3*lick+p.nod+breath+sleep*6-stand*23;
 let hz=24+moving*7+bound*9*pulse+air*10-15*sit-stand*12;
 hy+=5*bound*sin(stride-TAU*.37);hy=mix(hy,bite.y,max(bow,sprawl))+2.4*p.chew;hz=mix(mix(hz,40,sprawl),bite.z,bow);
 hy=mix(hy,8-14*abs(sin(yaw))-25*max(0,-cos(yaw))+breath+sleep*6,hang);
 hz=mix(hz,49+7*abs(sin(yaw)),hang);
 const nod=mix(view*.75*cos(yaw+glance)+pitch-.25*wash-.24*sleep-.014*p.nod+.10*hang,-bite.pitch,bow)-.06*p.chew;
 const lean=.13*glance-.13*wash+.28*tilt;
 set(2,hx,hy,hz);set(3,cos(glance),sin(glance),cos(nod),-sin(nod));set(4,cos(lean),sin(lean),0);
 let x,y,z;
 for(let j=0;j<4;j++){
   let a=j/3;
   if(!j)x=4*sin(glance);
   else for(let i=j*2-2;i<j*2;i++){
    const f=spine.flow[i],drift=f.x*cos(yaw)+f.y*sin(yaw);
    const curve=.7*drift+sin(spine.phase*1.28-i*.6)*.1*air-.24*tanh(gait.omega/5)*i/5;
    x+=sin(curve)*(6.4+2.7*spine.stretch*air)*moving
   }
   y=base-29-4*black+2*cream+17*a*sit+5*bow+stand*(33*a-17)+bound*((1-2*a)*5*sin(stride-TAU*.37)-6*max(0,-pulse)*sin(a*PI))+air*3*sin(5*t-a*3);
   z=12-a*(40+4*black+11*stretch+6*spine.stretch*air-28*sit)+bound*13*pulse*(.5-a);
   y+=p.touch*(4-12*a);y=mix(y,[8,1,9,26][j],hang);z=mix(z,[12,0,-14,-26][j],hang);
   y=mix(y,57-radius,sprawl);z=mix(z,17-48*a,sprawl);
   set(5+j,x,y,z,radius)
 }
 for(let j=0;j<4;j++){
   const front=j<2,side=j%2?1:-1;
   let q=(step+(j%2)*.5+(front?0:.25))%1;
   let swing=clamp((q-.59)/.41),sweep=q<.59?1-2*q/.59:2*ease(swing)-1;
   const r=(step+(front?.5:0)+side*.025+1)%1,arc=clamp((r-.24)/.76);
   const height=mix(10*sin(PI*swing)**2,17*sin(PI*arc)**2+12*max(0,pulse)*sin(PI*arc),run);
   let px=side*(front?16:14),py=48-walk*height,pz=front?25:z-1;
   pz+=walk*(mix(sweep*13,(r<.24?1-2*r/.24:2*ease(arc)-1)*20+(front?10:-12)*max(0,pulse),run))*(1-.23*side*turn);
   if(p.touch>0){
     py=mix(py,front?48:24,p.touch);
     pz+=front?7*p.touch:0
   }
   py=mix(py,(front?29:20)+5*sin(6*t+j),air*(1-p.touch));pz+=air*(front?20:-24);
   py=mix(py,front?57:53,hang);pz=mix(pz,front?29:-28,hang);
   px+=hang*side*5+hang*4*sin(4*t+side);py-=p.curl*(front?12:6)*max(0,sin(t*3+j));
   if(front){
     const up=clamp(stand+(j===0?paw:0));
     const reach=stand*max(0,side*p.aim)*(.5+.5*sin(t*13+side));
     py=mix(py,4-40*stand-19*reach,up);pz+=up*12+reach*16;px+=12*reach*side;
     if(j===1){px=mix(px,hx+9,wash);py=mix(py,hy+25-2*lick,wash);pz=mix(pz,hz+32,wash)}
     py=mix(py,43-9*max(0,sin(t*21+side*1.55))*p.tap,type);pz=mix(pz,38,type)
   }
   set(9+j,mix(px,side*39,sprawl),mix(py,48,sprawl),mix(pz,front?51:-56,sprawl))
 }
 contactPose(p,z,weight,pulse);
 tailPose(p,moving,air,bank);
 set(19,0,51,34,type);
 const colors=palettes[coat].map(hex=>hex.match(/../g).map(x=>parseInt(x,16)/255));
 colors.forEach((v,i)=>set(i===6?28:20+i,...v));
 const blink=max(exp(-1*(((t%3.8)-3.5)/.08)**2),sleep,wash*.94,p.impact*.8);
 set(26,joy,blink,sleep,run);set(27,black,max(lick,p.chew),0);set(29,cos(yaw),sin(yaw),hangLoop?1:0);
 set(30,cream,black,air,0);set(31,p.windX,-p.windY,t,hang);set(32,p.edgeX,-p.edgeY,clamp((t-p.edgeTime)/.4));set(33,p.shadow,roll,1,type);
 draw(U,n);
 const project=(x,y,z)=>projectModel(x,y,z,yaw,spin,bank,p.width,U[3]);
 p.grip=project(U[24],U[25]-radius-(hangLoop?18:0),U[26]-(hangLoop?radius*.45:0));
 // Undo localHead() for the centre of the lip on the head ellipsoid.
 const [lip,surface]=lipPoint(coat);
 const lx=surface*sin(glance),lz=surface*cos(glance);
 const ly=lip*cos(nod)-lz*sin(nod);
 const [mx,my]=project(U[8]+lx*cos(lean)+ly*sin(lean),U[9]+ly*cos(lean)-lx*sin(lean),U[10]+lz*cos(nod)+lip*sin(nod));
 p.mouth=point(p.x+mx,p.y+my);
}

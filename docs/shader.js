// WebGL 2 port of Pico.metal. Model units and rig indices match the macOS renderer.
const fragment = `#version 300 es
precision highp float;
uniform vec4 u[34];
out vec4 outColor;
#define saturate(x) clamp(x,0.0,1.0)
vec2 rot(vec2 p,vec2 r){return vec2(p.x*r.x-p.y*r.y,p.x*r.y+p.y*r.x);}
float seg(vec3 p,vec3 a,vec3 b){
 vec3 v=b-a;
 return length(p-a-v*saturate(dot(p-a,v)/max(dot(v,v),0.001)));
}
float ell(vec3 p,vec3 r){return (length(p/r)-1.0)*min(r.x,min(r.y,r.z));}
float blend(float a,float b,float k){
 float h=max(k-abs(a-b),0.0);
 return min(a,b)-h*h*(0.25/k);
}
float box(vec3 p,vec3 b,float r){
 vec3 q=abs(p)-b;
 return length(max(q,0.0))+min(max(q.x,max(q.y,q.z)),0.0)-r;
}
vec3 model(vec3 p){
 p.y-=u[0].w;
 p.xy=rot(p.xy,u[1].xy);p.yz=rot(p.yz,u[1].zw);p.xz=rot(p.xz,u[29].xy);
 return p;
}
vec3 localHead(vec3 p){
 p-=u[2].xyz;
 p.xy=rot(p.xy,u[4].xy);
 p.yz=rot(p.yz,u[3].zw);
 p.xz=rot(p.xz,u[3].xy);
 return p;
}
vec3 ear(vec3 h){
 vec3 e=vec3(abs(h.x)-26.0,h.y+29.0,h.z-1.0);
 e.x+=e.y*0.25;
 return e;
}
vec3 boardPoint(vec3 p){
 vec3 k=p-u[19].xyz;k.yz=rot(k.yz,vec2(.895,.446));return k;
}
vec2 mapCat(vec3 pos){
 vec3 p=model(pos );
 vec3 h=localHead(p );
 float d=ell(h,vec3(41.0+u[30].x*3.0-u[30].y*5.0,32.0-u[30].y*2.0,32.0));
 vec3 e=ear(h);
 float hgt=clamp(e.y+0.436*length(e.xz),-12.0,6.0);
 float r=9.6+0.40*hgt;
 float de=(length(vec3(e.x,e.y-hgt,e.z*1.15))-r)*.84;
 d=blend(d,de,8.0);
 vec2 res=vec2(d,0.0);
 float b=1e4;
 for(int i=5;i<8;i++)b=blend(b,seg(p,u[i].xyz,u[i+1].xyz),1.1);
 b-=u[5].w;
 if(b<res.x)res=vec2(b,1.0);
 if(u[29].z>0.5){
 // Sling at the waist, with a small attachment loop above the back.
 vec3 v=p-u[6].xyz;
 float radius=u[6].w;
 vec3 axis=normalize(u[5].xyz-u[7].xyz);
 float axial=dot(v,axis);
 float ring=length(vec2(length(v-axis*axial)-radius-0.8,axial))-2.55;
 vec3 eye=vec3(0.0,-radius-18.0,-radius*0.45);
 float stem=seg(v,vec3(0.0,-radius*0.90,-radius*0.45),eye+vec3(0.0,5.0,0.0))-2.0;
 vec3 loop=v-eye;
 float buckle=length(vec2(length(loop.xy)-5.2,loop.z))-1.85;
 float rope=min(ring,stem);
 if(rope<res.x)res=vec2(rope,6.0);
 if(buckle<res.x)res=vec2(buckle,7.0);
 }
 for(int j=9;j<=12;j++){
 vec3 a=u[j].xyz;
 vec3 root=(j<11?u[5].xyz:u[8].xyz);
 root.x+=(j%2==1?-1.0:1.0)*(j<11?13.0:10.0);
 float leg=seg(p,a,root)-(j<11?7.3:8.1);
 float foot=ell(p-a,vec3(10.3,9.4,10.5));
 float limb=blend(leg,foot,3.2)+u[30].y*1.2-u[30].x*0.85;
 if(limb<res.x)res=vec2(limb,j<11?2.0:3.0);
 }
 if(length(p-u[8].xyz)<res.x+88.0){
 float tail=1e4;
 vec3 prev=u[8].xyz;
 for(int k=13;k<=18;k++){
 vec3 q=u[k].xyz;tail=blend(tail,seg(p,prev,q),.42);prev=q;
 }
 if(tail-5.8<res.x)res=vec2(tail-5.8,4.0);
 }
 if(u[19].w>0.04){
 vec3 q=boardPoint(p );
 float board=box(q,vec3(46.0,2.0,18.0)*u[19].w,3.0*u[19].w);
 if(board<res.x)res=vec2(board,5.0);
 }
 return res;
}
float inside(float d){return 1.0-smoothstep(-0.52,0.52,d);}
vec2 line2(vec2 p,vec2 a,vec2 b){
 vec2 v=b-a;
 return p-a-v*saturate(dot(p-a,v)/max(dot(v,v),.0001));
}
vec3 faceColor(vec3 h){
 vec3 c=u[20].rgb,ink=u[24].rgb,blush=u[25].rgb;
 vec3 e=ear(h);
 if(e.z>0.0 && h.y < -21.0){
 float inset=length(vec2(e.x,e.y-clamp(e.y,-8.0,3.0)))-clamp(4.7+e.y*.38,1.25,6.0);
 c=mix(c,blush,inside(inset)*smoothstep(21.0,26.0,-h.y));
 }
 if(h.z<1.0)return c;
 if(u[30].x>0.0 && h.y< -8.0){
 vec2 q=vec2(abs(h.x),h.y);
 float stripe=min(length(line2(q,vec2(0.0,-29.0),vec2(0.0,-15.0)))-3.1,length(line2(q,vec2(14.0,-27.0),vec2(10.0,-17.0)))-2.35);
 c=mix(c,vec3(.95,.64,.36),inside(stripe)*.68);
 }
 vec2 p=vec2(abs(h.x),h.y);
 float joy=u[26].x,blink=u[26].y,sleep=u[26].z,almond=u[26].w;
 float dark=u[27].x;
 vec2 v=(p-vec2(16.0,3.0))/(1.0+.22*dark);
 float close=max(joy,blink);
 float wide=mix(5.3,6.7,almond);
 float tall=mix(6.3,4.6,almond)*(1.0-.14*dark)*(1.0-.74*sleep);
 float s=clamp(v.x/wide,-1.0,1.0);
 v.y+=s*(almond+1.35*dark)+.2;
 v.y-=mix(2.7,-3.4,joy)*(1.0-s*s)*close;
 float lid=max(1.12,tall*(1.0-close));
 float eye=(length(v/vec2(wide,lid))-1.0)*lid;
 float arc=length(vec2(max(abs(v.x)-wide+.6,0.0),v.y))-1.2;
 eye=mix(eye,arc,smoothstep(.62,.97,close));
 c=mix(c,ink,inside(eye));
 float glint=length(v-vec2(h.x>0.0?-1.5:1.5,-1.9))-1.42;
 c=mix(c,mix(vec3(1.0),u[20].rgb,dark),inside(glint)*inside(eye)*smoothstep(2.3,4.2,lid));
 float cheek=length((p-vec2(24.0,10.0))/vec2(5.5,2.7));
 c=mix(c,blush,(1.0-smoothstep(.65,1.15,cheek))*(1.0-dark)*.86);
 float nose=(length((p-vec2(0.0,8.0))/vec2(2.5,1.65))-1.0)*1.7;
 float gap=1.1+1.3*dark;
 float x=min(1.0,p.x/6.0);
 float y=10.0+gap+mix(2.4*sin(x*3.14159),4.1*(1.0-x*x),joy);
 float mouth=length(vec2(max(p.x-6.0,0.0),p.y-y))-.95;
 c=mix(c,ink,inside(min(nose,mouth)));
 float tongue=u[27].y;
 if(tongue>.01)c=mix(c,blush,inside(length(p-vec2(0.0,14.0+gap+2.0*tongue))-3.7*tongue));
 float whisk=length(line2(p,vec2(30.0,8.0),vec2(39.0,6.0)))-.72;
 c=mix(c,u[28].rgb,inside(whisk));
 return c;
}
vec4 pico(vec2 screen){
 vec2 xy=(screen.xy-u[0].xy*.5)*u[0].z;
 if(any(greaterThan(abs(xy),vec2(165.0,164.0))))return vec4(0.);
 vec3 ray=normalize(vec3(xy,-510.0));
 vec3 p=vec3(0.0,0.0,510.0)+ray*(-385.0/ray.z);
 vec2 hit;
 bool found=false;

 for(int j=0;j<54;j++){
 hit=mapCat(p );

 if(hit.x<.13){found=true;break;}
 p+=ray*(hit.x*.91);
 if(p.z < -145.0)break;
 }
 if(!found){
 // Soft ground contact plus a widening penumbra during flight.
 float air=saturate(.52*u[30].z+u[33].x+.45*u[30].w+.4*abs(sin(3.14159*u[33].y)));
 float ground=59.0+min(91.,180.0*u[33].x)+u[33].w*12.0;
 vec2 local=(xy-vec2(0.0,ground))/vec2(45.0+air*13.0,9.0+air*6.0);
 float alpha=exp(-1.6*dot(local,local))*(.31-.19*air)*(1.0-u[31].w);
 vec2 drift=vec2(u[31].x,-u[31].y);
 float speed=length(drift);
 if(speed>.12){
 vec2 dir=drift/speed;
 vec2 v=vec2(-dot(xy,dir),dot(xy,vec2(-dir.y,dir.x)));
 for(int j=0;j<4;j++){
 float phase=fract(u[31].z*2.55+float(j)*.37);
 float along=68.0+phase*70.0;
 float dy=(j%2==0?1.0:-1.0)*(14.0+float(j)*6.0);
 float dist=length(vec2(max(abs(v.x-along)-13.0*speed,0.),v.y-dy));
 float a=(1.0-smoothstep(.35,1.7,dist))*sin(phase*3.14159)*speed*.75;
 if(a>.005)return vec4(vec3(.83,.92,1.0)*a,a);
 }
 }
 if(u[32].z<1.0){
 vec2 n=vec2(u[32].x,-u[32].y);
 vec2 b=xy+n*64.0;
 for(int j=-1;j<=1;j++){
 vec2 dir=rot(-n,vec2(cos(float(j)*.65),sin(float(j)*.65)));
 float a=1.0-smoothstep(.5,2.5,length(line2(b,dir*(4.0+u[32].z*13.0),dir*(17.0+u[32].z*17.0))));
 a*=1.0-u[32].z;
 if(a>.01)return vec4(vec3(1.0,.73,.28)*a,a);
 }
 }
 return vec4(0.0,0.0,0.0,alpha);
 }
 vec3 ex=vec3(.35,0.0,0.0);
 vec3 n=normalize(vec3(mapCat(p+ex ).x-mapCat(p-ex ).x,mapCat(p+ex.yxz ).x-mapCat(p-ex.yxz ).x,mapCat(p+ex.zyx ).x-mapCat(p-ex.zyx ).x));
 vec3 q=model(p );
 int part=int(hit.y);
 vec3 c;
 if(part==0)c=faceColor(localHead(q ) );
 else if(part==1){
 c=u[21].rgb;
 vec3 b=q-u[7].xyz;
 float spot=length(b.xy/vec2(13.0,19.0));
 if(b.z>10.0)c=mix(c,u[20].rgb,(1.0-smoothstep(.86,1.03,spot))*.72);
 }else if(part==2)c=u[20].rgb;
 else if(part==3)c=u[22].rgb;
 else if(part==4)c=u[23].rgb;
 else if(part==6)c=vec3(0.17,0.70,0.61);
 else if(part==7)c=vec3(1.0,0.69,0.26);
 else {
 vec3 k=boardPoint(q )/max(u[19].w,.01);
 c=vec3(.22,.62,.57);
 vec2 cell=abs(fract((k.xz+vec2(4.5,0.0))/vec2(9.0,11.0))-.5);
 if(k.y< -3.0 && abs(k.x)<44.0){
 if(abs(k.z)<11.0 && max(cell.x,cell.y)<.39)c=vec3(1.0,.96,.87);
 if(abs(k.z-14.0)<2.2 && (abs(k.x)<19.0 || (abs(k.x)>22.0 && cell.x<.39)))c=vec3(.82,.96,.93);
 }
 }
 vec3 light=normalize(vec3(-.55,-.85,.72));
 float diffuse=saturate(.5+.5*dot(n,light));
 float occl=saturate((8.0-mapCat(p+n*8.0 ).x)*.083);
 float edge=pow(1.0-saturate(dot(n,-ray)),3.0);
 float spec=pow(saturate(dot(n,normalize(light-ray))),32.0);
 vec3 lit=c*mix(vec3(.60,.58,.66),vec3(1.07,1.05,1.02),diffuse);
 lit*=1.0-.35*occl;
 lit+=vec3(.14,.16,.20)*edge+.052*spec;
 return vec4(saturate(lit),1.0);
}
void main(){outColor=pico(vec2(gl_FragCoord.x,u[0].y-gl_FragCoord.y));}
`;

#include <metal_stdlib>
using namespace metal;
typedef constant float4* Rig;
vertex float4 petVertex(uint id [[vertex_id]]) {
 return float4(id==1?3.0:-1.0,id==2?3.0:-1.0,0,1);
}
float2 rot(float2 p,float2 r){return float2(p.x*r.x-p.y*r.y,p.x*r.y+p.y*r.x);}
float seg(float3 p,float3 a,float3 b){
 float3 v=b-a;
 return length(p-a-v*saturate(dot(p-a,v)/max(dot(v,v),0.001f)));
}
float ell(float3 p,float3 r){return (length(p/r)-1)*min(r.x,min(r.y,r.z));}
float blend(float a,float b,float k){
 float h=max(k-abs(a-b),0.0f);
 return min(a,b)-h*h*(0.25/k);
}
float box(float3 p,float3 b,float r){
 float3 q=abs(p)-b;
 return length(max(q,0.0f))+min(max(q.x,max(q.y,q.z)),0.0f)-r;
}
float3 model(float3 p,Rig u){
 p.y-=u[0].w;
 p.xy=rot(p.xy,u[1].xy);p.yz=rot(p.yz,u[1].zw);p.xz=rot(p.xz,u[29].xy);
 return p;
}
float3 localHead(float3 p,Rig u){
 p-=u[2].xyz;
 p.xy=rot(p.xy,u[4].xy);
 p.yz=rot(p.yz,u[3].zw);
 p.xz=rot(p.xz,u[3].xy);
 return p;
}
float3 ear(float3 h){
 float3 e=float3(abs(h.x)-26,h.y+29,h.z-1);
 e.x+=e.y*0.25;
 return e;
}
float3 boardPoint(float3 p,Rig u){
 float3 k=p-u[19].xyz;k.yz=rot(k.yz,float2(.895,.446));return k;
}
float2 mapCat(float3 pos,Rig u){
 float3 p=model(pos,u);
 float3 h=localHead(p,u);
 float d=ell(h,float3(41+u[30].x*3-u[30].y*5,32-u[30].y*2,32));
 float3 e=ear(h);
 float hgt=clamp(e.y+0.436*length(e.xz),-12.0f,6.0f);
 float r=9.6+0.40*hgt;
 float de=(length(float3(e.x,e.y-hgt,e.z*1.15))-r)*.84;
 d=blend(d,de,8);
 float2 res=float2(d,0);
 float b=1e4;
 for(int i=5;i<8;i++)b=blend(b,seg(p,u[i].xyz,u[i+1].xyz),1.1);
 b-=u[5].w;
 if(b<res.x)res=float2(b,1);
 if(u[29].z>0.5){
 // Sling at the waist, with a small attachment loop above the back.
 float3 v=p-u[6].xyz;
 float radius=u[6].w;
 float3 axis=normalize(u[5].xyz-u[7].xyz);
 float axial=dot(v,axis);
 float ring=length(float2(length(v-axis*axial)-radius-0.8,axial))-2.55;
 float3 eye=float3(0,-radius-18,-radius*0.45);
 float stem=seg(v,float3(0,-radius*0.90,-radius*0.45),eye+float3(0,5,0))-2.0;
 float3 loop=v-eye;
 float buckle=length(float2(length(loop.xy)-5.2,loop.z))-1.85;
 float rope=min(ring,stem);
 if(rope<res.x)res=float2(rope,6);
 if(buckle<res.x)res=float2(buckle,7);
 }
 for(int j=9;j<=12;j++){
 float3 a=u[j].xyz;
 float3 root=(j<11?u[5].xyz:u[8].xyz);
 root.x+=(j%2==1?-1:1)*(j<11?13:10);
 float leg=seg(p,a,root)-(j<11?7.3:8.1);
 float foot=ell(p-a,float3(10.3,9.4,10.5));
 float limb=blend(leg,foot,3.2)+u[30].y*1.2-u[30].x*0.85;
 if(limb<res.x)res=float2(limb,j<11?2:3);
 }
 if(length(p-u[8].xyz)<res.x+88){
 float tail=1e4;
 float3 prev=u[8].xyz;
 for(int k=13;k<=18;k++){
 float3 q=u[k].xyz;tail=blend(tail,seg(p,prev,q),.42);prev=q;
 }
 if(tail-5.8<res.x)res=float2(tail-5.8,4);
 }
 if(u[19].w>0.04){
 float3 q=boardPoint(p,u);
 float board=box(q,float3(46,2,18)*u[19].w,3*u[19].w);
 if(board<res.x)res=float2(board,5);
 }
 return res;
}
float inside(float d){return 1-smoothstep(-0.52f,0.52f,d);}
float2 line2(float2 p,float2 a,float2 b){
 float2 v=b-a;
 return p-a-v*saturate(dot(p-a,v)/max(dot(v,v),.0001f));
}
float3 faceColor(float3 h,Rig u){
 float3 c=u[20].rgb,ink=u[24].rgb,blush=u[25].rgb;
 float3 e=ear(h);
 if(e.z>0 && h.y < -21){
 float inset=length(float2(e.x,e.y-clamp(e.y,-8.0f,3.0f)))-clamp(4.7+e.y*.38,1.25f,6.0f);
 c=mix(c,blush,inside(inset)*smoothstep(21.0f,26.0f,-h.y));
 }
 if(h.z<1)return c;
 if(u[30].x>0 && h.y< -8){
 float2 q=float2(abs(h.x),h.y);
 float stripe=min(length(line2(q,float2(0,-29),float2(0,-15)))-3.1,length(line2(q,float2(14,-27),float2(10,-17)))-2.35);
 c=mix(c,float3(.95,.64,.36),inside(stripe)*.68);
 }
 float2 p=float2(abs(h.x),h.y);
 float joy=u[26].x,blink=u[26].y,sleep=u[26].z,almond=u[26].w;
 float dark=u[27].x;
 float2 v=(p-float2(16,3))/(1+.22*dark);
 float close=max(joy,blink);
 float wide=mix(5.3f,6.7f,almond);
 float tall=mix(6.3f,4.6f,almond)*(1-.14*dark)*(1-.74*sleep);
 float s=clamp(v.x/wide,-1.0f,1.0f);
 v.y+=s*(almond+1.35*dark)+.2;
 v.y-=mix(2.7f,-3.4f,joy)*(1-s*s)*close;
 float lid=max(1.12f,tall*(1-close));
 float eye=(length(v/float2(wide,lid))-1)*lid;
 float arc=length(float2(max(abs(v.x)-wide+.6,0.0f),v.y))-1.2;
 eye=mix(eye,arc,smoothstep(.62f,.97f,close));
 c=mix(c,ink,inside(eye));
 float glint=length(v-float2(h.x>0?-1.5:1.5,-1.9))-1.42;
 c=mix(c,mix(float3(1),u[20].rgb,dark),inside(glint)*inside(eye)*smoothstep(2.3f,4.2f,lid));
 float cheek=length((p-float2(24,10))/float2(5.5,2.7));
 c=mix(c,blush,(1-smoothstep(.65f,1.15f,cheek))*(1-dark)*.86);
 float nose=(length((p-float2(0,8))/float2(2.5,1.65))-1)*1.7;
 float gap=1.1+1.3*dark;
 float x=min(1.0f,p.x/6);
 float y=10+gap+mix(2.4f*sin(x*3.14159f),4.1f*(1-x*x),joy);
 float mouth=length(float2(max(p.x-6,0.0f),p.y-y))-.95;
 c=mix(c,ink,inside(min(nose,mouth)));
 float tongue=u[27].y;
 if(tongue>.01)c=mix(c,blush,inside(length(p-float2(0,14+gap+2*tongue))-3.7*tongue));
 float whisk=length(line2(p,float2(30,8),float2(39,6)))-.72;
 c=mix(c,u[28].rgb,inside(whisk));
 return c;
}
fragment float4 pico(float4 screen [[position]],constant float4* u [[buffer(0)]]){
 float2 xy=(screen.xy-u[0].xy*.5f)*u[0].z;
 if(any(abs(xy)>float2(165,164)))return 0;
 float3 ray=normalize(float3(xy,-510));
 float3 p=float3(0,0,510)+ray*(-385/ray.z);
 float2 hit;
 bool found=false;
 
 for(int j=0;j<54;j++){
 hit=mapCat(p,u);

 if(hit.x<.13){found=true;break;}
 p+=ray*(hit.x*.91);
 if(p.z < -145)break;
 }
 if(!found){
 // Soft ground contact plus a widening penumbra during flight.
 float air=saturate(.52*u[30].z+u[33].x+.45*u[30].w+.4*abs(sin(3.14159*u[33].y)));
 float ground=59+min(91.f,180*u[33].x)+u[33].w*12;
 float2 local=(xy-float2(0,ground))/float2(45+air*13,9+air*6);
 float alpha=exp(-1.6*dot(local,local))*(.31-.19*air)*(1-u[31].w);
 float2 drift=float2(u[31].x,-u[31].y);
 float speed=length(drift);
 if(speed>.12){
 float2 dir=drift/speed;
 float2 v=float2(-dot(xy,dir),dot(xy,float2(-dir.y,dir.x)));
 for(int j=0;j<4;j++){
 float phase=fract(u[31].z*2.55+j*.37);
 float along=68+phase*70;
 float dy=(j%2==0?1:-1)*(14+float(j)*6);
 float dist=length(float2(max(abs(v.x-along)-13*speed,0.f),v.y-dy));
 float a=(1-smoothstep(.35f,1.7f,dist))*sin(phase*3.14159)*speed*.75;
 if(a>.005)return float4(float3(.83,.92,1)*a,a);
 }
 }
 if(u[32].z<1){
 float2 n=float2(u[32].x,-u[32].y);
 float2 b=xy+n*64;
 for(int j=-1;j<=1;j++){
 float2 dir=rot(-n,float2(cos(j*.65f),sin(j*.65f)));
 float a=1-smoothstep(.5f,2.5f,length(line2(b,dir*(4+u[32].z*13),dir*(17+u[32].z*17))));
 a*=1-u[32].z;
 if(a>.01)return float4(float3(1,.73,.28)*a,a);
 }
 }
 return float4(0,0,0,alpha);
 }
 float3 ex=float3(.35,0,0);
 float3 n=normalize(float3(mapCat(p+ex,u).x-mapCat(p-ex,u).x,mapCat(p+ex.yxz,u).x-mapCat(p-ex.yxz,u).x,mapCat(p+ex.zyx,u).x-mapCat(p-ex.zyx,u).x));
 float3 q=model(p,u);
 int part=int(hit.y);
 float3 c;
 if(part==0)c=faceColor(localHead(q,u),u);
 else if(part==1){
 c=u[21].rgb;
 float3 b=q-u[7].xyz;
 float spot=length(b.xy/float2(13,19));
 if(b.z>10)c=mix(c,u[20].rgb,(1-smoothstep(.86f,1.03f,spot))*.72);
 }else if(part==2)c=u[20].rgb;
 else if(part==3)c=u[22].rgb;
 else if(part==4)c=u[23].rgb;
 else if(part==6)c=float3(0.17,0.70,0.61);
 else if(part==7)c=float3(1.0,0.69,0.26);
 else {
 float3 k=boardPoint(q,u)/max(u[19].w,.01f);
 c=float3(.22,.62,.57);
 float2 cell=abs(fract((k.xz+float2(4.5,0))/float2(9,11))-.5);
 if(k.y< -3 && abs(k.x)<44){
 if(abs(k.z)<11 && max(cell.x,cell.y)<.39)c=float3(1,.96,.87);
 if(abs(k.z-14)<2.2 && (abs(k.x)<19 || (abs(k.x)>22 && cell.x<.39)))c=float3(.82,.96,.93);
 }
 }
 float3 light=normalize(float3(-.55,-.85,.72));
 float diffuse=saturate(.5+.5*dot(n,light));
 float occl=saturate((8-mapCat(p+n*8,u).x)*.083);
 float edge=pow(1-saturate(dot(n,-ray)),3.0f);
 float spec=pow(saturate(dot(n,normalize(light-ray))),32.0f);
 float3 lit=c*mix(float3(.60,.58,.66),float3(1.07,1.05,1.02),diffuse);
 lit*=1-.35*occl;
 lit+=float3(.14,.16,.20)*edge+.052*spec;
 return float4(saturate(lit),1);
}

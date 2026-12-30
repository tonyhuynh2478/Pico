import Cocoa
import MetalKit
import QuartzCore
import ServiceManagement

typealias P = CGPoint
typealias C = NSColor
func color(_ h:Int)->C { C(srgbRed:Double(h>>16)/255,green:Double(h>>8&255)/255,blue:Double(h&255)/255,alpha:1) }
struct Coat {
 let face,body,hind,arm,paw,tail,belly,ink,whiskers,blush:C
 init(base:Int,torso:Int,soft:Int,shadow:Int,light:Int,eyes:Int,whisker:Int,cheek:Int){
 face=color(base);body=color(torso);hind=color(shadow)
 arm=color(base);paw=color(base);tail=color(soft)
 belly=color(light);ink=color(eyes);whiskers=color(whisker);blush=color(cheek)
 }
}
let coats=[
 Coat(base:0xffeac7,torso:0xeac7a0,soft:0xfbe3bd,shadow:0xefd3ae,light:0xfff5df,eyes:0x493438,whisker:0xc39478,cheek:0xff9986),
 Coat(base:0xfffefe,torso:0xd7d8e5,soft:0xf3f3fa,shadow:0xe3e2ef,light:0xffffff,eyes:0x393449,whisker:0xa59db6,cheek:0xf9a5b8),
 Coat(base:0x302e3b,torso:0x191823,soft:0x2b2936,shadow:0x211f2c,light:0x454052,eyes:0xffffff,whisker:0x9690a6,cheek:0xd78790)
]
let mint=color(0x78c5b6)
func cap(_ n:Double)->Double { min(1,max(0,n)) }
func smooth(_ n:Double)->Double {let x=cap(n);return x*x*(3-2*x)}
func count(_ type:CGEventType)->UInt32 { CGEventSource.counterForEventType(.combinedSessionState,eventType:type) }
let prefs=UserDefaults.standard
// Project the cursor onto its departure direction so diagonal passes work too.
struct CursorPass {
 var origin:P?,hold:P?,axis=P.zero
 var nearby=false
 mutating func stay(_ pos:P,_ cursor:P){
 self=CursorPass();hold=pos;origin=cursor;nearby=true
 }
 var lastMotion = -10.0
 var brakeStart = -10.0,brakeDuration=0.0,initialVelocity=P.zero,drive=P.zero
 var braking=false
 mutating func detectReversal(_ cursor:P,_ previous:P,_ center:P,_ velocity:P,_ size:Double,_ t:Double,_ dt:Double,_ frame:CGRect){
 guard hold==nil else{return}
 let dx=cursor.x-previous.x,dy=cursor.y-previous.y
 let step=hypot(dx,dy),speed=hypot(velocity.x,velocity.y)
 let prior=hypot(drive.x,drive.y)
 let reversed=dx*drive.x+dy*drive.y < -0.65*step*prior
 let against=dx*velocity.x+dy*velocity.y < -0.48*step*speed
 let k=1-exp(-dt*16)
 drive.x+=(dx/dt-drive.x)*k;drive.y+=(dy/dt-drive.y)*k
 // Only an actual reversal needs a stop. The tracking spring carries
 // velocity across missing pointer samples and decelerates at the destination.
 guard step>0.25,speed>18,against,(reversed || prior<30) else{return}
 let unit=P(x:dx/step,y:dy/step)
 guard (center.x-previous.x)*unit.x+(center.y-previous.y)*unit.y>0 else{return}
 origin=previous;axis=unit;initialVelocity=velocity
 braking=true;brakeStart=t-dt
 brakeDuration=min(0.39,0.13+speed/4500)
 let coast=brakeDuration/2
 let end=P(x:center.x+velocity.x*coast,y:center.y+velocity.y*coast)
 hold=P(x:max(frame.minX,min(frame.maxX,end.x)),y:max(frame.minY,min(frame.maxY,end.y)))
 initialVelocity=P(x:2*(hold!.x-center.x)/brakeDuration,y:2*(hold!.y-center.y)/brakeDuration)
 }
 func stoppedPose(_ t:Double)->(P,P)?{
 guard let goal=hold else{return nil}
 guard braking else{return (goal,.zero)}
 let remaining=1-cap((t-brakeStart)/brakeDuration)
 let v=P(x:initialVelocity.x*remaining,y:initialVelocity.y*remaining)
 let time=0.5*brakeDuration*remaining
 return (P(x:goal.x-v.x*time,y:goal.y-v.y*time),v)
 }
 mutating func update(_ cursor:P,_ previous:P,_ center:P,_ size:Double,_ t:Double,_ enabled:Bool,_ still:Bool)->Double?{
 guard enabled else{self=CursorPass();return nil}
 let travel=hypot(cursor.x-previous.x,cursor.y-previous.y)
 if hold==nil && still && t-lastMotion>0.2 && origin==nil{origin=previous}
 if travel>0.2{lastMotion=t}
 guard let start=origin else{return nil}
 let x=cursor.x-start.x,y=cursor.y-start.y
 let length=hypot(x,y)
 if hold==nil{
 guard length>2 else{return nil}
 axis=P(x:x/length,y:y/length)
 let ahead=(center.x-start.x)*axis.x+(center.y-start.y)*axis.y
 if ahead<size*0.10{origin=nil;return nil}
 hold=center
 }
 guard let fixed=hold else{return nil}
 if braking && t-brakeStart<brakeDuration+0.045{return nil}
 if nearby{
 guard travel>0 && hypot(cursor.x-fixed.x,cursor.y-fixed.y)>size*1.1 else{return nil}
 nearby=false
 }
 let along=(cursor.x-fixed.x)*axis.x+(cursor.y-fixed.y)*axis.y
 let across=abs(x*axis.y-y*axis.x)
 let cancel=(axis == .zero && hypot(cursor.x-fixed.x,cursor.y-fixed.y)>size*0.48) || x*axis.x+y*axis.y < -3 || across>size*0.72
 if along<size*0.46 && !cancel{return nil}
 origin=nil;hold=nil;braking=false;drive = .zero
 let dx=cursor.x-fixed.x,dy=cursor.y-fixed.y
 return atan2(-dy/0.78,-dx)
 }
}
struct Shake {
 enum Reaction {case normal,watch,fly,jump}
 var direction=P.zero,stroke=0.0,lastFast = -10.0,lastMove = -10.0
 var reversals=[Double]()
 var watching=false,holdUntil=0.0
 mutating func update(_ dx:Double,_ dy:Double,_ dt:Double,_ now:Double)->Reaction{
 let length=hypot(dx,dy)
 if length>0.4{lastMove=now}
 reversals.removeAll{now-$0>0.55}
 if length/dt>720{
 let unit=P(x:dx/length,y:dy/length)
 if now-lastFast>0.19{stroke=0}
 let dot=unit.x*direction.x+unit.y*direction.y
 if dot < -0.62 && stroke>=34{
 reversals.append(now);stroke=0
 }else if dot<0{stroke=0}
 direction=unit;stroke+=length;lastFast=now
 if !watching && reversals.count>=2{watching=true;holdUntil=now+1.44}
 }
 guard watching else{return .normal}
 if now>=holdUntil && now-lastFast>0.28{
 let stopped=now-lastMove>0.15;self=Shake()
 return stopped ? .jump:.fly
 }
 return .watch
 }
}

struct Gait {
 enum Mode { case walk, run, fly }
 var mode=Mode.walk
 var speed=0.0,pace=0.0,lift=0.0,steps=0.0
 mutating func tick(_ dt:Double,_ distance:Double,_ enabled:Bool,_ cruise:Bool){
 let raw=enabled ? min(3600,distance/dt):0
 speed+=(raw-speed)*(1-exp(-dt*(raw>speed ? 15:9)))
 if !enabled{mode = .walk;speed=0}
 else if speed>820 {mode = .fly}
 else if mode == .fly && speed>620 {}
 else if speed>245 {mode = .run}
 else if mode == .walk || speed<175 {mode = .walk}
 else {mode = .run}
 let fly=enabled && (mode == .fly || (cruise && speed<14))
 let running=mode == .run
 let step=enabled && !fly ? smooth((speed-3)/30):0.0
 let k=1-exp(-dt*13)
 lift+=((fly ? 1.0:0.0)-lift)*k
 pace+=((running ? 1.0:0.0)-pace)*k
 steps+=(step-steps)*k
 }
}

final class Cat:NSView {
 var heading3=0.0,desired3=0.0,angularSpeed=0.0,travel=0.0
 var turnStart:Double?,turnFrom=0.0,turnArc=0.0
 var sprawl=0.0
 var hookIdle=0.0,hookSleep=0.0,hookClock=0.0
 var harness=false
 var hoverSit=0.0,hoverYaw=0.0,hoverPitch=0.0
 var pivotBody=0.0,pivotActive=false
 func pivotStep(_ phase:Double,_ body:Double,_ arc:Double){
 pivotActive=phase>0 && phase<1 && abs(arc)>0.12
 pivotPhase=phase;pivotBody=body;turnArc=arc
 pivot=min(1,abs(arc)/1.15)*sin(.pi*phase)
 }
 var glance=0.0,pivot=0.0,pivotPhase=0.0
 func stopTurn(_ dt:Double){
 turnStart=nil
 glance*=exp(-dt*16);pivot*=exp(-dt*16)
 }
 var axisX=0.0,axisY=0.0,lastDrive = -10.0
 var touchdown = -10.0,bumpTime = -10.0,bumpAxis=P.zero
 var shadowLift=0.0,wind=P.zero,keyboardIdle=0.0
 var paceFactor:Double{coat==0 ? 0.82:(coat==2 ? 1.14:1)}
 func steer(_ dt:Double,_ vx:Double,_ vy:Double,_ reset:Bool){
 let k=1-exp(-dt*18*paceFactor)
 axisX+=(vx-axisX)*k;axisY+=(vy-axisY)*k
 let speed=hypot(axisX,axisY)
 if reset {desired3=0;lastDrive = -10;axisX=0;axisY=0}
 else if speed>0.20{
 desired3=atan2(axisX,-axisY*1.35)
 lastDrive=t
 }
 if !reset && speed<=0.20 && t-lastDrive>0.32 && spin==0 {
 if turnStart==nil{
 turnStart=t;turnFrom=heading3
 turnArc=atan2(-sin(turnFrom),cos(turnFrom))
 }
 let elapsed=t-(turnStart ?? t)
 let span=0.32+0.16*abs(turnArc)
 let body=smooth((elapsed-0.15)/span)
 let head=smooth(elapsed/(0.24+0.075*abs(turnArc)))
 let angle=turnFrom+turnArc*body
 angularSpeed=(angle-heading3)/dt
 heading3=angle;desired3=turnFrom+turnArc
 // Keep the neck within its range while the shoulders catch up.
 glance=1.34*tanh(turnArc*(head-body)/1.34)
 pivotStep(cap((elapsed-0.10)/(span+0.05)),body,turnArc)
 travel+=(0.48*pivot-travel)*(1-exp(-dt*9))
 return
 }
 stopTurn(dt)
 let shortest=atan2(sin(desired3-heading3),cos(desired3-heading3))
 let outward=atan2(sin(desired3),cos(desired3))-atan2(sin(heading3),cos(heading3))
 let delta=abs(shortest)>2.35 && abs(outward)<4.05 ? outward:shortest
 let rate=(reset ? 15.0:12.0)*paceFactor
 let desiredSpeed=max(-10.0,min(10.0,delta*rate))
 angularSpeed+=(desiredSpeed-angularSpeed)*(1-exp(-dt*26))
 heading3+=angularSpeed*dt
 let goal=reset ? 0.0:max(smooth((speed-0.08)/1.35),0.55*(1-smooth((t-lastDrive-0.08)/0.8)))
 travel+=(goal-travel)*(1-exp(-dt*(reset ? 11:6)))
 }
 var model:ModelView?
 func refresh(){
 if let view=model{
 view.needsDisplay=true
 }
 needsDisplay=true
 }
 func setup() throws{
 guard let dev=MTLCreateSystemDefaultDevice() else{throw NSError(domain:"Pico",code:1,userInfo:[NSLocalizedDescriptionKey:"Máy không hỗ trợ Metal."])}
 let v=ModelView(frame:bounds,device:dev)
 try v.configure(self)
 v.autoresizingMask=[.width,.height]
 addSubview(v);model=v
 }
 var gait=Gait(),idleWalk=0.0
 var t=0.0,run=0.0,phase=0.0,look=0.0,keys=0.0,nap=0.0,left = -10.0,right = -10.0,jump = -10.0
 var stretch=0.0, momentum=0.0,stretchRate=0.0
 // Each joint follows the preceding joint's direction with its own inertia.
 var flow=[P](repeating:.zero,count:9),rates=[P](repeating:.zero,count:9)
 // Orientation propagates along the tail independently of head rotation.
 var backPhase=1.0,backDistance=0.0
 // Each paw finishes its own reach and curl even when the pointer crosses back.
 struct Swat {
 var start = -10.0,side=0.0,height=0.0,distance=0.0
 func reach(_ now:Double)->Double{
 let age=now-start
 return smooth(age/0.17)*(1-smooth((age-0.17)/0.27))
 }
 }
 var swats=[Swat(),Swat()],lastSwat = -10.0
 func playWithPointer(_ offset:P,_ size:Double){
 guard upright>0.64,t-lastSwat>0.15 else{return}
 let horizontal=offset.x/size
 guard abs(horizontal)>0.055 || abs(offset.y)>size*0.1 else{return}
 let side=horizontal<0 ? -1.0:1.0
 // A rear view reverses screen left and right.
 let index=side*cos(heading3)>0 ? 1:0
 guard t-swats[index].start>0.46 else{return}
 let height=cap((offset.y/size+0.05)*1.9)
 swats[index]=Swat(start:t,side:side,height:height,distance:cap(abs(horizontal)*2.4))
 lastSwat=t
 }
 var upright=0.0,landDip=0.0
 var retreat=0.0,weightShift=0.0,pawLift=0.0
 var watch=0.0,watchYaw=0.0,watchPitch=0.0,watchPaw=9
 var crouch=0.0,extensionAir=0.0,brace=0.0,impact=0.0
 var bow=0.0,spin=0.0,chew=0.0,gallop=0.0
 var tail=[Double](repeating:0,count:12),tailSpeed=[Double](repeating:0,count:12)
 func bend(_ dt:Double,_ vx:Double,_ vy:Double){
 let steps=max(1,Int(ceil(dt*240)))
 let h=dt/Double(steps)
 let speed=hypot(vx,vy)
 let drive=P(x:-vx/hypot(speed,0.85),y:vy/hypot(speed,0.85))
 let pace=tanh(speed/3.2)
 for _ in 0..<steps{
 momentum+=(pace-momentum)*(1-exp(-h*4))
 let goal=pace+0.68*(pace-momentum)
 stretchRate+=(190*(goal-stretch)-18*stretchRate)*h
 stretch+=stretchRate*h
 for i in flow.indices{
 let target=i==0 ? drive : flow[i-1]
 let w=42-Double(i)*2.7
 let damp=1.54*w
 rates[i].x+=((target.x-flow[i].x)*w*w-damp*rates[i].x)*h
 rates[i].y+=((target.y-flow[i].y)*w*w-damp*rates[i].y)*h
 flow[i].x+=rates[i].x*h
 flow[i].y+=rates[i].y*h
 }
 let flight=(1-keys)*(1-nap)*(1-hoverSit)*(1-grounded)
 let bias=flight*flow[6].x+0.92*(1-momentum*flight)
 let heading=atan2(flow[6].y*0.4*flight-0.46,bias)+0.26
 for i in tail.indices{
 let u=Double(i)/11
 let goal=i==0 ? heading : tail[i-1]
 let w=47-15*u
 let torque=(goal-tail[i])*w*w-1.48*w*tailSpeed[i]
 tailSpeed[i]+=h*torque
 tail[i]+=h*tailSpeed[i]
 }
 }
 }
 var depth=0.0
 var homeScale=1.0
 var projection:Double {homeScale/(1-0.24*depth)}
 var coat=0
 var launchPhase:Double?,arrivalPhase:Double?,flightStride:Double?
 var foreContact=0.0,launchReach=0.0,pushPhase=0.18
 func blendFlight(_ dt:Double,_ old:Gait,_ enabled:Bool,_ wantsAir:Bool){
 flightStride=nil;foreContact=0;launchReach=0
 guard enabled else{launchPhase=nil;arrivalPhase=nil;return}
 if launchPhase==nil && arrivalPhase==nil{
 if wantsAir && old.pace>0.55 && old.steps>0.6 && old.lift<0.12{
 let q=stride/(2*Double.pi)
 let p=q-floor(q)
 launchPhase=p>0.40 ? p-1:p;pushPhase=p>0.40 ? 0.18:max(p,0.18)
 }else if !wantsAir && old.lift>0.6 && gait.mode == .run{
 arrivalPhase=0.23
 }
 }
 if let phase=launchPhase{
 if !wantsAir && phase<0.17{launchPhase=nil;return}
 let p=phase+dt*(phase<0 ? 3.9:3.05)
 let air=smooth((p-pushPhase)/0.34)
 flightStride=2*Double.pi*min(max(0.39,pushPhase),p)
 gait.lift=air;gait.steps=1-air;gait.pace=old.pace+(1-old.pace)*(1-exp(-dt*16))
 launchReach=sin(.pi*air)
 launchPhase=air<1 ? p:nil
 }else if let phase=arrivalPhase{
 if wantsAir && phase<0.46{arrivalPhase=nil;return}
 let p=phase+dt*2.35
 let land=smooth((p-0.23)/0.31)
 gait.lift=(1-land)*min(1,old.lift/max(0.001,1-smooth((phase-0.23)/0.31)))
 gait.steps=land;gait.pace=1
 flightStride=2*Double.pi*p
 foreContact=smooth((p-0.25)/0.25)*(1-smooth((p-0.59)/0.17))
 arrivalPhase=p<0.76 ? p:nil
 }
 }
 var groundBlend=0.0,stepSide=0.0,stepForward=0.0,stepYaw=0.0
 func groundStride(_ dt:Double,_ dx:Double,_ dy:Double,_ yaw:Double,_ previous:Double,_ enabled:Bool){
 let k=1-exp(-dt*24)
 groundBlend+=((enabled ? 1.0:0.0)-groundBlend)*k
 guard enabled else{stepSide*=1-k;stepForward*=1-k;stepYaw*=1-k;return}
 // Integrate the path of the shoulders and hips in local ground coordinates.
 let a=heading3-yaw*0.5
 let lateral=dx*cos(a)+dy*sin(a)
 let forward=dx*sin(a)-dy*cos(a)
 let path=hypot(hypot(lateral,forward),28*yaw)
 let speed=path/dt
 let walkingHz=min(5.6,speed/55)
 // A gallop covers distance by lengthening the bound, not by spinning the legs.
 let gallopHz=min(speed/92,(2.25+0.95*smooth((speed-320)/850))*paceFactor)
 let hz=walkingHz+(gallopHz-walkingHz)*smooth(gait.pace)
 stride=previous+dt*hz*2*Double.pi
 let span=0.5*(0.59-0.18*gait.pace)/max(1.1,hz)/dt
 let gain=min(span,(15+9*gait.pace)/max(0.01,path))
 stepSide+=(lateral*gain-stepSide)*k
 stepForward+=(forward*gain-stepForward)*k
 stepYaw+=(yaw*gain-stepYaw)*k
 }
 var grounded=0.0,groom=0.0,walk=0.0,stride=0.0,lick=0.0,pawSide=1.0
 func rest(_ dt:Double,_ idle:Double,_ moving:Double,_ stroll:Double,_ wash:Double){
 func ramp(_ a:Double,_ b:Double)->Double{smooth((idle-a)/0.42)*smooth((b-idle)/0.42)}
 let stand=ramp(2.2,31)

 if wash>0{pawSide=idle<10 ? 1:-1}
 let k=1-exp(-dt*13)
 grounded+=(stand-grounded)*k
 groom+=(wash-groom)*k
 lick=groom*pow(0.5-0.5*cos(t*10.5),2)
 idleWalk+=(stroll*smooth(moving/0.24)-idleWalk)*k
 walk=max(idleWalk,gait.steps)
 grounded=max(grounded,1-gait.lift)
 let cadence=5.0+min(9,gait.speed*0.038)+gait.pace*(4+min(8,gait.speed*0.01))
 stride+=dt*(idleWalk>gait.steps ? min(13,moving*18):cadence)

 }
 var hang=0.0,sway=0.0,carryHeading=0.0,tailSwing=0.0,tailVelocity=0.0
 var grab:((P)->Void)?
 override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
 override func mouseDown(with event:NSEvent){grab?(window?.convertPoint(toScreen:event.locationInWindow) ?? NSEvent.mouseLocation)}
 override func mouseDragged(with event:NSEvent){}
 override func mouseUp(with event:NSEvent){}
 override func resetCursorRects(){addCursorRect(bounds,cursor:hang>0.1 ? .closedHand:.openHand)}
 var sit=0.0,nod=0.0,nodRate=0.0,heartTime = -10.0
 func pat(_ dt:Double,_ sitting:Bool,_ tap:Bool){
 sit+=((sitting ? 1.0:0.0)-sit)*(1-exp(-dt*(sitting ? 16:7)))
 if tap{
 nodRate=min(390,max(0,nodRate)+320)
 if t-heartTime>0.54{heartTime=t}
 }
 let steps=Int(ceil(dt*180))
 let h=dt/Double(steps)
 for _ in 0..<steps{
 nodRate-=h*(540*nod+28*nodRate)
 nod+=h*nodRate
 }
 }
 var joy=0.0,drowsy=0.0,almond=0.0
 func express(_ dt:Double,_ approaching:Bool,_ idle:Double){
 let happy=sit>0.15 || t-heartTime<0.56
 let focused=approaching || gait.mode == .run
 let shape=focused || keyboardIdle>3 ? 1.0:(coat==2 ? 0.36:0.0)
 almond+=((happy ? 0:shape)-almond)*(1-exp(-dt*19))
 let sleepy=(idle>(coat==0 ? 4:6) || keyboardIdle>7) && !happy && walk<0.1 && groom<0.1
 joy+=((happy ? 1.0:0.0)-joy)*(1-exp(-dt*10))
 drowsy+=((sleepy ? 1.0:0.0)-drowsy)*(1-exp(-dt*(sleepy ? 3.4:12)))
 }
 var bank=0.0,drift=0.0,climb=0.0
 override var isFlipped:Bool {true}
 override var isOpaque:Bool {false}
 override func draw(_ rect:NSRect){
 guard let g=NSGraphicsContext.current?.cgContext else{return}
 g.clear(bounds);g.saveGState();defer{g.restoreGState()}
 let scale=bounds.width/382*projection
 g.translateBy(x:bounds.midX-90*scale,y:bounds.midY-81*scale)
 g.scaleBy(x:scale,y:scale);g.setLineJoin(.round);g.setLineCap(.round)
 let ink=coats[coat].ink
 func pt(_ x:Double,_ y:Double)->P{P(x:x,y:y)}
 let age=cap((t-heartTime)/0.82)
 if age<1 {
 g.saveGState()
 g.setAlpha(1-smooth((age-0.42)/0.58))
 g.translateBy(x:116+5*sin(age*4),y:34-31*age)
 let size=0.35+0.65*smooth(age/0.2)
 g.scaleBy(x:size,y:size)
 let heart=CGMutablePath()
 heart.move(to:pt(0,7))
 for sign in [-1.0,1.0]{
 if sign>0{heart.move(to:pt(0,7))}
 heart.addCurve(to:pt(0,-4),control1:pt(sign*17,-4),control2:pt(sign*5,-12))
 heart.closeSubpath()
 }
 g.addPath(heart);g.setFillColor(color(0xf58092).cgColor);g.fillPath()
 g.restoreGState()
 }
 if nap>0.05{
 let attributes:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:16,weight:.bold),.foregroundColor:ink.withAlphaComponent(nap)]
 ("z Z" as NSString).draw(at:pt(121,33+sin(t*2.5)*3),withAttributes:attributes)
 }
 }
}
struct FoodLimit {
 private var times=[Double]()
 mutating func accept(_ now:Double,_ outstanding:Int)->Bool{
 times.removeAll{now-$0>=1}
 guard outstanding<3,times.count<3 else{return false}
 times.append(now)
 return true
 }
}
struct Treats {
 var bag=[Int](),last = -1
 mutating func next()->Int{
 if bag.isEmpty{
 bag=[0,1,2].shuffled()
 if bag.last==last{bag.swapAt(0,2)}
 }
 last=bag.removeLast()
 return last
 }
}
final class OverlayPanel:NSPanel {
 override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect{frameRect}
}
final class DragTargets:NSView {
 enum Target {case home,hook}
 var spread=1.0 {didSet{if oldValue != spread{needsDisplay=true}}}
 var active:Target? {didSet{if oldValue != active{needsDisplay=true}}}
 var pinned=false {didSet{if oldValue != pinned{needsDisplay=true}}}
 override var isFlipped:Bool{true}
 override func draw(_ rect:NSRect){
 guard let g=NSGraphicsContext.current?.cgContext else{return}
 g.clear(bounds)
 g.translateBy(x:46.5*(1-spread),y:23.1*(1-spread))
 g.scaleBy(x:spread,y:spread)
 g.scaleBy(x:0.55,y:0.55);g.setLineCap(.round);g.setLineJoin(.round)
 func stroke(_ path:CGPath,_ ink:Int,_ width:Double){
 g.addPath(path);g.setStrokeColor(color(ink).cgColor);g.setLineWidth(width);g.strokePath()
 }
 func hook(_ x:Double,_ y:Double,_ ink:Int){
 let path=CGMutablePath()
 path.move(to:P(x:x,y:y-16));path.addLine(to:P(x:x,y:y+5))
 path.addCurve(to:P(x:x-18,y:y+4),control1:P(x:x,y:y+19),control2:P(x:x-18,y:y+19))
 stroke(path,ink,4)
 g.setFillColor(color(ink).cgColor);g.fillEllipse(in:CGRect(x:x-4,y:y-18,width:8,height:8))
 }
 if pinned{
 g.setShadow(offset:.zero,blur:3,color:NSColor.black.cgColor)
 g.translateBy(x:123,y:49);g.scaleBy(x:0.65,y:0.65);g.translateBy(x:-123,y:-49)
 hook(132,36,0xffd28e);return
 }
 for target in [Target.home,.hook]{
 let x=target == .home ? 44.0:124.0
 let hot=active==target
 g.saveGState();g.translateBy(x:x,y:42)
 if hot{g.scaleBy(x:1.12,y:1.12)}
 let circle=CGRect(x:-30,y:-30,width:60,height:60)
 g.setShadow(offset:CGSize(width:0,height:2),blur:7,color:NSColor.black.withAlphaComponent(0.34).cgColor)
 g.setFillColor(color(hot ? 0xa4e4c8:0x292934).cgColor);g.fillEllipse(in:circle)
 g.setShadow(offset:.zero,blur:0,color:nil)
 g.setStrokeColor(NSColor.white.withAlphaComponent(0.45).cgColor);g.setLineWidth(1);g.strokeEllipse(in:circle)
 if target == .home{
 g.setFillColor(color(0xf2c593).cgColor);g.fill(CGRect(x:-15,y:-5,width:30,height:20))
 let roof=CGMutablePath();roof.move(to:P(x:-18,y:-4));roof.addLine(to:P(x:0,y:-16));roof.addLine(to:P(x:18,y:-4))
 g.addPath(roof);g.setFillColor(color(0xf2c593).cgColor);g.fillPath();stroke(roof,0xe48966,5)
 g.setFillColor(color(0x68493f).cgColor);g.addPath(CGPath(roundedRect:CGRect(x:-9,y:-3,width:18,height:20),cornerWidth:8,cornerHeight:8,transform:nil));g.fillPath()
 let base=CGMutablePath();base.move(to:P(x:-17,y:15));base.addLine(to:P(x:17,y:15));stroke(base,0xe48966,4)
 }else{hook(8,1,hot ? 0x293735:0xffd28e)}
 g.restoreGState()
 }
 }
}
final class ClickRing:NSView {
 var phase=0.0 {didSet{needsDisplay=true}}
 override func draw(_ dirtyRect:NSRect){
 guard let g=NSGraphicsContext.current?.cgContext else{return}
 g.clear(bounds)
 let radius=5+16*(1-pow(1-phase,3))
 let ring=bounds.insetBy(dx:24-radius,dy:24-radius)
 g.setAlpha(1-smooth((phase-0.14)/0.86))
 g.setStrokeColor(NSColor.black.withAlphaComponent(0.42).cgColor)
 g.setLineWidth(3.5);g.strokeEllipse(in:ring)
 g.setStrokeColor(color(0x84f5de).cgColor)
 g.setLineWidth(2);g.strokeEllipse(in:ring)
 g.setFillColor(NSColor.white.cgColor)
 g.fillEllipse(in:bounds.insetBy(dx:22,dy:22))
 }
}
final class Snack:NSView {
 var kind=0
 var portion=1.0 {didSet{needsDisplay=true}}
 override func draw(_ dirtyRect:NSRect){
 guard let g=NSGraphicsContext.current?.cgContext else{return}
 g.clear(bounds);g.saveGState();defer{g.restoreGState()}
 g.translateBy(x:18*(1-portion),y:16*(1-portion));g.scaleBy(x:portion,y:portion)
 if kind==1{
 g.setFillColor(color(0xf4b56d).cgColor);g.fillEllipse(in:NSMakeRect(6,4,24,24))
 g.setFillColor(color(0x995435).cgColor)
 for (x,y) in [(12,15),(17,22),(19,12),(24,18),(13,9)]{
 g.fillEllipse(in:NSMakeRect(CGFloat(x),CGFloat(y),3.6,3.6))
 }
 return
 }
 if kind==2{
 g.setFillColor(color(0xd375ac).cgColor)
 for sign in [-1.0,1.0]{
 g.move(to:P(x:18+sign*6,y:16));g.addLine(to:P(x:18+sign*16,y:23));g.addLine(to:P(x:18+sign*16,y:9));g.closePath();g.fillPath()
 }
 g.setFillColor(color(0xff91b3).cgColor);g.fillEllipse(in:NSMakeRect(8,6,20,20))
 g.setStrokeColor(color(0xfff0ca).cgColor);g.setLineWidth(3)
 g.move(to:P(x:13,y:10));g.addLine(to:P(x:18,y:24))
 g.move(to:P(x:19,y:8));g.addLine(to:P(x:24,y:21));g.strokePath()
 return
 }
 g.setFillColor(color(0xef9363).cgColor)
 g.move(to:P(x:14,y:16));g.addLine(to:P(x:4,y:22));g.addLine(to:P(x:4,y:10));g.closePath();g.fillPath()
 g.setFillColor(color(0xffac76).cgColor)
 g.fillEllipse(in:NSMakeRect(10,9,22,14))
 g.setFillColor(color(0xffe5bc).cgColor)
 g.fillEllipse(in:NSMakeRect(16,10,12,4))
 g.setFillColor(color(0x553738).cgColor)
 g.fillEllipse(in:NSMakeRect(25,16,3,3))
 }
}
struct Interactions {
 var lastClick = -10.0,lastWheel = -10.0
 var patUntil = -10.0
 var pending:P?
 mutating func snack(at t:Double,point:P,clicks:UInt32,interval:Double)->P?{
 if clicks>0{
 let repeatClick=clicks>1 || t-lastClick<=interval || t<patUntil
 pending=repeatClick ? nil:point
 if repeatClick{patUntil=t+max(0.85,interval)}
 lastClick=t
 }
 if t-lastClick>interval,let p=pending{pending=nil;return p}
 return nil
 }
 var rotation=0.0,rate=0.0,direction=1.0
 mutating func spin(_ dt:Double,_ now:Double,_ delta:Double,_ enabled:Bool)->Double{
 if enabled && delta != 0 {
 lastWheel=now
 direction=delta>0 ? 1 : -1
 }
 let active=enabled && now-lastWheel<0.115
 guard active || rotation != 0 else{return 0}
 rate+=(direction*(active ? 2.65:2.15)-rate)*(1-exp(-dt*24))
 let next=rotation+dt*rate
 if !active && (abs(next)>=1 || next*rotation<=0) {
 rotation=0;rate=0
 }else{rotation=next.truncatingRemainder(dividingBy:1)}
 return rotation
 }
}
final class House:NSView {
 var occupant:NSImage?
 var door=0.0,entrance=1.0
 var petName=prefs.string(forKey:"petName") ?? "Pico" {didSet{needsDisplay=true}}
 var ready=false {didSet{if ready != oldValue{needsDisplay=true}}}
 override var isFlipped:Bool{true}
 override func draw(_ rect:NSRect){
 guard let g=NSGraphicsContext.current?.cgContext else{return}
 g.clear(bounds);g.saveGState();defer{g.restoreGState()}
 g.scaleBy(x:bounds.width/170,y:bounds.height/170)
 func box(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ r:Double,_ c:Int){
 g.setFillColor(color(c).cgColor)
 g.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil));g.fillPath()
 }
 box(11,44,148,119,14,ready ? 0xa4e4c8:0xf2c593)
 box(24,48,122,110,45,ready ? 0x437766:0x74554e)
 // Recessed double doors rotate into the sides of the back opening.
 if door>0{
 g.saveGState()
 g.setAlpha(min(1,door*5))
 box(41,56,88,82,11,0x503f42)
 box(46,60,78,77,8,0xffedbd)
 let width=39*cos(door*Double.pi*0.49)
 let drop=8*sin(door*Double.pi*0.5)
 for sign in [-1.0,1.0]{
 let hinge=85+39*sign,edge=hinge-width*sign
 g.setFillColor(color(0xb97853).cgColor)
 g.move(to:P(x:hinge,y:60));g.addLine(to:P(x:edge,y:60+drop))
 g.addLine(to:P(x:edge,y:137-drop));g.addLine(to:P(x:hinge,y:137));g.closePath();g.fillPath()
 if width>10{box(edge+sign*width*0.23-3,97,6,6,3,0xffdaa0)}
 }
 g.restoreGState()
 }
 box(20,136,130,23,11,0x83cbbc)
 box(8,151,154,14,7,ready ? 0x60b69b:0xc47b5d)
 g.setLineWidth(16);g.setLineJoin(.round);g.setLineCap(.round)
 g.setStrokeColor(color(ready ? 0x64d8af:0xe48966).cgColor)
 g.move(to:P(x:9,y:55));g.addLine(to:P(x:85,y:12));g.addLine(to:P(x:161,y:55));g.strokePath()
 let advance=smooth(entrance)
 let span=126+192*advance
 let bob=sin(entrance*4*Double.pi)*5*sin(.pi*entrance)
 let centerY=96-10*advance+bob
 occupant?.draw(in:NSMakeRect(85-span/2,centerY-span/2,span,span),from:.zero,operation:.sourceOver,fraction:smooth(entrance/0.17),respectFlipped:true,hints:nil)
 let text=petName as NSString
 var fontSize=17.0
 let style=NSMutableParagraphStyle()
 style.alignment = .center;style.lineBreakMode = .byTruncatingTail
 func attributes()->[NSAttributedString.Key:Any]{
 [.font:NSFont.systemFont(ofSize:fontSize,weight:.bold),.foregroundColor:color(0x603d33),.paragraphStyle:style]
 }
 while fontSize>11 && text.size(withAttributes:attributes()).width>112{fontSize-=0.5}
 let metrics=text.size(withAttributes:attributes())
 let w=max(64,min(136,metrics.width+24))
 box(85-w/2,20,w,27,10,ready ? 0x458d78:0xb86147)
 box(85-w/2,18,w,26,10,0xffefd3)
 text.draw(in:NSMakeRect(85-w/2+5,31-metrics.height/2,w-10,metrics.height+2),withAttributes:attributes())
 }
}

final class Pet:NSObject, NSApplicationDelegate,NSMenuDelegate {
 let cat=Cat(frame:NSMakeRect(0,0,150,135))
 let panel=OverlayPanel(contentRect:NSMakeRect(0,0,150,135),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
 let item=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
 var display:CADisplayLink!
 var screen:NSScreen!
 var size=prefs.double(forKey:"size"),speed=prefs.integer(forKey:"speed")
 var depthOn = !prefs.bool(forKey:"flatFlight")
 var angle = -0.55,energy=0.0, orbit=prefs.bool(forKey:"orbit")
 var pos=P.zero,vel=P.zero,mouse=P.zero,anchor=P.zero
 var seat=P.zero,wasSitting=false
 var riseAt:Double?,standAtLower=0.0,turnDelay=0.30
 var behindSince:Double?,resumePlay=false,restartAt:Double?
 var lowerAt:Double?,frontSince:Double?,turnHeading=0.0,turnGoal=0.0
 var gaze=P.zero,lastWatchMove=0.0
 var lapStart:P?,lapTime=0.0,lapDuration=0.0,lapHeading=0.0,lapRadius=0.0
 func idlePoint(_ progress:Double)->P{
 guard let start=lapStart else{return pos}
 let h=lapHeading*(1-smooth(progress))
 return P(x:start.x+lapRadius*(cos(h)-cos(lapHeading)),y:start.y+lapRadius*0.76*(sin(h)-sin(lapHeading)))
 }
 var pawDwell=0.0,lastPlayInput = -10.0,liftAtLower=0.0,shiftAtLower=0.0
 var bankStart = -10.0,bankOffset=P.zero
 var plantedSeat:P?,riseTime=0.0,risePose=0.0,departAt = -10.0
 var passage=CursorPass(),passClearance=false
 var shake=Shake(),watchBrake=P.zero,watchOrigin=P.zero,watchPoint=P.zero,watchStart=0.0,watchTravel=0.0
 var pounce=false
 var actions=Interactions(),wheelDelta=0.0
 var lastPointerClick:P?,stowStart:Double?,stowScale=0.0
 var moveAside=prefs.bool(forKey:"moveAsideTyping")
 var nextAccessCheck=0.0
 func syncTypingMonitor(){
 let listen=moveAside && AXIsProcessTrusted()
 if !listen,let monitor=typingMonitor{NSEvent.removeMonitor(monitor);typingMonitor=nil}
 if listen && typingMonitor==nil{
 typingMonitor=NSEvent.addGlobalMonitorForEvents(matching:.keyDown){[weak self] event in self?.handleTyping(event)}
 }
 keyTotal=count(.keyDown)
 }
 func toggleAvoidance(){
 moveAside.toggle()
 prefs.set(moveAside,forKey:"moveAsideTyping")
 if moveAside && !prefs.bool(forKey:"askedTypingAccess"){
 prefs.set(true,forKey:"askedTypingAccess")
 if !AXIsProcessTrusted(){
 let options=[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
 _=AXIsProcessTrustedWithOptions(options)
 }
 }
 syncTypingMonitor()
 if typed>=0{typingSeat=nil;brakePoint=nil;keyboardTurn=nil}
 }
 func typingStop(_ proposed:P,_ frame:CGRect,_ cursor:P)->P{
 guard moveAside else{return proposed}
 // Read geometry only, without asking for accessibility access.
 func focusedBounds()->CGRect?{
 guard AXIsProcessTrusted(),let top=NSScreen.screens.first?.frame.maxY else{return nil}
 let system=AXUIElementCreateSystemWide()
 AXUIElementSetMessagingTimeout(system,0.035)
 var element:CFTypeRef?,origin:CFTypeRef?,extent:CFTypeRef?
 guard AXUIElementCopyAttributeValue(system,kAXFocusedUIElementAttribute as CFString,&element) == .success,let element else{return nil}
 let field=element as! AXUIElement
 AXUIElementSetMessagingTimeout(field,0.035)
 guard AXUIElementCopyAttributeValue(field,kAXPositionAttribute as CFString,&origin) == .success,
 AXUIElementCopyAttributeValue(field,kAXSizeAttribute as CFString,&extent) == .success,
 let origin,let extent,CFGetTypeID(origin)==AXValueGetTypeID(),CFGetTypeID(extent)==AXValueGetTypeID() else{return nil}
 var o=CGPoint.zero,s=CGSize.zero
 guard AXValueGetValue(origin as! AXValue,.cgPoint,&o),AXValueGetValue(extent as! AXValue,.cgSize,&s) else{return nil}
 let box=CGRect(x:o.x,y:top-o.y-s.height,width:s.width,height:s.height)
 return box.intersects(frame) && s.height<frame.height*0.65 ? box:nil
 }
 let safe=frame.insetBy(dx:size*0.45,dy:size*0.47)
 let focus=lastPointerClick.flatMap{frame.contains($0) ? $0:nil} ?? cursor
 let zone=focusedBounds() ?? CGRect(x:focus.x-310,y:focus.y-82,width:620,height:164)
 let avoid=zone.insetBy(dx: -size*0.41,dy: -size*0.5)
 let options=[proposed,P(x:proposed.x,y:avoid.maxY+2),P(x:proposed.x,y:avoid.minY-2),P(x:avoid.minX-2,y:proposed.y),P(x:avoid.maxX+2,y:proposed.y)]
 var best=proposed,score=Double.infinity
 for option in options{
 let p=P(x:min(safe.maxX,max(safe.minX,option.x)),y:min(safe.maxY,max(safe.minY,option.y)))
 let cost=hypot(p.x-proposed.x,p.y-proposed.y)+(avoid.contains(p) ? 10000:0)+(abs(p.y-cursor.y)<size*0.55 && abs(p.x-cursor.x)<220 ? 800:0)
 if cost<score{best=p;score=cost}
 }
 return best
 }
 var pawZone=false,pawArmed=true
 var globalWheel:Any?,localWheel:Any?,typingMonitor:Any?
 var textTicks:UInt32=0
 var keyTotal=count(.keyDown),lastPlain = -10.0,lastShortcut = -10.0
 // Only aggregate event counts and modifier flags, never characters.
 func typingPulse(_ total:UInt32,_ flags:NSEvent.ModifierFlags,_ now:Double){
 let delta=total &- keyTotal;keyTotal=total
 if !flags.intersection([.command,.control,.option,.function]).isEmpty{
 lastShortcut=now;lastPlain = -10;return
 }
 guard delta>0 && delta<24 && now-lastShortcut>0.10 else{return}
 if typed>=0 || delta>=2 || now-lastPlain<0.65{textTicks &+= 1}
 lastPlain=now
 }
 static func textKey(_ key:UInt16,_ flags:NSEvent.ModifierFlags)->Bool{
 guard flags.intersection([.command,.control,.option,.function]).isEmpty else{return false}
 // Printable keyboard positions, space, delete, return and numeric keypad.
 switch key{
 case 0...47,49...51,65,67,69,75,76,78,81...89,91...95:return true
 default:return false
 }
 }
 func editableFocus()->Bool{
 guard AXIsProcessTrusted() else{return false}
 let system=AXUIElementCreateSystemWide()
 AXUIElementSetMessagingTimeout(system,0.025)
 var value:CFTypeRef?
 guard AXUIElementCopyAttributeValue(system,kAXFocusedUIElementAttribute as CFString,&value) == .success,let value,CFGetTypeID(value)==AXUIElementGetTypeID() else{return false}
 let field=value as! AXUIElement
 AXUIElementSetMessagingTimeout(field,0.025)
 func attr(_ key:String)->CFTypeRef?{
 var result:CFTypeRef?
 guard AXUIElementCopyAttributeValue(field,key as CFString,&result) == .success else{return nil}
 return result
 }
 guard let role=attr("AXRole") as? String,attr("AXSubrole") as? String != "AXSecureTextField" else{return false}
 if let editable=attr("AXEditable") as? Bool{return editable}
 var writable:DarwinBoolean=false
 let mutable=AXUIElementIsAttributeSettable(field,kAXValueAttribute as CFString,&writable) == .success && writable.boolValue
 return mutable && (["AXTextArea","AXTextField","AXComboBox","AXSearchField"].contains(role) || attr("AXSelectedTextRange") != nil)
 }
 func handleTyping(_ event:NSEvent){
 guard !paused,!housed,!pinned,!carrying,!goingHome,!leavingHome,toss==nil,Self.textKey(event.keyCode,event.modifierFlags),editableFocus() else{return}
 textTicks &+= 1
 }
 func receiveInput(_ event:NSEvent){
 if event.type == .scrollWheel {receiveWheel(event);return}
 guard !paused,!carrying,!housed,toss==nil else{return}
 let point=event.window?.convertPoint(toScreen:event.locationInWindow) ?? event.locationInWindow
 lastPointerClick=point
 if event.window === panel{
 _=actions.snack(at:CACurrentMediaTime(),point:point,clicks:1,interval:NSEvent.doubleClickInterval)
 actions.pending=nil
 }else if !goingHome && !leavingHome && !pinned{
 enqueue(point)
 }
 }
 func receiveWheel(_ event:NSEvent){
 let dy=event.scrollingDeltaY
 guard !paused,!housed,!pinned,!goingHome,!carrying,toss==nil,dy != 0,abs(dy)>=abs(event.scrollingDeltaX) else{return}
 wheelDelta=dy
 }
 let house=House(frame:NSMakeRect(0,0,160,160))
 var housed=prefs.bool(forKey:"housed"),carrying=false,press:P?,homeSince=0.0
 var swingRate=0.0,releaseTime = -10.0
 var leavingHome=false,exitStart=0.0,exitOrigin=P.zero,exitGoal=P.zero,exitSpan=0.0
 var hookActivity=0.0,hookPointer=P.zero
 var hookedAt=0.0,hookHeading=0.0,hookTurn=0.0
 var hookAnchor:P?
 var pinned:Bool{hookAnchor != nil}
 let targets=DragTargets(frame:NSMakeRect(0,0,93,49))
 var targetRest:P?,targetSince=0.0,targetOrigin=P.zero
 var targetProgress=0.0,targetClock=0.0,closingTargets=false
 var nextOrigin:P?,burstPoint=P.zero
 lazy var targetPanel:OverlayPanel={
 let w=OverlayPanel(contentRect:targets.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
 w.isOpaque=false;w.backgroundColor = .clear;w.hasShadow=false;w.ignoresMouseEvents=true
 w.level = .statusBar;w.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
 w.contentView=targets;return w
 }()
 func openTargets(_ origin:P,_ grip:P){
 targetOrigin=origin;burstPoint=grip
 targets.pinned=false;targets.active=nil;nextOrigin=nil
 targetProgress=0;targetClock=cat.t;closingTargets=false
 targetPanel.level=panel.level
 targetPanel.alphaValue=0
 targetPanel.order(.below,relativeTo:panel.windowNumber)
 }
 func animateTargets(_ t:Double){
 let dt=min(0.05,max(0,t-targetClock));targetClock=t
 if closingTargets{
 targetProgress=max(0,targetProgress-dt/0.15)
 if targetProgress==0{
 closingTargets=false
 if let next=nextOrigin,carrying{openTargets(next,pos)}
 else if pinned{
 targetPanel.setFrameOrigin(targetOrigin)
 targetPanel.level = .statusBar
 targets.pinned=true;targets.spread=1;targetPanel.alphaValue=1
 targetPanel.orderFrontRegardless();return
 }else{targetPanel.orderOut(nil);return}
 }
 }else if carrying{targetProgress=min(1,targetProgress+dt/0.21)}
 else{return}
 let p=targetProgress
 let spread=smooth(p)+0.08*pow(sin(.pi*p),2)
 targets.spread=max(0.01,spread)
 let source=closingTargets ? (housed ? burstPoint:pos):burstPoint
 let x=source.x-46.5,y=source.y-25.9
 let point=P(x:x+(targetOrigin.x-x)*spread,y:y+(targetOrigin.y-y)*spread)
 if targetPanel.frame.origin != point{targetPanel.setFrameOrigin(point)}
 targetPanel.alphaValue=smooth(p/0.52)
 }
 func showTargets(_ m:P){
 let f=(NSScreen.screens.first{$0.frame.contains(m)} ?? screen).visibleFrame
 let gap=26+size*0.12
 let side=m.y+gap+25>f.maxY ? -1.0:1.0
 let x=min(f.maxX-93,max(f.minX,m.x-46.5))
 let y=min(f.maxY-49,max(f.minY,m.y+side*gap-26))
 let origin=P(x:round(x),y:round(y))
 if targetRest==nil{openTargets(origin,pos)}
 if targetRest.map({hypot(m.x-$0.x,m.y-$0.y)>2}) ?? true{
 targetRest=m;targetSince=cat.t
 }
 let dx=m.x-targetOrigin.x,dy=m.y-targetOrigin.y-25.9
 targets.active=closingTargets || targetProgress<0.72 ? nil:(hypot(dx-24.2,dy)<=20 ? .home:(hypot(dx-68.2,dy)<=20 ? .hook:nil))
 // Keep the drop zones fixed throughout a drag, including a pause over a button.
 if !closingTargets && targets.active==nil && cat.t-targetSince>=0.16 && hypot(origin.x-targetOrigin.x,origin.y-targetOrigin.y)>9{
 nextOrigin=origin;closingTargets=true
 }
 animateTargets(cat.t)
 }
 func hideTargets(){
 nextOrigin=nil;targets.active=nil;hookAnchor=nil;cat.harness=false;targetRest=nil
 if paused || targets.pinned || targetProgress==0{
 targetPanel.orderOut(nil);closingTargets=false;targetProgress=0
 }else if targetPanel.isVisible{
 closingTargets=true;burstPoint=pos
 }
 targets.pinned=false
 }
 var goingHome=false,dockPoint:P?,lastTile = -10.0
 var homeStart=0.0,homeOrigin=P.zero,homeGoal=P.zero,homeDuration=0.0
 var dragSpeed=P.zero
 struct Toss{
 let start:Double,duration:Double
 var points=[P](),hits=[(time:Double,normal:P)]()
 init(_ time:Double,_ point:P,_ swipe:P,_ bounds:CGRect){
 start=time
 let speed=hypot(swipe.x,swipe.y)
 let power=1-exp(-max(0,speed-260)/1500)
 let gain=(390+1940*power)/max(1,speed)
 duration=0.32+0.42*power
 // Integrate the throw once at a fixed rate, including impacts between display frames.
 let steps=Int(ceil(duration*240)),dt=duration/Double(steps)
 let gravity=1400.0
 var v=P(x:swipe.x*gain,y:swipe.y*gain+gravity*duration*0.5)
 var pos=P(x:min(bounds.maxX,max(bounds.minX,point.x)),y:min(bounds.maxY,max(bounds.minY,point.y)))
 points.append(pos)
 func reflect(_ x:inout CGFloat,_ speed:inout CGFloat,_ low:CGFloat,_ high:CGFloat)->CGFloat{
 guard x<low || x>high else{return 0}
 let wall=x<low ? low:high
 let normal=x<low ? 1.0 : -1.0
 x=wall+(wall-x)*0.62
 let impact=abs(speed)
 speed=normal*impact*0.62
 return impact>100 ? normal:0
 }
 for i in 1...steps{
 let age=dt*(Double(i)-0.5)
 pos.x+=v.x*dt;pos.y+=(v.y-gravity*dt*0.5)*dt
 v.y-=gravity*dt
 let nx=reflect(&pos.x,&v.x,bounds.minX,bounds.maxX)
 let ny=reflect(&pos.y,&v.y,bounds.minY,bounds.maxY)
 if nx != 0 || ny != 0{hits.append((age,P(x:nx,y:ny)))}
 let drag=exp(-0.86*dt/duration)
 v.x*=drag;v.y*=drag
 points.append(pos)
 }
 }
 func sample(_ time:Double)->P{
 let index=cap(time/duration)*Double(points.count-1)
 let i=min(Int(index),points.count-2),q=index-Double(i)
 let a=points[i],b=points[i+1]
 return P(x:a.x+(b.x-a.x)*q,y:a.y+(b.y-a.y)*q)
 }
 }
 var toss:Toss?
 func tossTick(_ shot:Toss,_ dt:Double,_ t:Double,_ m:P){
 let age=t-shot.start,land=age-shot.duration
 let q=cap(age/shot.duration)
 let before=pos
 pos=shot.sample(age)
 if let hit=shot.hits.last(where:{$0.time<=age && $0.time>age-dt-0.000001}){
 cat.bumpTime=shot.start+hit.time;cat.bumpAxis=hit.normal
 }
 let vx=(pos.x-before.x)/dt,vy=(pos.y-before.y)/dt
 cat.hang*=exp(-dt*16);cat.sway*=exp(-dt*10)
 cat.grounded=1-smooth(age/0.1)*(1-smooth((land+0.12)/0.12))
 cat.shadowLift=0.8*4*q*(1-q)
 cat.phase+=dt*4
 cat.walk=0;cat.gait=Gait();cat.groundBlend=0
 cat.extensionAir=sin(.pi*q);cat.brace=smooth((q-0.65)/0.35)*(1-smooth(land/0.16))
 cat.impact=smooth((land+0.04)/0.095)*(1-smooth((land-0.06)/0.18))
 cat.sprawl=smooth((land+0.03)/0.105)*(1-smooth((land-0.40)/0.54))
 cat.crouch=0
 let shake=smooth((land-0.88)/0.18)*(1-smooth((land-1.28)/0.32))
 cat.glance=0.62*shake*sin((land-0.88)*24)
 cat.hoverPitch = -0.16*cat.sprawl
 cat.hoverYaw=0
 cat.drowsy=0.92*smooth(land/0.09)*(1-smooth((land-0.68)/0.46))
 if land<0{cat.steer(dt,vx/size,vy/size,false)}
 else{cat.angularSpeed*=exp(-dt*14);cat.travel*=exp(-dt*9);cat.lastDrive=t}
 cat.bend(dt,vx/size,vy/size)
 mouse=m;activity=t;vel = .zero;wheelDelta=0
 panel.setFrameOrigin(P(x:pos.x-panel.frame.width/2,y:pos.y-panel.frame.height/2));cat.refresh()
 if land>=1.62{
 cat.sprawl=0;toss=nil;cat.glance=0;cat.shadowLift=0
 releaseTime=t
 if hypot(m.x-pos.x,m.y-pos.y)>size*1.1{
 glideStart=t;glideOrigin=pos;glideDuration=min(2,0.42+hypot(m.x-pos.x,m.y-pos.y)/1300)
 }else{passage.stay(pos,m)}
 }
 }
 var releasedAt:Double?,releaseOrigin=P.zero,releaseHeight=0.0
 func applicationDockMenu(_ sender:NSApplication)->NSMenu?{
 let menu=NSMenu();menuNeedsUpdate(menu);return menu
 }
 func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{
 if cat.t>0.45{
 let point=NSEvent.mouseLocation
 let onDock=NSScreen.screens.contains{$0.frame.contains(point) && !$0.visibleFrame.contains(point)}
 toggleHome(onDock ? point:nil)
 }
 return false
 }
 // Use the Dock item's own frame when Accessibility was already enabled.
 func dockCenter()->P?{
 guard AXIsProcessTrusted(),let dock=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").first,let top=NSScreen.screens.first?.frame.maxY else{return nil}
 let root=AXUIElementCreateApplication(dock.processIdentifier)
 AXUIElementSetMessagingTimeout(root,0.06)
 func attr(_ element:AXUIElement,_ key:String)->CFTypeRef?{
 var value:CFTypeRef?
 guard AXUIElementCopyAttributeValue(element,key as CFString,&value) == .success else{return nil}
 return value
 }
 guard let lists=attr(root,"AXChildren") as? [AXUIElement] else{return nil}
 for list in lists{
 guard let icons=attr(list,"AXChildren") as? [AXUIElement] else{continue}
 for icon in icons where (attr(icon,"AXTitle") as? String)=="Pico"{
 guard let o=attr(icon,"AXPosition"),let e=attr(icon,"AXSize"),CFGetTypeID(o)==AXValueGetTypeID(),CFGetTypeID(e)==AXValueGetTypeID() else{continue}
 var p=P.zero,sz=CGSize.zero
 if AXValueGetValue(o as! AXValue,.cgPoint,&p),AXValueGetValue(e as! AXValue,.cgSize,&sz){return P(x:p.x+sz.width/2,y:top-p.y-sz.height/2)}
 }
 }
 return nil
 }
 func homePosition()->P{
 if let actual=dockCenter(){dockPoint=actual}
 if let point=dockPoint{return point}
 let s=NSScreen.main ?? screen!
 let f=s.visibleFrame
 if f.minX>s.frame.minX+5{return P(x:f.minX,y:f.midY)}
 if f.maxX<s.frame.maxX-5{return P(x:f.maxX,y:f.midY)}
 return P(x:f.midX,y:f.minY)
 }
 func refreshTile(){
 if housed && !paused,let rep=cat.model?.snapshot(160){
 let icon=NSImage(size:rep.size);icon.addRepresentation(rep);house.occupant=icon
 }else{house.occupant=nil}
 house.needsDisplay=true;NSApp.dockTile.display()
 }
 func toggleHome(_ location:P?=nil){
 if let p=location{dockPoint=p}
 if paused{paused=false;display.isPaused=false}
 panel.alphaValue=1
 if leavingHome{
 leavingHome=false
 if housed{settle(true);refreshTile();return}
 }else if housed{
 leavingHome=true;exitStart=cat.t;exitOrigin=homePosition();pos=exitOrigin
 house.entrance=1;panel.orderOut(nil);return
 }
 if goingHome{
 goingHome=false;settle(false)
 glideOrigin=pos;glideStart=cat.t;glideDuration=0.58
 panel.orderFrontRegardless();refreshTile()
 }else{
 settle(false);goingHome=true;homeStart=cat.t
 homeOrigin=pos;homeGoal=homePosition()
 homeDuration=0.22+hypot(pos.x-homeGoal.x,pos.y-homeGoal.y)/(max(240,size*3.65)*cat.paceFactor)
 panel.ignoresMouseEvents=true
 cat.gait=Gait();cat.launchPhase=nil;cat.arrivalPhase=nil;cat.foreContact=0;cat.launchReach=0
 cat.watch=0;cat.upright=0;cat.pawLift=0;cat.retreat=0;cat.weightShift=0
 flightLast=false;shake=Shake();lowerAt=nil;lapStart=nil;plantedSeat=nil
 panel.orderFrontRegardless()
 }
 }
 func leaveHome(_ dt:Double,_ t:Double,_ m:P){
 let age=t-exitStart
 cat.phase+=dt*3;mouse=m;activity=t
 if housed{
 let turn=cap((age-0.10)/0.50)
 let hips=smooth(turn)
 house.door=smooth(age/0.36)
 cat.heading3=Double.pi*hips
 cat.pivotStep(turn,hips,.pi)
 cat.glance=0.88*sin(.pi*turn)
 cat.hoverYaw*=exp(-dt*18);cat.hoverPitch*=exp(-dt*18)
 cat.nap*=exp(-dt*18);cat.groom*=exp(-dt*18);cat.drowsy*=exp(-dt*18)
 cat.walk=0;cat.grounded=1
 cat.crouch=smooth((age-0.55)/0.22)
 house.entrance=1-0.60*smooth((age-0.63)/0.25)
 if t-lastTile>=1.0/30{lastTile=t;refreshTile()}
 guard age>=0.86 else{return}
 settle(false);cat.crouch=1;cat.heading3 = .pi;cat.desired3 = .pi
 cat.axisX=0;cat.axisY=0;cat.angularSpeed=0;cat.pivotActive=false
 let bounds=screen.visibleFrame.insetBy(dx:size*0.47,dy:size*0.47)
 let dx=m.x-pos.x,dy=m.y-pos.y
 let near=hypot(dx,dy)<size*1.65
 let target=near ? P(x:pos.x+(bounds.midX-pos.x)*0.32,y:pos.y+(bounds.midY-pos.y)*0.44):P(x:m.x+size*0.76*cos(angle),y:m.y+size*0.593*sin(angle))
 exitGoal=P(x:min(bounds.maxX,max(bounds.minX,target.x)),y:min(bounds.maxY,max(bounds.minY,target.y)))
 exitSpan=0.46+min(0.75,hypot(exitGoal.x-pos.x,exitGoal.y-pos.y)/1700)
 panel.ignoresMouseEvents=true;panel.alphaValue=0;panel.orderFrontRegardless()
 }
 let q=cap((age-0.86)/exitSpan)
 let path=q*(2-q),arc=4*q*(1-q)
 let dx=exitGoal.x-exitOrigin.x,dy=exitGoal.y-exitOrigin.y
 let height=min(115,size*0.85,max(0,screen.visibleFrame.maxY-size*0.45-max(exitGoal.y,exitOrigin.y)))
 pos=P(x:exitOrigin.x+dx*path,y:exitOrigin.y+dy*path+height*arc)
 cat.steer(dt,dx/size,dy/size,false)
 cat.homeScale=0.22+0.78*smooth(q/0.85)
 cat.crouch=1-smooth(q/0.18);cat.extensionAir=sin(.pi*q)
 cat.grounded=1-smooth(q/0.19);cat.shadowLift=arc*0.75
 cat.bend(dt,dx/size*(1-q),dy/size*(1-q))
 panel.alphaValue=smooth(q/0.12)
 panel.setFrameOrigin(P(x:pos.x-panel.frame.width/2,y:pos.y-panel.frame.height/2));cat.refresh()
 house.door=1-smooth(q/0.48)
 if t-lastTile>1.0/30 || q>=1{lastTile=t;refreshTile()}
 if q>=1{
 leavingHome=false;cat.homeScale=1;cat.shadowLift=0;cat.extensionAir=0
 cat.gait=Gait();cat.gait.lift=1;flightLast=true;vel = .zero
 clicks=count(.leftMouseDown);strokes=textTicks;wheelDelta=0
 if hypot(m.x-pos.x, m.y-pos.y)<size*1.1{passage.stay(pos,m);flightLast=false}
 }
 }
 func runHome(_ dt:Double,_ t:Double){
 let age=t-homeStart
 let q=cap(age/homeDuration)
 let dx=homeGoal.x-homeOrigin.x,dy=homeGoal.y-homeOrigin.y
 // Short acceleration, then run straight with perspective deceleration.
 let progress=q*q*(2.78-1.78*q)
 let before=pos,heading=cat.heading3
 pos=P(x:homeOrigin.x+dx*progress,y:homeOrigin.y+dy*progress)
 let vx=(pos.x-before.x)/dt/size,vy=(pos.y-before.y)/dt/size
 cat.steer(dt,dx/size,dy/size,false)
 cat.phase+=dt*3
 cat.homeScale=1-(1-min(0.49,26/size))*smooth(progress)
 let speed=hypot(vx,vy)
 cat.walk=smooth(age/0.12)*smooth(speed/0.65)
 cat.gait.pace=smooth((speed-0.8)/1.25);cat.gait.speed=speed*size
 cat.grounded=1;cat.shadowLift=0;cat.idleWalk=0
 let units=180/cat.projection
 cat.groundStride(dt,vx*dt*units,vy*dt*units,cat.heading3-heading,cat.stride,true)
 cat.hoverSit*=exp(-dt*21);cat.nap*=exp(-dt*21);cat.groom*=exp(-dt*21)
 cat.hoverYaw*=exp(-dt*14);cat.hoverPitch*=exp(-dt*14);cat.depth*=exp(-dt*8)
 cat.bend(dt,vx,vy)
 panel.alphaValue=1-smooth((q-0.89)/0.11)
 panel.setFrameOrigin(P(x:pos.x-panel.frame.width/2,y:pos.y-panel.frame.height/2));cat.refresh()
 house.door=smooth((q-0.59)/0.38)
 if house.door>0 && t-lastTile>1.0/30{lastTile=t;refreshTile()}
 if q>=1{
 goingHome=false;panel.orderOut(nil);panel.alphaValue=1
 settle(true);refreshTile()
 }
 }
 func settle(_ inside:Bool){
 hideTargets()
 cat.homeScale=1;cat.shadowLift=0;house.door=inside ? 1:0;house.entrance=inside ? 0:1
 if inside{
 cat.heading3=0;cat.desired3=0;cat.angularSpeed=0;cat.glance=0;cat.travel=0
 cat.grounded=1;cat.walk=0;cat.depth=0;cat.hang=0;cat.sway=0
 }
 typingSeat=nil;brakePoint=nil;stowStart=nil;keyboardTurn=nil;cat.keys=0
 cat.sprawl=0;toss=nil;releasedAt=nil;glideStart=nil;passage=CursorPass();vel = .zero
 housed=inside;carrying=false;press=nil;homeSince=cat.t
 prefs.set(inside,forKey:"housed")
 house.ready=false;releaseTime=cat.t;activity=cat.t;typed = -10
 actions=Interactions();clearOrders();bites=nil;snackStart = -10;food.orderOut(nil)
 cat.crouch=0;cat.extensionAir=0;cat.brace=0;cat.impact=0;cat.bow=0;cat.chew=0;cat.spin=0
 }
 func manageDrag(_ m:P,_ dt:Double,_ t:Double)->Bool{
 let distance=hypot((m.x-pos.x)/(size*0.34*cat.projection+5),(m.y-pos.y)/(size*0.39*cat.projection+5))
 let zones=distance<2 && !housed && !carrying ? cat.pointerZones(P(x:m.x-pos.x,y:m.y-pos.y),size):(head:false,paws:false)
 pawZone=zones.paws
 if distance>1.8{pawArmed=true}
 let hit=(distance<1 || zones.head) && !housed && toss==nil && t-releaseTime>0.4
 let held=NSEvent.pressedMouseButtons & 1 != 0
 let capture=press != nil || (hit && !held)
 if panel.ignoresMouseEvents==capture{panel.ignoresMouseEvents = !capture}
 if let p=press {
 let blend=1-exp(-dt*27)
 dragSpeed.x+=((m.x-mouse.x)/dt-dragSpeed.x)*blend
 dragSpeed.y+=((m.y-mouse.y)/dt-dragSpeed.y)*blend
 if !carrying && hypot(m.x-p.x,m.y-p.y)>4{
 cat.heading3=cat.carryHeading;cat.desired3=cat.carryHeading
 cat.angularSpeed=0;cat.axisX=0;cat.axisY=0
 targetRest=nil;hookAnchor=nil;cat.harness=false;cat.sprawl=0;toss=nil;releasedAt=nil;carrying=true;actions=Interactions();clearOrders();snackStart = -10;bites=nil;food.orderOut(nil)
 cat.spin=0;cat.crouch=0;cat.extensionAir=0;cat.brace=0;cat.impact=0;cat.bow=0;cat.chew=0
 }
 if carrying{showTargets(m)}
 if !held{
 if carrying && targets.active == .hook{
 let origin=targetOrigin
 hookActivity=t;hookPointer=m;hookedAt=t;hookHeading=cat.heading3
 hookTurn=atan2(-sin(hookHeading),cos(hookHeading))
 hookAnchor=P(x:origin.x+67.65,y:origin.y+22.05);cat.harness=true
 targets.active=nil;nextOrigin=nil;closingTargets=true;burstPoint=pos
 carrying=false;press=nil;dragSpeed = .zero
 }else if carrying && targets.active == .home{
 settle(true);pos=homePosition();panel.orderOut(nil);refreshTile()
 }else if carrying {
 let dock=homePosition()
 let inside=hypot(dock.x-m.x,dock.y-m.y)<52
 settle(inside)
 if inside{pos=dock;panel.orderOut(nil);refreshTile()}
 else if hypot(dragSpeed.x,dragSpeed.y)>390{
 let frame=(NSScreen.screens.first{$0.frame.contains(m)} ?? screen).visibleFrame.insetBy(dx:size*0.39,dy:size*0.39)
 toss=Toss(t,pos,dragSpeed,frame)
 cat.launchPhase=nil;cat.arrivalPhase=nil;cat.foreContact=0;cat.launchReach=0
 flightLast=false
 }else{
 releasedAt=t;releaseOrigin=pos
 releaseHeight=max(0,min(size*0.66,pos.y-screen.visibleFrame.minY-size*0.4))
 }
 }else{
 // A released click is a pat. A drag never reaches this branch.
 cat.heartTime=t;cat.nodRate=min(390,max(0,cat.nodRate)+320)
 actions.pending=nil;activity=t;passage.hold=pos;passage.origin=m;passage.axis = .zero;vel = .zero
 press=nil
 }
 }
 }
 let suspended=carrying || pinned
 let amount=1-exp(-dt*15)
 cat.hang+=((suspended ? 1.0:0.0)-cat.hang)*amount
 let nearHook=hypot(m.x-pos.x,m.y-pos.y)<size*0.85
 if pinned && ((nearHook && hypot(m.x-hookPointer.x,m.y-hookPointer.y)>2) || press != nil){
 hookPointer=m;hookActivity=t
 }else if pinned && !nearHook{hookPointer=m}
 let quiet=pinned ? t-hookActivity:0
 cat.hookClock=t-hookedAt
 let idle=pinned ? smooth((cat.hookClock-3.2)/1.4):0
 cat.hookIdle+=(idle-cat.hookIdle)*amount
 let wash=smooth((quiet-6.5)/0.55)*(1-smooth((quiet-9.4)/0.55))
 let sleepy=smooth((quiet-10)/4)
 cat.hookSleep+=(sleepy-cat.hookSleep)*(1-exp(-dt*9))
 let rock=cat.hookIdle*(0.058*sin(cat.hookClock*2.7)+0.013*sin(cat.hookClock*4.3))
 let desired=carrying ? tanh((m.x-mouse.x)/(dt*700))*0.59:rock
 swingRate+=(105*(desired-cat.sway)-10*swingRate)*dt
 cat.sway+=swingRate*dt
 cat.tailVelocity+=(62*(desired*0.78-cat.tailSwing)-9*cat.tailVelocity)*dt
 cat.tailSwing+=cat.tailVelocity*dt
 if !suspended && !housed{return false}
 cat.hoverSit*=1-amount
 if let hook=hookAnchor{
 // Let the torso settle facing outward, while the neck follows the pointer.
 let elapsed=t-hookedAt
 let turn=smooth((elapsed-0.44)/(0.84+0.44*abs(hookTurn)))
 cat.heading3=hookHeading+hookTurn*turn
 cat.desired3=cat.heading3
 let look=1-exp(-dt*8)
 let yaw=1.05*tanh((m.x-hook.x)/(size+65))
 let pitch=0.41*tanh((m.y-hook.y+size*0.30)/(size+65))
 let doze=cat.hookSleep
 let attention=(1-doze)*(1-wash)
 cat.hoverYaw+=(yaw*attention+wash*cat.pawSide*0.13-cat.hoverYaw)*look
 cat.hoverPitch+=(pitch*attention-wash*0.24-doze*(0.34+0.07*sin(t*2))-cat.hoverPitch)*look
 }else if carrying{cat.hoverYaw*=1-amount;cat.hoverPitch*=1-amount}
 cat.shadowLift=0;cat.wind = .zero;cat.keyboardIdle=0;cat.upright*=1-amount
 cat.watch*=1-amount;cat.pawLift*=1-amount;cat.weightShift*=1-amount
 typingSeat=nil;brakePoint=nil;keyboardTurn=nil;stowStart=nil;cat.keys=0
 glideStart=nil
 vel=P.zero;mouse=m;activity=t;typed = -10
 let taps=count(.leftMouseDown)
 cat.pat(dt,false,false)
 strokes=textTicks;clicks=taps;rightClicks=count(.rightMouseDown);wheelDelta=0
 cat.keys*=1-amount;cat.depth*=1-amount;cat.look*=1-amount;cat.bank*=1-amount;cat.run*=1-amount;cat.gallop*=1-amount;cat.climb*=1-amount
 cat.phase+=dt*2.1
 let cycle=(t-homeSince).truncatingRemainder(dividingBy:23)
 cat.grounded+=((1-cat.hoverSit)-cat.grounded)*amount
 cat.gait=Gait();cat.idleWalk=0;cat.walk*=1-amount
 cat.groom+=((suspended ? wash:smooth((cycle-3)/0.55)*smooth((6-cycle)/0.55))-cat.groom)*amount
 cat.lick=cat.groom*pow(0.5-0.5*cos(pinned ? max(0,quiet-7.05)*10.5:t*10.5),2)
 cat.nap+=((!suspended && cycle>14 && cycle<21 ? 1.0:0.0)-cat.nap)*(1-exp(-dt*4))
 if suspended{cat.stopTurn(dt);cat.lastDrive=t;cat.travel*=1-amount}else{cat.steer(dt,0,0,true)}
 cat.express(dt,false,suspended || cycle>=21 ? 0:max(0,cycle-5));cat.bend(dt,0,0)
 if housed{
 // Walk forward from the rear door, then settle into the usual Dock pose.
 let elapsed=t-homeSince
 if house.entrance<1 || house.door>0{
 house.entrance=cap(elapsed/0.82)
 house.door=1-smooth((elapsed-0.40)/0.40)
 let stride=smooth(elapsed/0.16)*(1-smooth((elapsed-0.57)/0.25))
 cat.walk=0.72*stride;cat.stride=4*Double.pi*house.entrance
 cat.crouch=0.58*(1-smooth(elapsed/0.55))
 cat.impact=0.48*sin(.pi*cap((elapsed-0.58)/0.24))
 cat.grounded=1
 }
 // The Dock tile stays fixed. Only the head follows the pointer.
 let awake=(1-smooth(cat.groom/0.15))*(1-smooth(cat.drowsy/0.15))*(1-smooth(cat.nap/0.15))
 let dx=m.x-pos.x,dy=m.y-pos.y
 let yaw=0.92*tanh(dx/(145+abs(dy)*0.6))
 let pitch=0.42*tanh(dy/(175+abs(dx)*0.38))
 let follow=house.entrance*(1-exp(-dt*(awake>0.5 ? 6.5:16)))
 cat.hoverYaw+=(yaw*awake-cat.hoverYaw)*follow
 cat.hoverPitch+=(pitch*awake-cat.hoverPitch)*follow
 if t-lastTile>(awake>0.5 ? 1.0/24:0.125){lastTile=t;refreshTile()}
 return true
 }
 if suspended{
 let grip=cat.scruff(size)
 let gripPoint=hookAnchor ?? m
 pos=P(x:gripPoint.x-grip.x,y:gripPoint.y-grip.y)
 }
 panel.setFrameOrigin(P(x:pos.x-panel.frame.width/2,y:pos.y-panel.frame.height/2))
 cat.refresh()
 return true
 }

 var treats=Treats()
 var snackStart = -10.0,drop=P.zero,mealTarget=P.zero
 struct Order{
 let point:P
 let treat:OverlayPanel?
 let born:Double
 }
 var bites:Double?,pendingMeals=[Order](),sharedBites=[Order]()
 func finishSharedBites(){
 for order in sharedBites{order.treat?.orderOut(nil)}
 sharedBites.removeAll()
 }
 var dropFood = !prefs.bool(forKey:"noFood")
 var eatingFood=true
 var activeBorn=0.0
 var foodDrops=FoodLimit()
 var rings=[(panel:OverlayPanel,start:Double)]()
 func highlight(_ point:P){
 if rings.count>=4{rings.removeFirst().panel.orderOut(nil)}
 let rect=NSMakeRect(point.x-24,point.y-24,48,48)
 let w=OverlayPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
 w.isOpaque=false;w.backgroundColor = .clear;w.hasShadow=false;w.ignoresMouseEvents=true
 w.level=panel.level;w.hidesOnDeactivate=false;w.collectionBehavior=panel.collectionBehavior
 w.contentView=ClickRing(frame:NSMakeRect(0,0,48,48))
 w.orderFrontRegardless()
 rings.append((w,cat.t))
 }
 func updateRings(_ now:Double){
 guard !rings.isEmpty else{return}
 rings.removeAll{item in
 let q=(now-item.start)/0.38
 if q>=1{item.panel.orderOut(nil);return true}
 (item.panel.contentView as? ClickRing)?.phase=cap(q)
 return false
 }
 }
 func enqueue(_ point:P){
 if !dropFood{
 highlight(point)
 if !feeding && releasedAt==nil && hypot(point.x-pos.x,point.y-pos.y)<size*0.93 && hypot(vel.x,vel.y)<size*0.45{
 passage.stay(pos,point);vel = .zero;glideStart=nil;activity=cat.t
 return
 }
 }
 if !dropFood && ((feeding && !eatingFood) || pendingMeals.contains(where:{$0.treat==nil})){return}
 if dropFood{
 let active=feeding && eatingFood ? 1:0
 let queued=pendingMeals.lazy.filter{$0.treat != nil}.prefix(3).count
 guard foodDrops.accept(CACurrentMediaTime(),active+queued+sharedBites.count) else{return}
 }
 let window=dropFood ? makeFood():nil
 pendingMeals.append(Order(point:point,treat:window,born:cat.t))
 if let w=window{
 (w.contentView as? Snack)?.kind=treats.next()
 place(w,point,cat.t,cat.t,0)
 w.order(.below,relativeTo:panel.windowNumber)
 }
 typed = -10
 }
 func clearOrders(){
 updateRings(.infinity)
 finishSharedBites()
 for order in pendingMeals{order.treat?.orderOut(nil)}
 pendingMeals.removeAll();food.orderOut(nil)
 }
 func place(_ w:NSPanel,_ p:P,_ born:Double,_ now:Double,_ bite:Double){
 let fall=1-pow(cap((now-born)/0.28),2)
 let origin=P(x:p.x-18,y:p.y-16+fall*size*0.27)
 if w.frame.origin != origin{w.setFrameOrigin(origin)}
 let piece=0.70*size/148*max(0.01,1-bite)
 if let snack=w.contentView as? Snack,snack.portion != piece{snack.portion=piece}
 w.alphaValue=1-bite
 }
 var glideStart:Double?,glideOrigin=P.zero,glideDuration=0.0
 var seatTakeoff=P.zero,seatVelocity=P.zero,seatDuration=0.0
 var edgeArmed=true,frontAt:Double?,frontFrom=0.0,frontArc=0.0,flightLast=false
 func startLook(_ t:Double,_ aim:Double){
 frontAt=t;frontFrom=cat.heading3
 frontArc=atan2(sin(aim-frontFrom),cos(aim-frontFrom))
 cat.turnStart=nil;cat.axisX=0;cat.axisY=0
 }
 func seatedTurn(_ dt:Double,_ t:Double)->Bool{
 guard let start=frontAt else{return false}
 let age=t-start
 let span=(0.40+abs(frontArc)*0.20)/cat.paceFactor
 let head=smooth(age/(0.24+0.06*abs(frontArc)))
 let feet=cap((age-0.12)/(span+0.10))
 let hips=smooth((age-0.22)/span)
 cat.lastDrive=t;cat.desired3=frontFrom+frontArc
 cat.heading3=frontFrom+frontArc*hips
 cat.angularSpeed*=exp(-dt*16)
 let lead=frontArc*(head-hips)
 cat.glance+=(1.30*tanh(lead/1.30)-cat.glance)*(1-exp(-dt*24))
 cat.pivotStep(feet,hips,frontArc)
 cat.travel*=exp(-dt*8)
 return hips<1
 }
 var seatedAt=0.0,brakePoint:P?,typingSeat:P?,pendingStrike=false
 var mealLeap=0.0,leapHeight=0.0,keyboardTurn:Double?,keyboardAngle=0.0
 var mealOrigin=P.zero,mealDuration=0.46,mealSteps=1.0
 var mealAngle=0.0,mealAxis=P.zero
 var feeding:Bool {snackStart>=0}
 lazy var food=makeFood()
 func makeFood()->OverlayPanel{
 let food=OverlayPanel(contentRect:NSMakeRect(0,0,36,32),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
 food.backgroundColor = .clear;food.isOpaque=false;food.hasShadow=false;food.ignoresMouseEvents=true
 food.level=panel.level;food.hidesOnDeactivate=false;food.collectionBehavior=panel.collectionBehavior
 food.contentView=Snack(frame:NSMakeRect(0,0,36,32))
 return food
 }
 func animateSnack(_ point:P?,_ t:Double){
 if let p=point,!housed{enqueue(p)}
 for order in pendingMeals{
 if let w=order.treat,t-order.born<0.4{place(w,order.point,order.born,t,0)}
 }
 if releasedAt==nil && !feeding && !pendingMeals.isEmpty && cat.spin==0 {
 glideStart=nil
 let order=pendingMeals.removeFirst()
 drop=order.point;activeBorn=order.born;snackStart=t
 eatingFood=order.treat != nil
 if let w=order.treat{food=w}
 
 mealOrigin=pos;vel = .zero
 let dx=drop.x-pos.x,dy=drop.y-pos.y
 mealAngle=housed ? 0:atan2(dx,-(dy+size*0.24)/0.55)
 mealAxis=P(x:sin(mealAngle),y: -cos(mealAngle))
 let foot=cat.feedingSpot(size,mealAngle,housed)
 if housed{drop=P(x:pos.x+foot.x,y:pos.y+foot.y)}
 // Anchor the food and solve for the cat's final position, including near edges.
 mealTarget=eatingFood ? P(x:drop.x-foot.x,y:drop.y-foot.y):drop
 let path=hypot(mealTarget.x-pos.x,mealTarget.y-pos.y)/size
 // Keep a short walk for treats within reach, then use one bounding arc.
 let leap=smooth((path-1.1)/0.45)
 mealLeap=leap
 let room=max(0,Double((NSScreen.screens.first{$0.frame.contains(drop)} ?? screen).visibleFrame.maxY)-max(pos.y,mealTarget.y)-size*0.32)
 leapHeight=min(room,size*min(0.96,0.34+path*0.08))*leap
 let walkTime=(0.32+0.38*path)/cat.paceFactor
 let jumpTime=min(2.2,0.38+path*size/2450)/cat.paceFactor
 mealDuration=walkTime+(jumpTime-walkTime)*leap
 mealSteps=max(1,round(mealDuration*2.5))

 }
 guard feeding else{return}
 let age=t-snackStart
 if housed{mealTarget=pos}
 let distance=hypot(pos.x-mealTarget.x,pos.y-mealTarget.y)
 if bites==nil && age>(housed ? 0.38:0.34+mealDuration+0.26*mealLeap) && distance<size*0.065 && hypot(vel.x,vel.y)<size*0.42{bites=t}
 let elapsed=bites.map{t-$0} ?? 0
 // Land first, lower the head, chew at ground level, then rise.
 cat.bow=(eatingFood ? 1:0)*smooth(elapsed/0.34)*(1-smooth((elapsed-0.97)/0.36))
 let eating=cap((elapsed-0.34)/0.63)
 let bite=smooth((elapsed-0.21)/0.13)
 cat.chew=eatingFood ? pow(sin(.pi*3*eating),2):0
 if eatingFood{
 place(food,drop,activeBorn,t,bite)
 // Anchor the cluster on the first drop. Never chain across distant piles.
 if elapsed<0.97{
 let radius=size*0.36
 pendingMeals.removeAll{order in
 guard order.treat != nil,hypot(order.point.x-drop.x,order.point.y-drop.y)<=radius else{return false}
 sharedBites.append(order)
 return true
 }
 }
 for order in sharedBites{
 guard let w=order.treat else{continue}
 let gather=min(smooth((elapsed-0.10)/0.24),smooth((t-order.born)/0.32))
 let point=P(x:order.point.x+(drop.x-order.point.x)*gather,y:order.point.y+(drop.y-order.point.y)*gather)
 place(w,point,order.born,t,min(bite,smooth((gather-0.45)/0.55)))
 }
 }
 if elapsed>(eatingFood ? 1.33:0.12){
 if !housed && pendingMeals.isEmpty && typed<0{
 let cursor=mouse
 activity=t
 if hypot(cursor.x-pos.x,cursor.y-pos.y)<size*1.1{
 passage.stay(pos,cursor);vel = .zero;glideStart=nil
 }else{
 glideStart=t;glideOrigin=pos
 glideDuration=min(3.8,0.45+hypot(cursor.x-pos.x,cursor.y-pos.y)/1450)
 }
 }
 finishSharedBites();food.orderOut(nil);bites=nil;cat.crouch=0;cat.extensionAir=0;cat.brace=0;cat.impact=0;cat.bow=0;cat.chew=0;snackStart = -10
 if !pendingMeals.isEmpty{animateSnack(nil,t)}
 }
 }
 var frames=0,measuring=CommandLine.arguments.contains("--measure")
 var last=0.0,typed = -10.0,activity=0.0,alternate=false,paused=false
 var strokes:UInt32=0,clicks=count(.leftMouseDown),rightClicks=count(.rightMouseDown)
 func applicationDidFinishLaunching(_ note:Notification){
 cat.coat=prefs.integer(forKey:"wholeCoat")
 if ![60.0,100,148].contains(size){size=148}
 mouse=NSEvent.mouseLocation;pos=mouse;anchor=mouse
 panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false
 panel.ignoresMouseEvents=true;panel.level = .floating;panel.hidesOnDeactivate=false
 panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
 panel.contentView=cat;resize()
 do{try cat.setup()}catch{
 let alert=NSAlert(error:error)
 alert.messageText="Unable to load Pico’s 3D model"
 alert.informativeText=error.localizedDescription
 alert.runModal()
 NSApp.terminate(nil);return
 }
 if CommandLine.arguments.contains("--turntable"),let model=cat.model {
 cat.coat=0
 for i in 0..<180{
 autoreleasepool{
 let a=Double(i)*Double.pi/90
 cat.t=Double(i)/30;cat.phase=a*2;cat.heading3=a;cat.travel=1;cat.stretch=0.6;cat.angularSpeed=1.047
 cat.tail=Array(repeating:-1.4,count:12)
 model.sample("work/pet/movie/f"+String(i)+".png")
 }
 }
 exit(0)
 }
 if CommandLine.arguments.contains("--render-test"){
 guard let model=cat.model else{exit(2)}
 for i in 0..<12{
 cat.phase=1;cat.coat=i<8 ? 0:i%3;cat.t=2
 cat.heading3=i<8 ? Double(i)*Double.pi/4:0
 cat.travel=i<8 ? 1:0;cat.stretch=cat.travel*0.66
 cat.grounded=i<8 ? 0:1;cat.keys=i==10 ? 1:0;cat.spin=0;cat.joy=i==11 ? 1:0
 model.sample("work/pet/render"+String(i)+".png")
 }
 exit(0)
 }
 cat.grab={ [weak self] point in guard let self else{return};self.dragSpeed = .zero;self.mouse=point;self.seat=self.pos;self.cat.carryHeading=self.cat.heading3;self.press=point }
 if SMAppService.mainApp.status == .enabled {
 housed=false
 prefs.set(false,forKey:"housed")
 }
 if housed {pos=homePosition()}
 NSApp.dockTile.contentView=house
 refreshTile()
 item.button?.image=NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:"Pico")
 item.button?.toolTip=house.petName
 let menu=NSMenu();menu.delegate=self;item.menu=menu
 syncTypingMonitor()
 globalWheel=NSEvent.addGlobalMonitorForEvents(matching:[.scrollWheel,.leftMouseDown]){[weak self] event in self?.receiveInput(event)}
 localWheel=NSEvent.addLocalMonitorForEvents(matching:[.scrollWheel,.leftMouseDown]){[weak self] event in
 if event.type == .scrollWheel || event.window === self?.panel{self?.receiveInput(event)}
 return event
 }
 connect();if !housed{panel.orderFrontRegardless()}
 }
 func connect(){
 display?.invalidate()
 screen=NSScreen.screens.first{$0.frame.contains(NSEvent.mouseLocation)} ?? NSScreen.main!
 display=screen.displayLink(target:self,selector:#selector(frameTick(_:)))
 let hz=Float(max(60,screen.maximumFramesPerSecond))
 display.preferredFrameRateRange=CAFrameRateRange(minimum:30,maximum:hz,preferred:hz)
 display.add(to:.main,forMode:.common)
 }
 func resize(){panel.setContentSize(NSMakeSize(size*2.122222,size*1.91))}
 func menuNeedsUpdate(_ menu:NSMenu){
 menu.removeAllItems()
 func entry(_ title:String,_ tag:Int,_ active:Bool=false){
 let e=menu.addItem(withTitle:title,action:#selector(select(_:)),keyEquivalent:"")
 e.target=self;e.tag=tag;e.state=active ? .on:.off
 }
 func section(_ title:String){if !menu.items.isEmpty{menu.addItem(.separator())};menu.addItem(withTitle:title,action:nil,keyEquivalent:"")}
 section(house.petName)
 entry("Rename…",61)
 section("Size")
 for (i,s) in [60,100,148].enumerated(){entry(["Tiny","Small","Medium"][i],10+i,size==Double(s))}
 section("Coat")
 for (i,s) in ["Cream","White","Black"].enumerated(){entry(s,20+i,cat.coat==i)}
 menu.addItem(.separator())
 entry("Drop Food",73,dropFood)
 entry("Move Aside While Typing",75,moveAside)
 entry("Release at Login",72,SMAppService.mainApp.status == .enabled)
 menu.addItem(.separator());entry((housed && !leavingHome) || goingHome ? "Release":"Send Home",60);entry(paused ? "Show":"Hide Temporarily",40);entry("About Pico",74);entry("Quit",41)
 }
 func renameCat(){
 let dialog=NSAlert()
 dialog.messageText="Rename"
 dialog.informativeText="The name appears on the house and in the menu."
 let field=NSTextField(frame:NSMakeRect(0,0,260,26))
 field.stringValue=house.petName;field.placeholderString="Pico"
 dialog.accessoryView=field
 dialog.addButton(withTitle:"Save")
 dialog.addButton(withTitle:"Cancel").keyEquivalent="\u{1b}"
 dialog.window.initialFirstResponder=field
 NSApp.activate(ignoringOtherApps:true)
 field.selectText(nil)
 let response=dialog.runModal()
 clicks=count(.leftMouseDown);strokes=textTicks;actions.pending=nil
 guard response == .alertFirstButtonReturn else{return}
 let name=field.stringValue.split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
 guard !name.isEmpty else{return}
 house.petName=name;prefs.set(name,forKey:"petName")
 item.button?.toolTip=name;refreshTile()
 }
 @objc func select(_ e:NSMenuItem){
 switch e.tag{
 case 10...12:size=[60.0,100,148][e.tag-10];resize()
 for order in pendingMeals{if let w=order.treat{place(w,order.point,order.born,cat.t,0)}}
 if feeding && eatingFood{
 let lip=cat.feedingSpot(size,mealAngle,false)
 mealTarget=P(x:drop.x-lip.x,y:drop.y-lip.y)
 }
 prefs.set(size,forKey:"size")
 case 20...22:cat.coat=e.tag-20;prefs.set(cat.coat,forKey:"wholeCoat")
 case 75:toggleAvoidance()
 case 74:
 NSApp.activate(ignoringOtherApps:true)
 let info=Bundle.main.infoDictionary ?? [:]
 NSApp.orderFrontStandardAboutPanel(options:[
 .applicationName:"Pico",.applicationVersion:info["CFBundleShortVersionString"] as? String ?? "",
 .version:info["CFBundleVersion"] as? String ?? "",
 .credits:NSAttributedString(string:"Created by huynhn.tony@gmail.com",attributes:[.foregroundColor:NSColor.labelColor])])
 case 73:dropFood.toggle();updateRings(.infinity);prefs.set(!dropFood,forKey:"noFood")
 case 72:
 DispatchQueue.main.async {
 let service=SMAppService.mainApp
 do{
 switch service.status{
 case .enabled: try service.unregister()
 case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
 default:
 try service.register()
 if service.status == .requiresApproval{SMAppService.openSystemSettingsLoginItems()}
 }
 }catch{
 let alert=NSAlert(error:error)
 alert.messageText="Unable to change login settings"
 alert.informativeText=error.localizedDescription
 NSApp.activate(ignoringOtherApps:true)
 alert.runModal()
 }
 }
 case 60:toggleHome()
 case 61:DispatchQueue.main.async{self.renameCat()}
 case 40:keyTotal=count(.keyDown);lastPlain = -10;paused.toggle();display.isPaused=paused;if paused{hideTargets();press=nil;carrying=false;panel.orderOut(nil);food.orderOut(nil);actions=Interactions();wasSitting=false;clearOrders();bites=nil;cat.crouch=0;cat.extensionAir=0;cat.brace=0;cat.impact=0;cat.bow=0;cat.chew=0;snackStart = -10}else if !housed{panel.orderFrontRegardless()};refreshTile()
 default:NSApp.terminate(nil)
 }
 }
 @objc func frameTick(_ link:CADisplayLink){
 let dt=min(0.05,max(0.001,link.targetTimestamp-last));last=link.targetTimestamp
 cat.pivotActive=false
 cat.t+=dt;let t=cat.t
 if measuring{
 frames+=1
 if t>3 {print("Metal frames submitted per second",Double(cat.model?.submitted ?? 0)/t);NSApp.terminate(nil);return}
 }
 let m=measuring ? P(x:screen.visibleFrame.midX+200*sin(t*4),y:screen.visibleFrame.midY+50*cos(t*4)):NSEvent.mouseLocation
 if !screen.frame.contains(m),NSScreen.screens.contains(where:{$0.frame.contains(m)}){connect()}
 updateRings(t)
 if !carrying && closingTargets{animateTargets(t)}
 if housed || carrying || pinned || goingHome || leavingHome || toss != nil{keyTotal=count(.keyDown);lastPlain = -10}
 if leavingHome{leaveHome(dt,t,m);return}
 if goingHome{runHome(dt,t);return}
 if manageDrag(m,dt,t){pawDwell=0;bankStart = -10;plantedSeat=nil;lapStart=nil;passage=CursorPass();lowerAt=nil;shake=Shake();cat.watch=0;cat.backPhase=1;cat.pawLift=0;cat.weightShift=0;cat.retreat=0;pounce=false;return}
 if let shot=toss{tossTick(shot,dt,t,m);return}
 if moveAside && t>=nextAccessCheck{nextAccessCheck=t+2; if (typingMonitor != nil) != AXIsProcessTrusted(){syncTypingMonitor()}}
 if typingMonitor==nil{typingPulse(count(.keyDown),NSEvent.modifierFlags,t)}
 let k=textTicks,l=count(.leftMouseDown),r=count(.rightMouseDown)
 if k != strokes && stowStart==nil{
 if typed<0{anchor=m}
 typed=t;activity=t;alternate.toggle();pendingStrike=true
 }
 if l != clicks || r != rightClicks{
 activity=t;if l != clicks{cat.left=t};if r != rightClicks{cat.right=t}
 if r != rightClicks && cat.keys<0.4{cat.jump=t}
 }
 let current=CACurrentMediaTime()
 let snack=actions.snack(at:current,point:m,clicks:0,interval:NSEvent.doubleClickInterval)
 if press==nil || feeding{animateSnack(snack,t)}
 let sitting=current<actions.patUntil && !feeding
 if sitting && !wasSitting {
 seat=pos;vel=P.zero
 }
 wasSitting=sitting
 cat.pat(dt,sitting,false)
 let delta=wheelDelta
 wheelDelta=0
 if delta != 0{
 activity=t;typed = -10
 if !feeding && releasedAt==nil && hypot(m.x-pos.x,m.y-pos.y)<size*1.1 && hypot(vel.x,vel.y)<size*0.65{
 glideStart=nil;passage.stay(pos,m);vel = .zero
 }
 }
 let previousSpin=cat.spin
 cat.spin=actions.spin(dt,current,delta,!sitting && !feeding && pendingMeals.isEmpty)
 if (previousSpin != 0 && cat.spin==0){cat.touchdown=t}
 strokes=k;clicks=l;rightClicks=r
 let priorPosition=pos,priorHeading=cat.heading3,priorStride=cat.stride
 let oldMouse=mouse;let distance=hypot(m.x-mouse.x,m.y-mouse.y)
 if m != mouse{activity=t;mouse=m}
 if hypot(m.x-anchor.x,m.y-anchor.y)>2 || (typingSeat != nil && distance>0.5){
 typed = -10;pendingStrike=false
 }
 if stowStart != nil{typed = -10}
 let typing = releasedAt==nil && !sitting && !feeding && cat.spin==0 && typed>=0
 let f=feeding ? (NSScreen.screens.first{$0.frame.contains(drop)} ?? screen).visibleFrame : screen.visibleFrame
 func ease(_ old:Double,_ to:Double,_ rate:Double)->Double{old+(to-old)*(1-exp(-rate*dt))}
 let impulse=cap(distance/(dt*550))
 energy=ease(energy,impulse,impulse>energy ? 6:0.72)

 cat.keyboardIdle=typing && typingSeat != nil ? t-typed:0
 cat.nap=ease(cat.nap,(t-activity>(cat.coat==0 ? 21:30) && !orbit && !typing) || cat.keyboardIdle>12 ? 1:0,4)
 let restTime=(!sitting && !feeding && !typing && !orbit && cat.spin==0) ? t-activity:0
 if !typing && typingSeat != nil && stowStart==nil{
 stowStart=t;stowScale=cat.keys
 cat.left = -10;cat.right = -10
 }
 if let start=stowStart{
 cat.keys=stowScale*(1-smooth((t-start)/0.23))
 if t-start>=0.23 || feeding || sitting || press != nil || cat.spin != 0{
 cat.keys=0;typingSeat=nil;stowStart=nil
 if !feeding && !sitting && press==nil && cat.spin==0{
 glideOrigin=pos;glideStart=t;activity=t
 glideDuration=min(3.8,0.36+hypot(m.x-pos.x,m.y-pos.y)/1200)
 }
 }
 }
 let free = releasedAt==nil && !feeding && !typing && stowStart==nil && !sitting && cat.spin==0 && press==nil
 if !free && !typing {glideStart=nil;keyboardTurn=nil}
 if typing{glideStart=nil;pounce=false}
 // Keep the pelvis fixed until the seated pose has fully unwound.
 let seated=cat.hoverSit
 if !free || glideStart != nil{plantedSeat=nil}
 if free && glideStart==nil && plantedSeat==nil && seated>0.32 && distance>0.25{
 plantedSeat=pos;riseTime=t-dt;risePose=cat.hoverSit
 }
 let wasWatching=shake.watching
 if !free{shake=Shake();pounce=false;lowerAt=nil}
 let pointerRate=distance/dt
 let slowPaws=free && pawArmed && pawZone && !flightLast && pointerRate<150 && !wasWatching && lowerAt==nil && glideStart==nil && hypot(vel.x,vel.y)<size*0.85
 pawDwell=slowPaws ? (distance>0 ? pawDwell+dt:max(0,pawDwell-dt*0.35)):0
 let pawHover=pawDwell>=0.12
 if pawHover{
 pawDwell=0;lastPlayInput=t;pawArmed=false
 shake=Shake();shake.watching=true;shake.holdUntil=t+1.72;shake.lastFast=t;shake.lastMove=t
 }
 let reaction:Shake.Reaction=free && lowerAt==nil ? shake.update(m.x-oldMouse.x,m.y-oldMouse.y,dt,t):.normal
 if reaction == .watch{
 if !wasWatching || pointerRate>720 || (distance>0 && hypot(m.x-pos.x,m.y-pos.y)<size*1.25 && pointerRate<240){lastPlayInput=t}
 shake.holdUntil=max(shake.holdUntil,lastPlayInput+0.23)
 }
 var watchFinished=false
 var watching=reaction == .watch || lowerAt != nil
 if reaction == .watch && !wasWatching{
 behindSince=nil;resumePlay=false;restartAt=nil
 riseAt=nil;frontSince=nil;gaze=m;lastWatchMove=t
 glideStart=nil;pounce=false;watchOrigin=pos;watchStart=t+(plantedSeat==nil ? 0:0.18)
 let dx=pos.x-m.x
 watchTravel=max(cat.travel,cat.walk)
 // Brake briefly, then step backwards along the cat's own spine.
 let coast=plantedSeat==nil ? min(0.044,size*0.11/max(1,hypot(vel.x,vel.y))):0
 watchBrake=P(x:pos.x+vel.x*coast,y:pos.y+vel.y*coast)
 let pitch=0.12+watchTravel*0.46
 let bx = -sin(cat.heading3)*size/180
 let by=cos(cat.heading3)*sin(pitch)*size/180
 func room(_ v:Double,_ x:Double,_ low:Double,_ high:Double)->Double{
 abs(v)<0.0001 ? 40:max(0,((v>0 ? high:low)-x)/v)
 }
 cat.backDistance=min(40,room(bx,watchBrake.x,f.minX+size*0.33,f.maxX-size*0.33),room(by,watchBrake.y,f.minY+size*0.34,f.maxY-size*0.34))
 watchPoint=P(x:watchBrake.x+bx*cat.backDistance,y:watchBrake.y+by*cat.backDistance)
 cat.watchPaw=abs(sin(cat.heading3))>0.45 ? (sin(cat.heading3)>0 ? 9:10):(dx>0 ? 9:10)
 vel = .zero
 }
 if reaction == .watch && riseAt==nil && (pawHover || (hypot(m.x-pos.x,m.y-pos.y)<size*0.76 && t-shake.lastFast<0.16)){
 // Finish the backward steps before transferring weight onto both hind paws.
 let start=max(t,watchStart+0.78)
 riseAt=start
 shake.holdUntil=max(shake.holdUntil,start+0.94)
 }
 // Screen down is forward at heading zero. Reject rear targets immediately.
 let offset=P(x:m.x-pos.x,y:m.y-pos.y)
 let forward=offset.x*sin(cat.heading3)-offset.y*cos(cat.heading3)
 let range=hypot(offset.x,offset.y)
 if watching || wasWatching{
 activity=t
 if distance>0.4{lastWatchMove=t}
 gaze.x=ease(gaze.x,m.x,5);gaze.y=ease(gaze.y,m.y,5)
 let gx=gaze.x-pos.x,gy=gaze.y-pos.y
 let angle=atan2(gx,-gy*1.35)
 let delta=atan2(sin(angle-cat.heading3),cos(angle-cat.heading3))
 cat.watchYaw=ease(cat.watchYaw,1.23*tanh(delta/1.3),4.5)
 cat.watchPitch=ease(cat.watchPitch,0.22*tanh(gy/size),5)
 // Ignore brief crossings while the pointer is still shaking.
 let front=gy < -size*0.15 && abs(gx)<(-gy)*0.85
 if !front{frontSince=nil}else if frontSince==nil{frontSince=t}
 let heldFront=t>=shake.holdUntil && front && t-(frontSince ?? t)>0.18 && t-shake.lastFast>0.12 && t-watchStart>1.44
 if lowerAt==nil && cat.upright>0.85 && forward < -max(size*0.05,range*0.12){
 if behindSince==nil{behindSince=t}
 }else{behindSince=nil}
 let rear=behindSince.map{t-$0>=0.13} ?? false
 let ended=t-lastPlayInput>0.22
 if free && lowerAt==nil && (ended || rear || (abs(delta)>2.78 && t-watchStart>1.48 && t-shake.lastFast>0.1) || heldFront || reaction == .fly || reaction == .jump){
 resumePlay = !ended && cat.upright>0.8 && forward<0 && range<size*1.65
 behindSince=nil
 standAtLower=cat.upright;liftAtLower=cat.pawLift;shiftAtLower=cat.weightShift
 turnDelay=standAtLower>0.1 ? 0.52:0.30
 lowerAt=t;turnHeading=cat.heading3;turnGoal=turnHeading+delta
 shake=Shake();watching=true
 }
 if let start=lowerAt{
 let elapsed=t-start
 if elapsed<turnDelay && hypot(gx,gy)>size*0.1{
 let error=atan2(sin(angle-turnGoal),cos(angle-turnGoal))
 turnGoal+=error*(1-exp(-dt*6))
 }
 if elapsed>=turnDelay{
 let arc=turnGoal-turnHeading
 let progress=cap((elapsed-turnDelay)/(0.36+0.16*abs(arc)))
 let phase=smooth(progress)
 cat.heading3=turnHeading+arc*phase
 cat.pivotStep(progress,phase,arc)
 if phase>=1{
 lowerAt=nil
 if resumePlay && range<size*1.85 && t-lastWatchMove<0.22{
 lastPlayInput=t
 // Resume the same observation without replaying the backward steps.
 shake=Shake();shake.watching=true;shake.lastFast=t;shake.lastMove=t
 shake.holdUntil=t+1.05;frontSince=nil;restartAt=t;riseAt=t+0.10
 cat.watchYaw=0
 }else{watching=false;watchFinished=true}
 resumePlay=false
 }
 }
 }
 }
 // Back up, study the cursor, shift weight, then curl one forepaw.
 let watchAge=t-watchStart
 cat.watch=ease(cat.watch,watching ? smooth(watchAge/0.36):0,12)
 cat.backPhase=watching ? cap((watchAge-0.10)/0.58):1
 cat.retreat=sin(.pi*cat.backPhase)
 cat.weightShift=watching ? smooth((watchAge-0.75)/0.32):ease(cat.weightShift,0,12)
 cat.pawLift=watching ? smooth((watchAge-0.88)/0.46):ease(cat.pawLift,0,14)
 if let restart=restartAt{
 let blend=smooth((t-restart)/0.5)
 cat.pawLift*=blend;cat.weightShift*=blend
 }
 cat.landDip=0
 if let start=lowerAt{
 let down=t-start
 cat.upright=standAtLower*(1-smooth(down/0.39))
 let plant=standAtLower*0.10
 cat.pawLift=liftAtLower*(1-smooth((down-plant)/0.29))
 cat.weightShift=shiftAtLower*(1-smooth((down-plant)/0.28))
 cat.landDip=standAtLower*sin(.pi*cap((down-0.32)/0.19))
 }else if watching,let start=riseAt{
 cat.upright=smooth((t-start)/0.59)
 }else{
 riseAt=nil;cat.upright=ease(cat.upright,0,10)
 }
 if watching && lowerAt==nil && forward>size*0.015 && riseAt != nil{
 cat.playWithPointer(offset,size)
 }
 if watchFinished && hypot(m.x-pos.x,m.y-pos.y)<size*1.1{
 passage.stay(pos,m);vel = .zero;activity=t;glideStart=nil
 }else if watchFinished{
 pounce=t-lastWatchMove>0.15
 glideStart=t;glideOrigin=pos;activity=t
 glideDuration=min(3.2,(pounce ? 0.44:0.32)+hypot(m.x-pos.x,m.y-pos.y)/1450)
 }
 if glideStart==nil{pounce=false}
 let glideAge=t-(glideStart ?? t)
 let nearCursor=hypot(m.x-pos.x,m.y-pos.y)<size*1.45
 if glideAge>glideDuration+0.36 && nearCursor{glideStart=nil;pounce=false}
 let returning=glideStart != nil
 let progress=cap(glideAge/max(0.01,glideDuration))
 // Brake towards a fixed point. Only raise the keyboard once the paws are planted.
 if !typing{
 brakePoint=nil;keyboardTurn=nil;pendingStrike=false
 }else if !returning && typingSeat==nil{
 if brakePoint==nil{
 let coast=0.105
 brakePoint=typingStop(P(x:min(f.maxX-size*0.44,max(f.minX+size*0.44,pos.x+vel.x*coast)),
 y:min(f.maxY-size*0.36,max(f.minY+size*0.46,pos.y+vel.y*coast))),f,m)
 seatTakeoff=pos;seatVelocity=vel
 let stop=brakePoint!
 seatDuration=min(1.3,0.38+hypot(stop.x-pos.x,stop.y-pos.y)/1900)
 keyboardTurn=t;keyboardAngle=cat.heading3
 }
 if let stop=brakePoint,t-(keyboardTurn ?? t)>=seatDuration,hypot(pos.x-stop.x,pos.y-stop.y)<2 && hypot(vel.x,vel.y)<14 && cat.grounded>0.96{
 typingSeat=pos;cat.touchdown=t;seatedAt=t+0.14;vel = .zero
 }
 }
 let turning=keyboardTurn.map{t-$0}
 if typing && typingSeat != nil && (turning ?? 1)>0.42{
 cat.keys=ease(cat.keys,smooth((t-seatedAt)/0.32),19)
 if pendingStrike && cat.keys>0.74{
 if alternate{cat.left=t}else{cat.right=t}
 pendingStrike=false
 }
 }
 let tracking=free && !watching && !returning && !orbit
 let resting=hypot(vel.x,vel.y)<size*0.36 && cat.walk<0.12
 // Sweep the pointer segment so a crossing between display frames still banks.
 if !tracking{bankStart = -10}
 if tracking && passage.hold != nil && passage.axis == .zero && !passage.braking{passage.nearby=true}
 if tracking && flightLast && t-bankStart>0.42 && distance>0.25{
 let ux=(m.x-oldMouse.x)/distance,uy=(m.y-oldMouse.y)/distance
 let along=(pos.x-oldMouse.x)*ux+(pos.y-oldMouse.y)*uy
 let across=(pos.y-oldMouse.y)*ux-(pos.x-oldMouse.x)*uy
 if abs(across)<size*0.46 && along >= -size*0.32 && along<distance+size*0.42 && (vel.x*ux+vel.y*uy<0 || range<size*0.4){
 let side=(f.midY-pos.y)*ux-(f.midX-pos.x)*uy >= 0 ? 1.0 : -1.0
 bankOffset=P(x:-uy*side*size*0.96,y:ux*side*size*0.96)
 bankStart=t
 }
 }
 let banking=tracking && t-bankStart<0.42
 let spinHere=cat.spin != 0 && !feeding && releasedAt==nil && (passage.hold != nil || (range<size*1.1 && hypot(vel.x,vel.y)<size*0.65))
 if spinHere && !passage.nearby{passage.stay(pos,m)}
 let groundPass=(tracking && !flightLast && !banking) || spinHere
 if !groundPass{frontAt=nil}
 if groundPass{
 passage.detectReversal(m,oldMouse,pos,vel,size,t,dt,f.insetBy(dx:size*0.34,dy:size*0.34))
 if passage.hold==nil && hypot(pos.x-m.x,pos.y-m.y)<size*0.32 && hypot(vel.x,vel.y)<350 && distance>0{
 passage.stay(pos,m)
 }
 }
 if let trailing=passage.update(m,spinHere ? m:oldMouse,pos,size,t,groundPass,resting){
 angle=trailing;passClearance=true
 // Steer from the current heading as soon as the pointer clears the body.
 frontAt=nil;cat.desired3=cat.heading3
 cat.axisX=0;cat.axisY=0
 }
 let beginIdle=tracking && resting && restTime>3.1 && passage.hold != nil && range<size*1.15
 if beginIdle{passage=CursorPass();frontAt=nil}
 let waiting=passage.hold != nil
 if !tracking || waiting{passClearance=false}
 if passage.nearby{frontAt=nil}
 if waiting && !passage.nearby && frontAt==nil && hypot(m.x-pos.x,m.y-pos.y)<size*0.42{
 startLook(t,0)
 }
 // Transfer weight to the forepaws before pushing off. Keep the gaze
 // continuous when leaving a seated turn instead of resuming its old clock.
 if !tracking || waiting{departAt = -10}
 if plantedSeat != nil && tracking && !waiting{frontAt=nil}

 if plantedSeat != nil && (waiting || (t-riseTime>=0.22 && seated<0.08 && (shake.reversals.isEmpty || watching || t-shake.lastFast>0.14))){
 if tracking && !waiting{departAt=t-dt;activity=t}
 plantedSeat=nil
 }
 let rising=plantedSeat != nil
 let push=smooth((t-departAt)/0.17)
 let catchingUp=free && !rising && !waiting && !watching && hypot(m.x-pos.x,m.y-pos.y)>size*1.7
 let cruise=returning && glideAge<glideDuration+0.08 && keyboardTurn==nil
 let braking=waiting && passage.braking && t-passage.brakeStart<passage.brakeDuration
 let observing=waiting && !braking && (frontAt != nil || passage.nearby)
 if rising && tracking{cat.hoverSit=risePose*(1-smooth((t-riseTime)/0.22))}
 else if !(tracking && plantedSeat==nil && !waiting && restTime>0.22 && !catchingUp){cat.hoverSit=ease(cat.hoverSit,0,12)}
 let side=(m.x-pos.x)/size
 let vertical=(m.y-pos.y)/size-0.04
 let facing=frontAt.map{smooth((t-$0-0.14)/0.52)} ?? 0
 cat.hoverYaw=ease(cat.hoverYaw,observing ? facing*0.98*tanh(side*3.6):0,10)
 cat.hoverPitch=ease(cat.hoverPitch,observing ? 0.48*tanh(vertical*4):0,9)
 let actualSpeed=hypot(vel.x,vel.y)
 let sustainedRun=flightLast && distance/dt>175 && distance/dt<620 && actualSpeed<650 && !catchingUp
 let sustaining=tracking && !waiting && !sustainedRun && (flightLast || catchingUp) && actualSpeed>380
 let gaitDistance=braking ? actualSpeed*dt:(sustaining ? max(distance,dt*900):distance)
 let previousGait=cat.gait
 cat.gait.tick(dt,gaitDistance,free && !rising && !watching && (!waiting || braking),orbit)
 if catchingUp && !returning && !sustaining{cat.gait.lift=ease(cat.gait.lift,1,13+19*push);cat.gait.steps=0}
 if cruise{
 cat.gait.lift=1-exp(-glideAge*10)
 cat.gait.steps=0;cat.gait.pace=0
 }
 if banking{cat.gait.lift=max(cat.gait.lift,0.85);cat.gait.steps=0}
 cat.blendFlight(dt,previousGait,tracking && !waiting && !banking && !rising,cat.gait.mode == .fly || catchingUp)
 let inFlight=cat.gait.lift>0.45
 if !inFlight && flightLast && cat.arrivalPhase==nil{cat.touchdown=t}
 flightLast=inFlight
 // Keep the resting gaze on the pointer. Walk only the arc needed to face the viewer before grooming.
 let idleOrigin=pos
 let idleLook=t-departAt>0.36 && tracking && !banking && !rising && !waiting && restTime>0.22 && !catchingUp
 if !idleLook{lapStart=nil}
 if idleLook && (restTime>1.45 || beginIdle) && lapStart==nil{
 lapStart=pos;lapTime=t+max(0,3.1-restTime)
 let room=f.insetBy(dx:size*0.37,dy:size*0.34)
 lapHeading=atan2(sin(cat.heading3),cos(cat.heading3))
 if abs(lapHeading)>3.0{
 let direction=pos.x<room.midX ? 1.0 : -1.0
 if direction*lapHeading<0{lapHeading+=direction*2*Double.pi}
 }
 // Integrate the walking tangent until it points toward the viewer.
 // Choose the largest radius that keeps the whole arc near the cursor.
 lapRadius=abs(lapHeading)<0.12 ? 0:(lapHeading<0 ? -1:1)*size*0.62
 for _ in 0..<18{
 let fits=(1...20).allSatisfy{index in
 let p=idlePoint(Double(index)/20)
 return room.contains(p) && hypot(p.x-m.x,p.y-m.y)<size*1.42
 }
 if fits{break}
 lapRadius*=0.82
 }
 lapDuration=abs(lapHeading)<0.12 ? 0.1:(0.36+abs(lapHeading)*(0.35+abs(lapRadius)/size*1.02))/cat.paceFactor
 }
 let elapsedLap=t-lapTime
 let afterLap=elapsedLap-lapDuration
 let destination=idlePoint(1)
 let atHome=lapStart != nil && afterLap>=0 && hypot(pos.x-destination.x,pos.y-destination.y)<size*0.035 && hypot(vel.x,vel.y)<size*0.08 && cos(cat.heading3)>0.998
 let wash=atHome ? smooth((afterLap-0.78)/0.48)*smooth((4.45-afterLap)/0.46):0
 let stroll=lapStart==nil ? 0:smooth((elapsedLap+0.06)/0.4)*smooth((0.28-afterLap)/0.48)
 cat.rest(dt,waiting ? 0:restTime,hypot(vel.x,vel.y)/size,stroll,wash)
 if idleLook{
 cat.hoverSit=ease(cat.hoverSit,atHome ? smooth(afterLap/0.55):0,20)
 }

 let airborne=(watching || sitting || feeding) ? 0.0:(1-cat.keys)*(1-cat.nap)*(1-cat.grounded)
 if orbit{angle+=dt*(speed==0 ? 1.65:2.45)*(0.56+0.6*energy)*airborne}
 cat.phase+=dt*(2.3+energy*1.5)
 // Project a tilted orbit with the low arc closest to the viewer.
 let intensity=orbit ? 1.0 : smooth(energy*2.1)
 let z = -sin(angle)*intensity+0.16*sin(cat.phase*0.57)*(1-intensity)
 cat.depth=ease(cat.depth,depthOn ? airborne*z : 0,typing ? 12:6.4)
 let extent=size*cat.projection
 let radius=extent*(0.66+0.22*energy*airborne+0.10*cat.grounded*(1-cat.nap))
 let bob=size*0.065*sin(cat.phase)*(1-cat.grounded)*(1-cat.nap)
 let dx=cos(angle)*radius
 let dy=sin(angle)*radius*(0.78-0.14*intensity)+bob
 var target=P(x:m.x+dx,y:m.y+dy)
 if passClearance{
 let gap=hypot(m.x-pos.x,m.y-pos.y)
 if gap>=radius{passClearance=false}
 else{
 let follow=max(0,1-size*0.42/max(gap,1))
 target=P(x:pos.x+(m.x-pos.x)*follow,y:pos.y+(m.y-pos.y)*follow)
 }
 }
 if tracking && !waiting && distance>0.25{
 let vx=m.x-oldMouse.x,vy=m.y-oldMouse.y
 let lead=(m.x-pos.x)*vx+(m.y-pos.y)*vy
 if lead>0{
 let behind=atan2(-vy/0.78,-vx)
 angle+=atan2(sin(behind-angle),cos(behind-angle))*(1-exp(-dt*9))
 }
 }
 if feeding{target=mealTarget}
 target.x=min(f.maxX-extent*0.44,max(f.minX+extent*0.44,target.x))
 target.y=min(f.maxY-extent*0.35,max(f.minY+extent*(0.38+0.07*cat.keys),target.y))
 if returning{
 // Ease the spring's destination out of the eating pose, even across displays.
 let blend=smooth(progress)
 let arc=sin(.pi*blend)*size*(pounce ? 0.78:0.29)
 target.x=glideOrigin.x+(target.x-glideOrigin.x)*blend
 target.y=glideOrigin.y+(target.y-glideOrigin.y)*blend+arc
 }
 if let stop=brakePoint{target=stop}
 if tracking && !waiting{
 let bounds=screen.frame
 if m.x<=bounds.minX+2{target.x=f.minX+extent*0.38}
 if m.x>=bounds.maxX-2{target.x=f.maxX-extent*0.38}
 if m.y<=bounds.minY+2{target.y=f.minY+extent*0.38}
 if m.y>=bounds.maxY-2{target.y=f.maxY-extent*0.35}
 }
 if lapStart != nil{target=idlePoint(elapsedLap/lapDuration)}
 if banking{
 let bend=sin(.pi*(t-bankStart+0.06)/0.48)
 target.x+=bankOffset.x*bend;target.y+=bankOffset.y*bend
 }
 // Exact underdamped spring response keeps the arc consistent across refresh rates.
 let omega=brakePoint != nil ? 14.0:(speed==0 ? 8.0:12.0)+cat.walk*4
 let normalDamping=0.64+0.22*cat.walk+0.16*cat.gait.lift
 let settling=returning ? 1-smooth((glideAge-glideDuration)/0.36):0
 let damping=omega*(brakePoint != nil ? 0.94:normalDamping+(0.91-normalDamping)*settling)
 let w=sqrt(omega*omega-damping*damping)
 func advance(_ x:Double,_ v:Double,_ goal:Double)->(CGFloat,CGFloat){
 let d=x-goal,b=(v+damping*d)/w
 let s=sin(w*dt),c=cos(w*dt),decay=exp(-damping*dt)
 return(goal+decay*(d*c+b*s),decay*(v*c-(damping*b+w*d)*s))
 }
 if watching{
 let brake=1-pow(1-cap(watchAge/0.10),2)
 let back=smooth(cat.backPhase)
 let old=pos
 pos.x=watchOrigin.x+(watchBrake.x-watchOrigin.x)*brake+(watchPoint.x-watchBrake.x)*back
 pos.y=watchOrigin.y+(watchBrake.y-watchOrigin.y)*brake+(watchPoint.y-watchBrake.y)*back
 vel=P(x:(pos.x-old.x)/dt,y:(pos.y-old.y)/dt)
 cat.walk=0
 }else if feeding{
 // Scale stride count to the approach distance.
 let progress=cap((t-snackStart-0.34)/mealDuration)
 let fraction=smooth(progress)
 let rate=6*progress*(1-progress)/mealDuration
 let sx=mealTarget.x-mealOrigin.x,sy=mealTarget.y-mealOrigin.y
 pos=P(x:mealOrigin.x+sx*fraction,y:mealOrigin.y+sy*fraction)
 vel=P(x:sx*rate,y:sy*rate)
 let leap=mealLeap
 let launch=t-snackStart-0.34
 let contact=launch-mealDuration
 cat.crouch=leap*smooth((launch+0.26)/0.19)*(1-smooth((launch+0.07)/0.14))
 cat.extensionAir=leap*smooth(progress/0.32)*(1-smooth((progress-0.64)/0.36))
 cat.brace=leap*smooth((progress-0.56)/0.36)*(1-smooth(contact/0.17))
 cat.impact=leap*smooth((contact+0.015)/0.095)*(1-smooth((contact-0.08)/0.18))
 let arc=4*fraction*(1-fraction)
 pos.y+=leapHeight*arc
 vel.y+=4*leapHeight*(1-2*fraction)*rate
 cat.grounded*=1-leap*arc
 cat.walk=(1-leap)*sin(.pi*progress)*min(1,hypot(sx,sy)/(size*0.18))
 cat.stride=2*Double.pi*mealSteps*progress
 }else{
 cat.crouch=0;cat.extensionAir=0;cat.brace=0;cat.impact=0
 if returning && pounce{
 let q=cap(glideAge/(glideDuration+0.18))
 cat.crouch=sin(.pi*cap(q/0.22))
 cat.extensionAir=sin(.pi*cap((q-0.15)/0.66))
 cat.brace=sin(.pi*cap((q-0.62)/0.33))
 cat.impact=sin(.pi*cap((q-0.84)/0.16))
 }
 // Bound the spring's pull and the actual 2D displacement, including display changes.
 let limit:CGFloat=(speed==0 ? 850:1200)*cat.paceFactor
 func limited(_ vector:P,_ maximum:CGFloat)->P{
 let length=hypot(vector.x,vector.y)
 guard length>maximum else{return vector}
 let scale=maximum/length
 return P(x:vector.x*scale,y:vector.y*scale)
 }
 let start=pos
 let pull=limited(P(x:target.x-pos.x,y:target.y-pos.y),limit*1.55/omega)
 (pos.x,vel.x)=advance(pos.x,vel.x,start.x+pull.x*push)
 (pos.y,vel.y)=advance(pos.y,vel.y,start.y+pull.y*push)
 if !returning{
 pos.x=max(f.minX+extent*0.37,min(f.maxX-extent*0.37,pos.x))
 pos.y=max(f.minY+extent*0.34,min(f.maxY-extent*0.34,pos.y))
 }
 let step=limited(P(x:pos.x-start.x,y:pos.y-start.y),limit*dt)
 pos=P(x:start.x+step.x,y:start.y+step.y)
 vel=limited(vel,limit)
 }
 cat.shadowLift=0
 if let start=keyboardTurn,let stop=brakePoint,typingSeat==nil{
 let q=cap((t-start)/seatDuration)
 let track=smooth(q),arc=4*track*(1-track)
 let carry=seatDuration*q*pow(1-q,2)
 let height=min(size*0.44,hypot(stop.x-seatTakeoff.x,stop.y-seatTakeoff.y)*0.35,max(0,f.maxY-max(seatTakeoff.y,stop.y)-size*0.35))
 let before=pos
 pos.x=seatTakeoff.x+(stop.x-seatTakeoff.x)*track+seatVelocity.x*carry
 pos.y=seatTakeoff.y+(stop.y-seatTakeoff.y)*track+seatVelocity.y*carry+height*arc
 vel=P(x:(pos.x-before.x)/dt,y:(pos.y-before.y)/dt)
 cat.shadowLift=height*arc/size
 cat.crouch=sin(.pi*cap(q/0.22));cat.extensionAir=arc*0.6;cat.brace=sin(.pi*cap((q-0.6)/0.4))
 }
 if let pose=passage.stoppedPose(t){
 (pos,vel)=pose
 if passage.braking && t-passage.brakeStart>=passage.brakeDuration && t-passage.brakeStart<passage.brakeDuration+dt{cat.touchdown=t}
 }
 if idleLook && cat.hoverSit>0.08 && stroll==0{pos=idleOrigin;vel = .zero}
 if let fixed=plantedSeat{pos=fixed;vel = .zero}
 if let locked=typingSeat{pos=locked;vel = .zero}
 if sitting{pos=seat;vel=P.zero}
 if press != nil{pos=seat;vel=P.zero}
 if let start=releasedAt{
 let q=cap((t-start)/0.28)
 pos=P(x:releaseOrigin.x,y:releaseOrigin.y-releaseHeight*q*q)
 vel = .zero;cat.shadowLift=releaseHeight*(1-q*q)/size
 if q>=1 && t-start<0.28+dt{cat.touchdown=t}
 if t-start>0.55{
 releasedAt=nil
 if hypot(m.x-pos.x,m.y-pos.y)<size*1.1{passage.stay(pos,m)}
 else{glideStart=t;glideOrigin=pos;glideDuration=0.54}
 }
 }
 if returning{cat.shadowLift=sin(.pi*smooth(progress))*(pounce ? 0.78:0.29)}
 if feeding{cat.shadowLift=leapHeight*4*smooth((t-snackStart-0.34)/mealDuration)*(1-smooth((t-snackStart-0.34)/mealDuration))/size}
 let edges=screen.frame
 let edge=P(x:m.x<=edges.minX+2 ? 1:(m.x>=edges.maxX-2 ? -1:0),y:m.y<=edges.minY+2 ? 1:(m.y>=edges.maxY-2 ? -1:0))
 if edge == .zero{edgeArmed=true}
 let atWall=(edge.x>0 && pos.x<f.minX+extent*0.45) || (edge.x<0 && pos.x>f.maxX-extent*0.45) || (edge.y>0 && pos.y<f.minY+extent*0.45) || (edge.y<0 && pos.y>f.maxY-extent*0.44)
 if edgeArmed && !rising && tracking && edge != .zero && atWall && t-cat.bumpTime>0.55{
 edgeArmed=false;cat.bumpTime=t;cat.bumpAxis=edge
 vel=P(x:edge.x*size*1.7,y:edge.y*size*1.7)
 }
 let motion=hypot(vel.x,vel.y)/size
 let trail=airborne*smooth((hypot(vel.x,vel.y)-410)/380)
 cat.wind.x=ease(cat.wind.x,trail*vel.x/max(1,hypot(vel.x,vel.y)),16)
 cat.wind.y=ease(cat.wind.y,trail*vel.y/max(1,hypot(vel.x,vel.y)),16)
 let heading=vel.x/hypot(hypot(vel.x,vel.y*0.62),72)
 cat.look=ease(cat.look,feeding ? mealAxis.x:heading,13)
 cat.drift=ease(cat.drift,heading,5.2)
 cat.bank=ease(cat.bank,heading,8)
 cat.climb=ease(cat.climb,tanh(vel.y/165),9)
 cat.gallop=ease(cat.gallop,0,16)
 cat.run=ease(cat.run,smooth(motion/3),9)
 cat.express(dt,feeding && t-snackStart>=0.28 && t-snackStart<0.34+mealDuration,feeding || (idleLook && afterLap<4.5) ? 0:t-activity)
 let cursorVX=(m.x-oldMouse.x)/dt
 let cursorVY=(m.y-oldMouse.y)/dt
 let groundTravel=tracking && !rising && (!waiting || braking) && !banking && cat.grounded>0.55 && (cat.walk>0.025 || braking || stroll>0)
 let direct = !groundTravel && !banking && stowStart==nil && hypot(cursorVX,cursorVY)>18 && !feeding && !returning
 let steerX=direct ? cursorVX:vel.x
 let steerY=direct ? cursorVY:vel.y
 let settled = !catchingUp && !direct && !returning && !feeding && !orbit && cat.walk<0.05 && t-activity>0.12
 if rising && !watching{
 let aim=atan2(m.x-pos.x,-(m.y-pos.y)*1.35)
 let arc=atan2(sin(aim-cat.heading3),cos(aim-cat.heading3))
 let weight=smooth((t-riseTime-0.045)/0.19)
 cat.turnStart=nil;cat.lastDrive=t;cat.desired3=aim
 cat.axisX=0;cat.axisY=0
 cat.angularSpeed=ease(cat.angularSpeed,weight*max(-7,min(7,arc*8)),19)
 cat.heading3+=cat.angularSpeed*dt
 cat.pivot=ease(cat.pivot,weight*min(0.45,abs(arc)*0.32),15)
 cat.glance=ease(cat.glance,1.05*tanh(arc/1.05)*(1-0.6*weight),12)
 }else if braking && groundTravel{
 cat.steer(dt,vel.x/extent,vel.y/extent,false)
 }else if waiting{
 if frontAt != nil{
 _=seatedTurn(dt,t)
 }else{
 cat.stopTurn(dt);cat.lastDrive=t;cat.axisX=0;cat.axisY=0
 cat.angularSpeed=ease(cat.angularSpeed,0,16)
 let side=(m.x-pos.x)*cos(cat.heading3)+(m.y-pos.y)*sin(cat.heading3)
 let aim=atan2(m.x-pos.x,-(m.y-pos.y)*1.35)-cat.heading3
 let gaze=range>size*0.06 ? 1.12*tanh(atan2(sin(aim),cos(aim))/1.12):0
 cat.glance=ease(cat.glance,passage.nearby ? gaze:0.48*tanh(side/size),10)
 cat.travel=ease(cat.travel,0,10)
 }
 }else if watching{
 // Hold the current body rotation and camera pitch, damping only neck motion.
 cat.stopTurn(dt);cat.desired3=cat.heading3;cat.lastDrive=t
 cat.angularSpeed*=exp(-dt*14);cat.axisX=0;cat.axisY=0
 cat.travel=watchTravel
 }else if feeding{
 cat.stopTurn(dt)
 cat.desired3=mealAngle;cat.lastDrive=t;cat.axisX=0;cat.axisY=0
 cat.heading3+=atan2(sin(mealAngle-cat.heading3),cos(mealAngle-cat.heading3))*(1-exp(-dt*14))
 cat.angularSpeed*=exp(-dt*16);cat.travel=ease(cat.travel,Cat.mealTravel,9)
 }else if idleLook && lapStart != nil && elapsedLap>=0{
 let q=cap(elapsedLap/lapDuration)
 let h=lapHeading*(1-smooth(q))
 let error=atan2(sin(h-cat.heading3),cos(h-cat.heading3))
 cat.angularSpeed=error/dt
 cat.heading3+=error;cat.desired3=cat.heading3
 cat.lastDrive=t;cat.turnStart=nil;cat.axisX=0;cat.axisY=0;frontAt=nil
 let lead=lapHeading*(smooth(q)-smooth(q+0.10))
 cat.glance=ease(cat.glance,lead,13)
 cat.travel=ease(cat.travel,0.55*stroll*smooth(hypot(vel.x,vel.y)/(size*0.22)),9)
 if abs(lapRadius)<size*0.18{cat.pivotStep(q,smooth(q),-lapHeading)}
 else{cat.pivot=ease(cat.pivot,0,10)}
 }else if idleLook{
 frontAt=nil
 let gaze=atan2(m.x-pos.x,-(m.y-pos.y)*1.35)
 let tangent=atan2(vel.x,-vel.y*1.35)
 let strideWeight=stroll*smooth(hypot(vel.x,vel.y)/(size*0.22))
 let aim=lapStart != nil ? lapHeading:gaze+atan2(sin(tangent-gaze),cos(tangent-gaze))*strideWeight
 let delta=atan2(sin(aim-cat.heading3),cos(aim-cat.heading3))
 cat.turnStart=nil;cat.lastDrive=t;cat.axisX=0;cat.axisY=0
 cat.angularSpeed=ease(cat.angularSpeed,max(-4.5,min(4.5,delta*6)),11)
 cat.heading3+=cat.angularSpeed*dt;cat.desired3=aim
 let look=atan2(sin(gaze-cat.heading3),cos(gaze-cat.heading3))
 cat.glance=ease(cat.glance,(1-wash)*(1-cat.nap)*(1-0.67*strideWeight)*1.15*tanh(look/1.15),10)
 cat.travel=ease(cat.travel,0.55*strideWeight,7)
 cat.pivot=ease(cat.pivot,0,10)
 }else if let age=turning,age<0.54{
 cat.stopTurn(dt)
 let delta=atan2(-sin(keyboardAngle),cos(keyboardAngle))
 cat.heading3=keyboardAngle+delta*smooth(age/0.45)
 cat.angularSpeed=ease(cat.angularSpeed,0,12)
 cat.travel=ease(cat.travel,0,7)
 cat.axisX=0;cat.axisY=0;cat.desired3=0
 }else{cat.steer(dt,settled ? 0:steerX/extent,settled ? 0:steerY/extent,(typing && !returning) || sitting || bites != nil || cat.groom>0.1 || cat.nap>0.1)}
 let yawStep=cat.heading3-priorHeading
 let units=180/extent
 cat.groundStride(dt,(pos.x-priorPosition.x)*units,(pos.y-priorPosition.y)*units,yawStep,priorStride,groundTravel && !cat.pivotActive)
 if let phase=cat.flightStride{cat.stride=phase}
 cat.bend(dt,vel.x/extent,vel.y/extent)
 panel.setFrameOrigin(P(x:pos.x-panel.frame.width/2,y:pos.y-panel.frame.height/2))
 cat.refresh()
 }
}
if CommandLine.arguments.contains("--accessibility-status"){print(AXIsProcessTrusted() ? "enabled":"disabled");exit(0)}
let app=NSApplication.shared,pet=Pet()
app.setActivationPolicy(.regular);app.delegate=pet;app.run()

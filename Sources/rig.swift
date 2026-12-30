import MetalKit
typealias V4=SIMD4<Float>
func v4(_ x:Double,_ y:Double,_ z:Double,_ w:Double=0)->V4{V4(Float(x),Float(y),Float(z),Float(w))}
func pigment(_ c:C)->V4{
 let s=c.usingColorSpace(.sRGB)!
 return v4(s.redComponent,s.greenComponent,s.blueComponent,1)
}
extension Cat {
 static let mealTravel=0.85,mealPitch=0.80,mealY=22.0,mealZ=35.0
 func rig(_ width:Int,_ height:Int)->[V4]{
 var u=[V4](repeating:.zero,count:34)
 let lift=smooth(hang)
 let sit=hoverSit
 let flight=(1-keys)*(1-nap)*(1-sit)*(1-grounded)*(1-hang)
 let hop=(1-sit)*sin(.pi*cap((t-jump)/0.42))
 let beat=sin(t*(coat==0 ? 1.95:2.5))
 let black=coat==2 ? 1.0:0.0,cream=coat==0 ? 1.0:0.0
 let bump=sin(.pi*cap((t-bumpTime)/0.32))
 let landing=max(sin(.pi*cap((t-touchdown)/0.28)),sin(.pi*cap((t-jump-0.40)/0.24)))
 let dip=landing*(1-bow)*(1-lift)
 let extraHeight=(black*8-cream*2)*(1-bow)*(1-upright)
 let running=gait.pace*walk
 let bound=smooth(gait.pace)*groundBlend*walk*grounded*(1-hang)*(1-keys)*(1-bow)*(1-sit)*(1-nap)
 // Hind push at 0.12, extended suspension at 0.37, forefoot load at 0.62.
 let extensionWave=cos(stride-2*Double.pi*0.37)
 let spring=bound*(4+9*extensionWave+4*cos(2*stride-4*Double.pi*0.37))
 let strideBounce=(1-bound)*(2.5*walk*abs(sin(stride))+running*(3.8+3.8*sin(stride-0.8))+abs(sin(t*20))*gallop*5)+spring
 let base=41-10*flight-9*hop+4*nap-strideBounce
 let motion=max(travel,walk)*(1-keys)*(1-hang)*(1-sit)*(1-nap)
 // Standing needs a level spine even when travel and stride are zero.
 let stance=grounded*(1-sit)*(1-keys)*(1-hang)*(1-nap)*(1-bow)*(1-groom)
 let support=stance*(1-motion)
 let bendAngle=tanh(angularSpeed/5)*(turnStart == nil ? 1:0)
 let neck=glance*(1-lift)*(1-bow)
 let step=pivot*(1-lift)*(1-bow)
 let liveYaw=hoverYaw+watch*watchYaw+neck+(1-bow)*0.28*bendAngle-0.25*sin(heading3+neck)*motion*(1-bow)+groom*pawSide*0.15
 let toViewer=atan2(-sin(heading3),cos(heading3))
 let yaw=liveYaw*(1-lift)+lift*max(harness ? -1.57:-1.16,min(1.16,toViewer+(harness ? hoverYaw:0)))
 let tilt=flight*(0.045*sin(phase-0.6)-0.15*bendAngle)
 // Rise first. Keep rotating through the apex, then straighten before landing.
 let tuck=pow(sin(.pi*spin),2)
 let turn=tilt+depth*0.07+sway
 let cameraPitch=0.12+motion*0.46+lift*0.28*pow(cos(heading3),2)+sprawl*(0.49-motion*0.46)
 let flip=2*Double.pi*spin-cameraPitch
 u[0]=v4(Double(width),Double(height),382/Double(width)/projection,-14*tuck)
 u[1]=v4(cos(turn),-sin(turn),cos(flip),-sin(flip))
 let headY=base-extraHeight+dip*10-48+running*3.5+sit*5+nod+groom*4+3*lick+nap*17+beat*1.25-4*hang-1.6*motion
 let lead=8+support*17+motion*21+4*nap+running*4
 let lowered=lift*(17-headY)+headY+(Self.mealY-headY)*bow+2.4*chew
 u[2]=v4(6*sin(hoverYaw)+bendAngle*6+sin(neck)*9,lowered-3*abs(neck)+2*step,lead-7*(1-cos(neck))+(Self.mealZ-lead)*bow+(39-lead)*lift)
 // Lift the whole head clear of the shoulder as the ears sweep across the back.
 let profile=abs(sin(heading3)),rearView=max(0,-cos(heading3))
 u[2].z+=Float(lift*(9+8*profile+cream*3+3*abs(sin(yaw))))
 u[2].y-=Float(lift*(9+15*profile+26*rearView+cream*3))
 let hangingRest=hookIdle*lift
 let breath=sin(hookClock*2.45)
 u[2].y+=Float(hangingRest*(1.2*breath+5*hookSleep))
 let nodAngle=cameraPitch*0.82*cos(heading3+neck)-0.18*groom-0.16*chew-0.01*nod
 let pitchDown=hoverPitch+watch*watchPitch+0.12*extensionAir-0.19*brace-0.08*impact+nodAngle*(1-bow)-Self.mealPitch*bow-0.06*chew-0.37*lift+(harness ? 0.51:0.48)*lift
 u[2].x+=Float(bump*bumpAxis.x*cos(heading3)*9)
 u[2].z+=Float(bump*bumpAxis.x*sin(heading3)*9)
 u[2].y-=Float(bump*bumpAxis.y*9)
 u[3]=v4(cos(yaw),sin(yaw),cos(pitchDown),-sin(pitchDown))
 let headTilt=0.09*hoverYaw+watch*0.13+0.09*neck+0.5*tilt-sit*0.09-groom*pawSide*0.13-nod*0.009-0.14*nap
 u[4]=v4(cos(headTilt),sin(headTilt),0)
 let flex=stretch*flight
 let radius=23+cream*5-black*4+dip*1.8+beat*0.7-4.7*flex-3*nap
 var x=0.0,y=base-30-extraHeight*0.66+dip*8-3*motion+bow*7,z = -3+motion*14+support*12
 y+=(8-y)*lift;z+=(12-z)*lift
 x+=4*sin(neck)
 u[5]=v4(x,y,z,radius)
 for j in 0..<6{
 let s=Double(j)/5
 let drift=flow[j].x*cos(heading3)+flow[j].y*sin(heading3)
 let curve=0.7*drift+sin(phase*1.28-s*3)*0.10*flight-0.24*bendAngle*s
 let reach=1.6+support*4.8+motion*(4.5+black*1.1-cream*0.55+2.7*flex)+running*(0.5+1.2*sin(stride))
 x+=sin(curve)*reach
 y+=hang*3.6+(1-motion-support)*2.85+sin(s*5-phase*1.5)*flight*motion*1.55
 z-=cos(curve)*reach
 if j%2==1{
 let k=j/2
 let archY=[1.0,9.0,26.0][k],archZ=[0.0,-14.0,-26.0][k]
 let by=y+(archY-y)*lift,bz=z+(archZ-z)*lift
 u[6+k]=v4(x,by,bz,radius)
 if k==2{y=by;z=bz}
 }
 }
 for j in 0..<2{
 let i=Double(j*2-1)
 let strike=gallop*0.75*max(0,i*sin(t*20))+pow(sin(.pi*cap((t-(j==0 ? left:right))/0.165)),2)
 let reach=i==pawSide ? groom:0
 let px=hang*4*sin(t*5+i)+i*(16+5*keys+3*flight)
 let front=stride+i*0.38
 let back=front+2.55
 let slow=walk*(1-gait.pace)
 let frontLift=slow*8*max(0,-i*cos(stride))+running*13*max(0,cos(front))
 let backLift=slow*8*max(0,i*cos(stride))+running*12*max(0,cos(back))
 let floor=grounded*(1-sit)*(1-keys)*(1-nap)
 let py=base-8+11*hang+sit*15+floor*15+strike*10+flight*(3*sin(phase+i*0.48)-5*run)-frontLift
 let pz=19+support*6+10*lift+8*keys+motion*(9+flight*20)+bow*4-slow*i*9*sin(stride)+running*16*sin(front)
 u[9+j]=v4(px+(i*8-px)*reach,py+(headY+26-py)*reach-1.5*lick,pz+(lead+28-pz)*reach)
 let fx=hang*5*sin(t*5+i)+x-4*sin(neck)+i*14
 let fy=y+radius-4+black*10-cream*5-dip*8+7*hang-backLift+walk*11+flight*(4*sin(phase+i*0.4)-motion*8)
 let plantedY=fy+(base+7-backLift-fy)*stance
 u[11+j]=v4(fx,plantedY,z+10-support*10-13*lift-motion*(16+flight*14)+slow*i*9*sin(stride)+running*15*sin(back)+sin(t*20)*i*gallop*7)
 }
 if hangingRest>0{
 // Keep the back attachment fixed while alternating little paw curls.
 for j in 9...12{
 let side=j%2==1 ? -1.0:1.0
 let cycle=(hookClock+Double(j-9)*2.1).truncatingRemainder(dividingBy:8.4)
 let curl=hangingRest*(1-hookSleep)*(1-groom)*pow(sin(.pi*cap(cycle/1.25)),2)
 u[j].y-=Float((j<11 ? 13:8)*curl)
 u[j].x+=Float(side*(1.7*hangingRest*sin(hookClock*2.7+side)-4*curl))
 u[j].z+=Float(6*curl)
 }
 u[5].w+=Float(hangingRest*0.6*breath)
 }
 if harness && groom>0{
 // Follow the lifted muzzle in the hanging pose.
 let j=pawSide<0 ? 9:10
 let tip=u[2]+v4(pawSide*10,25-3*lick,32+2*lick)
 u[j]+=(tip-u[j])*Float(groom)
 }
 // Flex the back as the hind feet gather, then reach forward before landing.
 if bound>0{
 let reach=Float(bound*extensionWave)
 let pitch=Float(bound*sin(stride-2*Double.pi*0.37))
 for j in 5...8{
 let along=Float(j-5)/3
 u[j].z+=(0.5-along)*13*reach
 u[j].y+=(1-2*along)*5*pitch-6*sin(.pi*along)*max(0,-reach)
 }
 u[2].z+=9*reach
 u[2].y+=5*pitch
 y=Double(u[8].y);z=Double(u[8].z)
 }
 // Each planted foot travels opposite translation and torso rotation.
 // The rear paw leads its same-side forepaw at a walk.
 if groundBlend>0.001 && !pivotActive{
 let mix=Float(groundBlend*walk*stance)
 let duty=0.59-0.18*gait.pace
 for j in 9...12{
 let front=j<11
 let side=j%2==1 ? -1.0:1.0
 let phase=stride/(2*Double.pi)+(side>0 ? 0.5:0)+(front ? 0:0.24)
 let q=phase-floor(phase)
 let swing=cap((q-duty)/(1-duty))
 let travel=q<duty ? 1-2*q/duty : 2*smooth(swing)-1
 let height=pow(sin(.pi*swing),2)*(9+6*gait.pace)
 let anchorX=side*(front ? 16.0:14.0)
 let anchorZ=front ? 19+support*6+motion*9 : z+10-support*10-motion*16
 let sx=stepSide+stepYaw*anchorZ,sz=stepForward-stepYaw*anchorX
 let scale=travel*min(1,24/max(0.01,hypot(sx,sz)))
 var goal=v4(anchorX+sx*scale,48-height,anchorZ+sz*scale)
 if gait.pace>0{
 // Paired contacts are staggered slightly, with a short airborne gap on both beats.
 let cycle=stride/(2*Double.pi)+(front ? 0.5:0)+side*0.023
 let p=cycle-floor(cycle)
 let air=cap((p-0.24)/0.76)
 let sweep=p<0.24 ? 1-2*p/0.24 : 2*smooth(air)-1
 let lift=pow(sin(.pi*air),2)
 let height=lift*(front ? 19.0:16.0)+max(0,extensionWave)*sin(.pi*air)*13
 let span=18+5*smooth((gait.speed-260)/460)
 let dz=span*max(0.55,min(1.15,stepForward/20))-stepYaw*anchorX
 let lateral=max(-12,min(12,sx))
 let center=front ? 27.0 : -28.0
 let stretch=(front ? 10.0 : -16.0)*max(0,extensionWave)*sin(.pi*air)*2
 let paw=v4(anchorX+lateral*sweep,48-height-stretch*0.08,center+dz*sweep+stretch)
 goal+=(paw-goal)*Float(smooth(gait.pace))
 }
 u[j]+=(goal-u[j])*mix
 }
 }
 // Carry the last push into flight and load both shoulders before the hips.
 if launchReach>0 || foreContact>0{
 let push=Float(launchReach),land=Float(foreContact)
 u[2].y+=5*land-8*push
 u[2].z+=6*push
 for j in 5...8{
 let rear=Float(j-5)/3
 u[j].y+=(4-10*rear)*land-(8-4*rear)*push
 u[j].z+=(1-2*rear)*4*push
 }
 for j in 9...10{
 u[j].y+=(48-u[j].y)*land-7*push
 u[j].z+=4*push
 u[j+2].y-=8*land+5*push
 }
 }
 // Keep paws on the floor. Shorten overextended steps from the shoulder or hip.
 let supportWeight=Float(stance*walk*groundBlend)
 if supportWeight>0 && !pivotActive{
 // Absorb vertical overreach through the shoulder and pelvic girdles.
 func compression(_ root:Int,_ pair:Int)->Float{
 let drop=max(u[pair].y,u[pair+1].y)-u[root].y-42
 return 4+0.5*(drop+sqrt(drop*drop+4))
 }
 let shoulders=compression(5,9),hips=compression(8,11)
 for j in 5...8{
 let rear=Float(j-5)/3
 u[j].y+=(shoulders*(1-rear)+hips*rear)*supportWeight
 }
 u[2].y+=(3+0.7*(shoulders-4))*supportWeight
 for j in 9...12{
 let front=j<11
 let root=u[front ? 5:8]
 let side:Float=j%2==1 ? -1:1
 let dx=u[j].x-root.x-side*(front ? 13:10),dz=u[j].z-root.z
 let dy=u[j].y-root.y
 let length:Float=(front ? 43:42)+Float(black)*2
 let radius=sqrt(max(64,length*length-dy*dy))
 let reach=sqrt(dx*dx+dz*dz)
 let excess=max(0,reach-radius+5)
 let trim=(excess-5*tanh(excess/5))*supportWeight/max(1,reach)
 u[j].x-=trim*dx;u[j].z-=trim*dz
 }
 }
 y=Double(u[8].y);z=Double(u[8].z)
 // During stance, counter-rotate each foot by the body's exact yaw.
 // Each swing advances to the midpoint of its next planted interval.
 if pivotActive{
 let cycles=abs(turnArc)>2.15 ? 3:(abs(turnArc)>1.05 ? 2:1)
 let slots=cycles*4
 let clock=pivotPhase*Double(slots)
 let order=turnArc>0 ? [10,12,9,11]:[9,11,10,12]
 for (index,j) in order.enumerated(){
 var planted=0.0,raised=0.0
 for cycle in 0..<cycles{
 let slot=Double(index+cycle*4)
 let q=cap(clock-slot)
 let goal=cycle==cycles-1 ? 1.0:smooth((slot+2.5)/Double(slots))
 planted+=(goal-planted)*smooth(q)
 raised+=pow(sin(.pi*q),2)
 }
 let delta=turnArc*(planted-pivotBody)
 let c=Float(cos(delta)),s=Float(sin(delta))
 let px=u[j].x,pz=u[j].z
 u[j].x=px*c+pz*s
 u[j].z=pz*c-px*s
 u[j].y-=Float(raised*min(1,abs(turnArc)*2))*(j<11 ? 13:10)
 }
 let shift=Float(sin(pivotPhase*Double(cycles)*2*Double.pi)*step*3.2)
 u[5].x+=shift;u[6].x+=shift*0.6
 }
 // Shift weight onto the planted paw and curl the other toward the chest.
 let raised=Float(pawLift*(1-upright))
 let shift=Float(weightShift*(1-upright))*(watchPaw==9 ? 1 : -1)
 // Four-beat reverse walk. Planted paws counter the torso's displacement.
 if backPhase<1{
 let body=smooth(backPhase)
 let weight=Float(sin(2*Double.pi*backPhase)*retreat)
 for (index,paw) in [11,9,12,10].enumerated(){
 let phase=cap((backPhase-Double(index)*0.22)/0.34)
 let swing=smooth(phase)
 let height=pow(sin(.pi*phase),2)
 u[paw].z+=Float((body-swing)*backDistance)
 u[paw].y-=Float(height*(paw<11 ? 11:9))
 }
 u[5].x+=weight*3
 u[6].x+=weight*2
 u[2].x+=weight*2
 }
 let backStep=Float(retreat*(0.72+0.28*cos(4*Double.pi*backPhase)))
 u[5].y+=backStep*4
 u[8].y+=backStep*6
 y+=Double(backStep)*6
 u[2].x+=shift*3
 u[6].x+=shift*3
 u[8].x+=shift*1.5
 x+=Double(shift)*1.5
 u[watchPaw].y-=raised*31
 u[watchPaw].z+=raised*13+6*sin(.pi*raised)
 u[watchPaw].x*=1-raised*raised*0.32
 u[5].x+=shift*5
 u[2].y-=Float(watch)*3+raised*2-backStep*3
 // Balance above the hind feet. The chest rises first and the wrists follow.
 if upright>0 || landDip>0{
 let up=Float(upright),dip=Float(landDip)
 let hip=(u[11].z+u[12].z)*0.5
 let floorY=(u[11].y+u[12].y)*0.5
 let lean=swats.reduce(0.0){$0+$1.side*$1.reach(t-0.06)}*upright
 let sway=Float(sin(phase*1.4))*up*2+Float(lean*cos(heading3)*6)
 u[2].z+=Float(lean*sin(heading3)*5)
 for j in 5...8{
 let rear=Float(j-5)/3
 u[j].y+=(floorY-57+33*rear-u[j].y)*up+dip*(7-5*rear)
 u[j].z+=(hip+6-7*rear-u[j].z)*up
 u[j].x+=(sway*(1-rear)-u[j].x)*up
 }
 u[2].y+=(floorY-88-u[2].y)*up+7*dip
 u[2].z+=(hip+16-u[2].z)*up
 u[2].x+=(sway-u[2].x)*up
 for j in 9...10{
 let side:Float=j==9 ? -1:1
 let paw=Float(smooth((upright-0.04)/0.96))
 u[j].x+=(side*22+sway-u[j].x)*paw
 u[j].y+=(floorY-67+side*3+Float(sin(phase*2+Double(j)))*2-u[j].y)*paw
 u[j].z+=(hip+39-u[j].z)*up+8*sin(.pi*up)
 let stroke=swats[j-9]
 let reach=stroke.reach(t)*upright
 let curl=smooth((t-stroke.start-0.13)/0.13)
 let across=stroke.side*(11+18*stroke.distance-12*curl)
 let high=15+21*stroke.height-12*curl
 // Rotate the screen-space reach into the cat's local shoulder frame.
 u[j].x+=Float(reach*(across*cos(heading3)+high*sin(cameraPitch)*sin(heading3)))
 u[j].y-=Float(reach*high*cos(cameraPitch))
 u[j].z+=Float(reach*(across*sin(heading3)-high*sin(cameraPitch)*cos(heading3)+8*(1-curl)))
 }
 x=Double(u[8].x);y=Double(u[8].y);z=Double(u[8].z)
 }
 // Load the hindquarters, lengthen the spine, then absorb weight at the shoulders.
 if crouch+extensionAir+brace+impact>0 {
 let load=Float(crouch),air=Float(extensionAir),front=Float(brace),land=Float(impact)
 u[2].y+=10*load+6*front+10*land
 u[2].z+=14*air+5*front-6*load
 for j in 5...8{
 let rear=Float(j-5)/3
 u[j].y+=load*(9+6*rear)+front*(6-17*rear)+land*(11-7*rear)
 u[j].z+=(0.5-rear)*(22*air-12*load-6*land)
 u[j].w+=2*load-2*air+land
 }
 for j in 9...10{
 u[j].y+=(48-u[j].y)*front-6*air
 u[j].z+=15*air+12*front+5*land
 u[j+2].y+=load*7-14*front+9*land
 u[j+2].z+=9*load-21*air-8*front
 }
 y=Double(u[8].y);z=Double(u[8].z)
 }
 // Spread all four paws on contact, then gather the forepaws to push up.
 if sprawl>0{
 let flat=Float(sprawl)
 let press=Float(impact)
 for j in 5...8{
 let along=Float(j-5)/3
 let floor:Float=57-u[j].w+press*1.5
 u[j].y+=(floor-u[j].y)*flat
 u[j].z+=(17-48*along-u[j].z)*flat
 u[j].w+=flat*press*1.5
 }
 u[2].y+=(23+press*2-u[2].y)*flat
 u[2].z+=(43-u[2].z)*flat
 for j in 9...12{
 let front=j<11
 let side:Float=j%2==1 ? -1:1
 let reach=front ? 42.0:38.0
 let spread=Float(smooth(sprawl))
 u[j].x+=(side*(Float(reach)+3*press)-u[j].x)*spread
 u[j].z+=((front ? 52:-59)-u[j].z)*spread
 u[j].y+=(48-u[j].y)*flat
 }
 x=Double(u[8].x);y=Double(u[8].y);z=Double(u[8].z)
 }
 // Continue the last spine segment through the rump, in model coordinates.
 let spine=u[8]-u[7]
 let rootYaw=0.46*tanh(atan2(Double(spine.x),max(0.01,-Double(spine.z)))/0.46)
 let trail=smooth(max(motion,run)*(1-sit)*(1-nap)*2.5)
 for j in 0..<12{
 let s=Double(j)/11
 let wave=sin(phase*1.56-s*5.6)*(0.3+0.52*s)
 let local=tail[j]+(0.88-2.6*s)*tanh(2.3*(tail[j]+1.32))+wave
 let segment=5.7-0.95*cap(0.25+flex*0.85)
 let freedom=smooth((s-0.24)/0.76)
 let swayAngle=0.46*sin(phase*1.32-s*3.8)+0.32*bendAngle+0.22*sin(tail[j])
 let a=rootYaw*(1-freedom)+swayAngle*freedom
 let rise=0.24+0.28*grounded+freedom*(0.26+0.32*sin(0.3+3*s-phase*0.52))
 let idle=(1-trail)*smooth((s-0.16)/0.68)
 let lateral=(1-idle)*sin(a)*cos(rise)+idle*cos(local)
 let vertical=idle*sin(local)-(1-idle)*sin(rise)
 let rear=(1-idle)*cos(a)*cos(rise)
 let norm=max(0.01,sqrt(lateral*lateral+vertical*vertical+rear*rear))
 // Compensate for torso roll so the loose tail hangs in screen gravity.
 let lag=tailSwing-s*tailVelocity*0.055
 let angle=turn-lag+0.07*sin(phase*1.4-s*3)
 let curl=1.45*exp(-s*3.6)-0.14*s*s
 let side=sin(angle)*cos(curl)
 let dx=side*cos(heading3)-sin(curl)*sin(heading3)
 let dz=side*sin(heading3)-sin(curl)*cos(heading3)
 x+=segment*((1-lift)*lateral/norm+lift*dx)
 y+=segment*((1-lift)*vertical/norm+lift*cos(angle)*cos(curl))
 z+=segment*(lift*dz-(1-lift)*rear/norm)
 if j%2==1{u[13+j/2]=v4(x,y,z)}
 }
 u[19]=v4(0,base+8,29,keys*(1-tuck))
 let palette=coats[coat]
 for (j,col) in [palette.face,palette.body,palette.hind,palette.tail,palette.ink,palette.blush].enumerated(){u[20+j]=pigment(col)}
 let blink=max(bump,nap,hookSleep*lift,groom*0.94,exp(-pow((t.truncatingRemainder(dividingBy:3.8)-3.5)/0.085,2)))
 u[26]=v4(joy,blink,drowsy,almond)
 u[27]=v4(coat==2 ? 1:0,max(chew,lick),0)
 u[28]=pigment(palette.whiskers)
 u[30]=v4(cream,black,flight,hop)
 u[31]=v4(wind.x,wind.y,t,hang)
 u[32]=v4(bumpAxis.x,bumpAxis.y,cap((t-bumpTime)/0.4),bump)
 u[33]=v4(shadowLift,spin,smooth((t-touchdown)/0.25),keys)
 u[29]=v4(cos(heading3),sin(heading3),harness ? 1:0,0)
 return u
 }
}
final class ModelView:MTKView{
 var submitted=0
 var pipe:MTLRenderPipelineState!
 var queue:MTLCommandQueue!
 weak var cat:Cat?
 override var isOpaque:Bool{false}
 override func hitTest(_ point:NSPoint)->NSView?{nil}
 func configure(_ c:Cat)throws{
 cat=c
 isPaused=true;enableSetNeedsDisplay=true
 framebufferOnly=true;colorPixelFormat = .bgra8Unorm
 clearColor=MTLClearColorMake(0,0,0,0)
 layer?.isOpaque=false;layer?.backgroundColor=NSColor.clear.cgColor
 let src=try String(contentsOf:Bundle.main.url(forResource:"Pico",withExtension:"metal")!,encoding:.utf8)
 let lib=try device!.makeLibrary(source:src,options:nil)
 let desc=MTLRenderPipelineDescriptor()
 desc.vertexFunction=lib.makeFunction(name:"petVertex");desc.fragmentFunction=lib.makeFunction(name:"pico")
 desc.colorAttachments[0].pixelFormat=colorPixelFormat
 pipe=try device!.makeRenderPipelineState(descriptor:desc)
 queue=device!.makeCommandQueue()
 }
 func render(_ pass:MTLRenderPassDescriptor,_ texture:MTLTexture,_ drawable:CAMetalDrawable?){
 guard let cat=cat,let cmd=queue.makeCommandBuffer(),let enc=cmd.makeRenderCommandEncoder(descriptor:pass) else{return}
 let uniform=cat.rig(texture.width,texture.height)
 enc.setRenderPipelineState(pipe)
 uniform.withUnsafeBytes{enc.setFragmentBytes($0.baseAddress!,length:$0.count,index:0)}
 enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
 enc.endEncoding()
 if let dr=drawable{cmd.present(dr);submitted+=1}
 cmd.commit()
 if drawable==nil{cmd.waitUntilCompleted()}
 }
 override func draw(_ rect:NSRect){
 guard pipe != nil,let pass=currentRenderPassDescriptor,let dr=currentDrawable else{return}
 render(pass,dr.texture,dr)
 }
 func sample(_ file:String){
 let rep=snapshot(640)
 try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file))
 }
 func snapshot(_ n:Int)->NSBitmapImageRep{
 let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:colorPixelFormat,width:n,height:n,mipmapped:false)
 desc.usage = .renderTarget;desc.storageMode = .shared
 let tex=device!.makeTexture(descriptor:desc)!
 let rp=MTLRenderPassDescriptor()
 rp.colorAttachments[0].texture=tex;rp.colorAttachments[0].storeAction = .store
 render(rp,tex,nil)
 let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:n*4,bitsPerPixel:32)!
 let data=rep.bitmapData!
 tex.getBytes(data,bytesPerRow:n*4,from:MTLRegionMake2D(0,0,n,n),mipmapLevel:0)
 for i in stride(from:0,to:n*n*4,by:4){let temp=data[i];data[i]=data[i+2];data[i+2]=temp}
 return rep
 }
}

extension Cat {
 // Project the top of the shoulder joint through the same rotations as Metal.
 func scruff(_ size:Double)->P{
 let u=rig(382,344)
 let p=u[6],r=u[1],h=u[29]
 let top=p.y-p.w+(harness ? -18:2)
 let anchorZ=p.z-(harness ? p.w*0.45:0)
 let x=p.x*h.x+anchorZ*h.y
 let z=anchorZ*h.x-p.x*h.y
 let y=top*r.z+z*r.w
 let depth=z*r.z-top*r.w
 let k=size*projection/180*510/Double(510-depth)
 return P(x:Double(x*r.x+y*r.y)*k,y: -Double(y*r.x-x*r.y+u[0].w)*k)
 }
 // Project the mouth at first contact, before chewing displaces the head.
 func feedingSpot(_ size:Double,_ angle:Double,_ housed:Bool)->P{
 let pitch=0.12+(housed ? 0:Self.mealTravel)*0.46
 let lip=coat==2 ? 13.3:12.1
 let surface=sqrt(32*32-lip*lip)
 let y=Self.mealY+lip*cos(Self.mealPitch)+surface*sin(Self.mealPitch)
 let forward=Self.mealZ+surface*cos(Self.mealPitch)-lip*sin(Self.mealPitch)
 let z=forward*cos(angle)
 let depth=z*cos(pitch)-y*sin(pitch)
 let scale=size/180*510/(510-depth)
 return P(x:forward*sin(angle)*scale,y: -(y*cos(pitch)+z*sin(pitch))*scale)
 }
}

extension Cat {
 // Use the same model rotation and perspective as the Metal renderer.
 func pointerZones(_ point:P,_ size:Double)->(head:Bool,paws:Bool){
 let u=rig(382,344),r=u[1],h=u[29]
 func local(_ p:V4)->P{
 let x=p.x*h.x+p.z*h.y
 let z=p.z*h.x-p.x*h.y
 let y=p.y*r.z+z*r.w
 let depth=z*r.z-p.y*r.w
 let k=size*projection/180*510/Double(510-depth)
 return P(x:point.x/k-Double(x*r.x+y*r.y),y: -point.y/k-Double(y*r.x-x*r.y+u[0].w))
 }
 let q=local(u[2])
 let head=hypot(q.x/42,(q.y+5)/38)<1
 let paws=(9...12).contains{j in
 let v=local(u[j])
 return hypot(v.x/33,v.y/22)<1
 }
 return (head,paws && !head)
 }
}

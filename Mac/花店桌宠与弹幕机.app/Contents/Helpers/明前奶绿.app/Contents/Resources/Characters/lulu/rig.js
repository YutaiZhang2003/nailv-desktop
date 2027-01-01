// Minimal player for the local, fixed-order ArtMesh subset emitted by moc.mjs.
// No external model input. The same compiled keyframes feed the preview and the film.
function openRig(buffer,blend=null) {
  const offsets=new Uint32Array(buffer,64,160)
  const ints=i=>new Int32Array(buffer,offsets[i],(offsets[i+1]-offsets[i])/4)
  const floats=i=>new Float32Array(buffer,offsets[i],(offsets[i+1]-offsets[i])/4)
  const name=(i,j)=>{
    const v=new Uint8Array(buffer,offsets[i]+j*64,64)
    return new TextDecoder().decode(v.subarray(0,v.indexOf(0)))
  }
  const counts=ints(0),n=counts[4],params=[],owner=[],keys=floats(77)
  const texture=floats(78),pos=floats(71),opacity=floats(68),base=ints(70)
  const vertices=new Float32Array(counts[15]/2*5)
  const indices=new Uint16Array(counts[16])
  const triangles=new Uint16Array(buffer,offsets[79],indices.length)
  const rows=[], defaults={}
  for(let i=0;i<counts[5];i++){
    const id=name(50,i)
    params.push(id);defaults[id]=floats(53)[i]
    for(let b=0;b<ints(57)[i];b++)owner[ints(56)[i]+b]=id
  }
  for(let j=0;j<n;j++){
    const nv=ints(43)[j],start=ints(44)[j]/2,from=ints(45)[j],ni=ints(46)[j]
    const b=ints(34)[j],axes=[]
    let stride=1
    for(let a=0;a<ints(74)[b];a++){
      const binding=ints(72)[ints(73)[b]+a],k=ints(75)[binding],len=ints(76)[binding]
      axes.push({key:owner[binding],values:keys.subarray(k,k+len),stride})
      stride*=len
    }
    for(let i=start;i<start+nv;i++){
      vertices[5*i+2]=texture[2*i]; vertices[5*i+3]=texture[2*i+1]
    }
    for(let i=from;i<from+ni;i++)indices[i]=triangles[i]+start
    const id=name(33,j)
    // In LuluDaily the last six jacket fields are additive displacements
    // from balance(). Keep the breath/turn grid for the nonlinear torso fit.
    // Evaluating 4 base poses and 6 offsets avoids summing 256 float32
    // positions, which made even the stationary shoes drift by round-off.
    const garment=id==='ArtMeshUniform'&&axes.map(a=>a.key).join(',')===
      'ParamBreath,ParamBodyAngleX,ParamWeight,ParamShoulder,ParamHem,ParamClavicleR,ParamClavicleL,ParamGather'
    rows.push({id,first:ints(35)[j],nv,start,from,ni,axes,garment})
  }
  const frames=new Uint32Array(256),weights=new Float64Array(256)
  // The desktop adapter can blend all weighted positions in one native call.
  // Keep the exact same key snapping, garment offsets and ordering in both hosts.
  const batch=typeof blend==='function'?new Float64Array(n*(4+2*frames.length)):null
  function evaluate(p) {
    let cursor=0
    for(const row of rows){
      let count=1
      frames[0]=row.first;weights[0]=1
      let offsetWeight=0
      for(const {key,values,stride} of row.axes){
        const v=p[key]??defaults[key]
        let lo=0
        while(lo+2<values.length && v>values[lo+1])lo++
        // Cubism snaps within 0.01 parameter units of an authored key.
        const f=v-values[lo]<.01?0:values[lo+1]-v<.01?1:(v-values[lo])/(values[lo+1]-values[lo])
        if(row.garment&&stride>=4){
          if(f>0){
            frames[count]=row.first+stride
            weights[count++]=f
            offsetWeight+=f
          }
          continue
        }
        for(let j=0;j<count;j++){
          frames[j]+=stride*lo
          if(f===1)frames[j]+=stride
          else if(f>0){
            frames[j+count]=frames[j]+stride
            weights[j+count]=weights[j]*f; weights[j]*=1-f
          }
        }
        if(f>0&&f<1)count*=2
      }
      if(offsetWeight){
        frames[count]=row.first
        weights[count++]=-offsetWeight
      }
      const start=row.start*5,end=start+row.nv*5
      if(batch){
        batch[cursor++]=start;batch[cursor++]=end;batch[cursor++]=count
        let alpha=0
        for(let j=0;j<count;j++){
          const f=frames[j],w=weights[j]
          alpha+=w*opacity[f]
          batch[cursor++]=offsets[71]/4+base[f]
          batch[cursor++]=w
        }
        batch[cursor++]=alpha
        continue
      }
      let alpha=0
      for(let k=start;k<end;k+=5)vertices[k]=vertices[k+1]=0
      for(let j=0;j<count;j++){
        const f=frames[j],w=weights[j]
        alpha+=w*opacity[f]
        for(let k=start,r=base[f];k<end;k+=5,r+=2){
          vertices[k]+=w*pos[r];vertices[k+1]+=w*pos[r+1]
        }
      }
      for(let k=start;k<end;k+=5)vertices[k+4]=alpha
    }
    if(batch&&!blend(batch.subarray(0,cursor),vertices))throw Error("Invalid mesh batch")
    return vertices
  }
  return {vertices,indices,rows,params,defaults,evaluate}
}

// Bilinear, premultiplied-alpha rasterizer for offline rendering and machines without WebGL.
// Each shared edge is drawn only once by using the top-left rule.
function rasterizer(model,tex,size) {
  const v=model.vertices
  const points=new Float32Array(v.length)
  const include=(x,y)=>y<0||(y===0&&x>0)
  return function draw(dst,w,h,scale=w/880,cx=440,cy=770){
    const ix=model.indices
    for(let j=0;j<v.length;j+=5){
      points[j]=w/2+(v[j]*1540+440-cx)*scale
      points[j+1]=h/2+(v[j+1]*1540+770-cy)*scale
      points[j+2]=v[j+2]*size-.5;points[j+3]=v[j+3]*size-.5
    }
    for(let i=0;i<ix.length;i+=3){
      const a=ix[i]*5,b=ix[i+1]*5,c=ix[i+2]*5
      const alpha=v[a+4]
      if(alpha<.001)continue
      const ax=points[a],ay=points[a+1],bx=points[b],by=points[b+1],cx=points[c],cy=points[c+1]
      const x0=Math.max(0,Math.floor(Math.min(ax,bx,cx))), x1=Math.min(w,Math.ceil(Math.max(ax,bx,cx)))
      const y0=Math.max(0,Math.floor(Math.min(ay,by,cy))), y1=Math.min(h,Math.ceil(Math.max(ay,by,cy)))
      const dx=bx-ax,dy=by-ay,ex=cx-ax,ey=cy-ay,det=dx*ey-dy*ex
      if(det<1e-7)continue
      const top=include(dx,dy),left=include(-ex,-ey),right=include(cx-bx,cy-by)
      for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
        const px=x+.5-ax,py=y+.5-ay,Q=px*ey-py*ex,R=py*dx-px*dy,S=(cx-bx)*(y+.5-by)-(cy-by)*(x+.5-bx)
        if(Q<0||R<0||S<0||(!Q&&!left)||(!R&&!top)||(!S&&!right))continue
        const q=Q/det,r=R/det,s=1-r-q
        const u=s*points[a+2]+q*points[b+2]+r*points[c+2]
        const t=s*points[a+3]+q*points[b+3]+r*points[c+3]
        const uu=u|0,vv=t|0,fx=u-uu,fy=t-vv
        const k=4*(uu+vv*size),g=k+4*size,o=4*(x+y*w)
        const a0=(1-fx)*(1-fy)*tex[k+3],a1=fx*(1-fy)*tex[k+7],a2=(1-fx)*fy*tex[g+3],a3=fx*fy*tex[g+7]
        const coverage=a0+a1+a2+a3
        if(coverage<.01)continue
        const back=dst[o+3]*(1-alpha*coverage/255),out=coverage*alpha+back
        for(let n=0;n<3;n++)
          dst[o+n]=(alpha*(a0*tex[k+n]+a1*tex[k+4+n]+a2*tex[g+n]+a3*tex[g+4+n])+dst[o+n]*back)/out
        dst[o+3]=out
      }
    }
  }
}
// Positive Y looks up. The same controller produces the portable motion track,
// the pointer-driven browser pose, and the deterministic star demonstration.
const duration=16
const clamp=(x,a=-1,b=1)=>Math.min(b,Math.max(a,x))
const mix=(a,b,t)=>a+(b-a)*t
function ease(a,b,x) {
  const t=clamp((x-a)/(b-a),0,1)
  return t*t*t*(10-15*t+6*t*t)
}
const wave=(t,n,p=0)=>Math.sin(2*Math.PI*t*n/duration+p)
const blinkCenters=[1.48,4.86,5.22,8.95,12.11,15.03]
function closeAt(t,half=false) {
  // Faster downstroke, a brief contact, then a soft, slightly longer release.
  return ease(-.103,-.006,t)*ease(.173,.021,t)*(half?.79:1)
}
function closure(t,forced) {
  let value=closeAt(forced)
  for(const center of blinkCenters)
    value=Math.max(value,closeAt(t-center,center===5.22))
  return value
}
function breath(t) {
  const phase=2*Math.PI*t/4+.16*wave(t,1,-.6)+.065*wave(t,2,.48)
  return .5+(.416+.031*wave(t,1,.25))*(Math.sin(phase)+.134*Math.sin(2*phase+.5))
}

// Exact damped response to a step. Frequencies are measured per second,
// independent of display refresh rate. Secondary motion uses the residual.
class Spring {
  x=0; v=0
  step(target,dt,f,damping=1) {
    const k=damping*f, w=f*Math.sqrt(1-damping*damping), d=Math.exp(-k*dt)
    const c=Math.cos(w*dt),s=w<1e-7?dt:Math.sin(w*dt)/w,offset=this.x-target
    this.x=target+d*(offset*c+(this.v+k*offset)*s)
    this.v=d*(this.v*c-s*(f*f*offset+k*this.v))
    return this.x
  }
}

class Companion {
  gx=new Spring(); gy=new Spring(); yaw=new Spring(); pitch=new Spring()
  torso=new Spring(); front=new Spring(); ends=new Spring(); jewel=new Spring()
  weight=new Spring(); tilt=new Spring()
  time=0; lastBlink=-1
  // Shift from the hips, let the head follow, then settle on both feet.
  // Count only free idle time. Authored actions and the portable 16 s loop
  // never start a new shift. Springs soften interruptions without a snap.
  shiftTime=-7.6; shiftCount=0
  shift(dt,enabled){
    if(dt>0){
      if(enabled)this.shiftTime+=dt
      if(this.shiftTime>=2.7||(!enabled&&this.shiftTime>=0)){
        this.shiftTime=-[24,33,27,31][this.shiftCount%4]
        this.shiftCount++
      }else if(!enabled)this.shiftTime=Math.min(-6,this.shiftTime)
    }
    const t=this.shiftTime
    if(t<0)return 0
    const direction=this.shiftCount%2===0?1:-1
    const arc=ease(0,.67,t)-1.57*ease(.72,1.61,t)+.57*ease(1.61,2.52,t)
    return direction*arc
  }
  blink() { this.lastBlink=this.time+.104 }
  step(dt,aimX=0,aimY=0,allowShift=false) {
    this.time+=dt
    const t=this.time%duration, forced=this.time-this.lastBlink
    const gx=this.gx.step(aimX,dt,39), gy=this.gy.step(aimY,dt,37)
    const turn=this.yaw.step(aimX,dt,9.1,.94), nod=this.pitch.step(aimY,dt,8.4,.96)
    const settle=this.torso.step(turn,dt,6.5,.89)
    const b=breath(t), ebb=breath(t-.26)-.5
    const shift=this.weight.step(this.shift(dt,allowShift),dt,16,.97)
    const follow=this.tilt.step(shift,dt,12,.85)
    const roll=.76*wave(t,2,.52)+.29*wave(t,3,.5)-2.55*turn-1.65*follow
    const x=16*turn+1.7*wave(t,2,-.1)+.47*wave(t,5)
    const y=11.7*nod+1.08*wave(t,4,-.95)+.42*wave(t,1)
    const lean=2.7*settle+.65*wave(t,2,-.2)+2.5*shift
    const eyeX=clamp(gx*1.21-.32*turn)
    const eyeY=clamp(gy*1.08-.33*nod)
    const lid=1-.122*Math.max(0,-eyeY)
    const pivot=.47*turn-.11*roll+.10*lean
    const fringe=this.front.step(pivot,dt,14.5,.67)-pivot
    const sides=this.ends.step(pivot,dt,10.2,.6)-pivot
    const jewel=this.jewel.step(lean,dt,11.9,.47)-lean
    return {
      ParamAngleX:x, ParamAngleY:y, ParamAngleZ:roll, ParamBodyAngleX:lean, ParamBreath:b,
      ParamEyeBallX:eyeX, ParamEyeBallY:eyeY,
      ParamEyeROpen:lid*(1-closure(t,forced)), ParamEyeLOpen:lid*(1-closure(t-.006,forced-.006)),
      ParamHairFront:clamp(fringe*1.85+.115*ebb-.055*roll),
      ParamHairSide:clamp(sides*1.36+.19*ebb-.06*roll),
      ParamPendant:clamp(jewel*.46+.073*wave(t,4,-.34)-.033*lean),
      ParamSleeveR:.255*ebb-.038*lean+.025*wave(t,3),
      ParamSleeveL:.245*(breath(t-.31)-.5)+.038*lean-.021*wave(t,3)
    }
  }
}

function aim(dx,dy,height){
  const divisor=Math.hypot(dx,dy,Math.max(80,height*.39))
  return [dx/divisor,-dy/divisor]
}
// Star positions in the same logical coordinate space as the model.
// Stays clear of the silhouette and is displayed only for guided playback.
const route=[
  [0,0,0,0],[.25,0,0,0],[.79,.39,-.12,1],[1.96,.404,-.14,1],
  [2.74,.40,.19,1],[3.47,.405,.21,1],[4.42,0,0,0],[4.8,0,0,0],
  [5.51,-.416,.028,1],[6.30,-.415,.016,1],[7.20,-.391,-.20,1],[8.12,-.4,-.18,1],
  [8.94,0,0,0],[9.32,0,0,0],[10.09,.386,.11,1],[11.07,.39,.14,1],
  [11.88,0,0,0],[12.15,0,0,0],[12.88,-.401,.17,1],[13.7,-.395,.13,1],
  [14.56,0,0,0],[16,0,0,0]
]
function star(t) {
  t=t%duration
  const j=route.findIndex(row=>row[0]>t),a=route[j-1],b=route[j]
  const f=ease(a[0],b[0],t),intensity=mix(a[3],b[3],f)
  const x=mix(a[3]?a[1]:b[1],b[3]?b[1]:a[1],f)
  const y=mix(a[3]?a[2]:b[2],b[3]?b[2]:a[2],f)
  return {x,y,intensity,aim:aim(x*800,y*800,800).map(n=>n*intensity)}
}

// Warm up the springs over one cycle before sampling a repeating motion.
function sequence(fps,showStar=false) {
  const ctrl=new Companion(),frames=[],steps=fps*duration
  for(let f=-steps;f<=steps;f++){
    const t=f/fps,point=star(t+duration)
    const pose=ctrl.step(f===-steps?0:1/fps,...(showStar?point.aim:[0,0]))
    if(f>=0)frames.push(pose)
  }
  frames[steps]={...frames[0]}
  return frames
}
// Every viewer (including film.mjs) evaluates the exported linear curves.
// Binary search per track also supports dragging the scrubber backwards.
function sample(motion,seconds) {
  const result={}
  for(const curve of motion.Curves){
    const k=curve.Segments
    let lo=0,hi=(k.length-2)/3
    while(hi-lo>1){
      const mid=(lo+hi)>>1
      if(k[3*mid]<=seconds)lo=mid
      else hi=mid
    }
    const a=lo*3,b=hi*3,f=Math.min(1,Math.max(0,(seconds-k[a])/(k[b]-k[a])))
    result[curve.Id]=k[a+1]+(k[b+1]-k[a+1])*f
  }
  return result
}
// A manual change of action can happen midway through any turn. Bring the
// current pose back to neutral around the actual exported shoulder, elbow and
// cuff. Interpolating vertices directly collapses a sleeve during a half-turn.
function returnPhase(f){
  const u=Math.min(1,f/.85)
  // Keep the fingers folded for the first part of the return.
  const fade=Math.max(0,Math.min(1,(f-.85)/.15))
  return {k:u*u*(3-2*u),lift:1-fade*fade*(3-2*fade)}
}
// Both sleeve heads are sewn to the midpoint of a garment edge. Read
// the moving jacket after pose blending, including the live idle breath.
function jacketSeam(model,tag){
  const uniform=model.rows.find(m=>m.id==='ArtMeshUniform')
  const j=5*(uniform.start+8*21+(tag==='R'?3:16)),v=model.vertices
  return [(v[j]+v[j+5])/2,(v[j+1]+v[j+6])/2]
}
function returnArms(model,item,start){
  const v=model.vertices,source=v.slice(),target=model.evaluate({}).slice()
  v.set(source)
  const {sin,cos,atan2,PI}=Math
  const saved=new Float32Array(v.length)
  const center=(a,m,row)=>[0,1].map(k=>{
    const j=5*(m.start+2*row)+k
    return (a[j]+a[j+5])/2
  })
  const rotation=(m,near=0)=>{
    const i=5*m.start
    const angle=a=>atan2(a[i+6]-a[i+1],a[i+5]-a[i])
    const d=angle(target)-angle(source)-near
    return near+atan2(sin(d),cos(d))
  }
  function part(m,base,row,angle,pivot=points=>center(points,base,row)){
    const from=pivot(source)
    // Align local axes first. Then the interpolation only accounts for depth.
    return (origin,k,shape=k,arc=0)=>{
      const to=pivot(target)
      const a=(1-shape)*cos(k*angle+arc),b=(1-shape)*sin(k*angle+arc)
      const c=shape*cos((k-1)*angle+arc),d=shape*sin((k-1)*angle+arc)
      for(let i=5*m.start;i<5*(m.start+m.nv);i+=5){
        const x=source[i]-from[0],y=source[i+1]-from[1]
        const u=target[i]-to[0],w=target[i+1]-to[1]
        v[i]=origin[0]+a*x-b*y+c*u-d*w
        v[i+1]=origin[1]+b*x+a*y+d*u+c*w
      }
    }
  }
  const active=[]
  // When the palms meet or the index taps the mic, lowering both arms
  // straight away sweeps the fingertips into the opposite hand. Ease
  // the elbows out first, fading the detour for already separated hands.
  const tap=item.id==='TestMic',song=item.id==='Chorus'
  const mic=tap||song,gift=item.id==='Heart'||item.id==='Reply'
  const wristX=tag=>center(source,model.rows.find(m=>m.id==='ArtMeshForearm'+tag),1)[0]
  // Allow for the grille as well as the fingers, in atlas pixels.
  const gap=mic||gift?1540*Math.abs(wristX('L')-wristX('R')):Infinity
  const close=Math.min(1,Math.max(0,mic?(310-gap)/58:(224-gap)/48))
  const ace=item.id==='P90Ace'
  const gun=ace&&model.rows.find(m=>m.id==='ArtMeshAceP90')
  const seat=gun&&source[gun.start*5+4]>.001?jacketSeam(model,'R'):null
  const unEase=x=>.5+sin(Math.asin(2*x-1)/3)
  const release=.11,startSwing=unEase(release)
  const fadeGrip=k=>{const a=Math.min(1,k/release);return a*a*(3-2*a)}
  for(const tag of ['R','L']){
    const mesh=name=>model.rows.find(m=>m.id==='ArtMesh'+name+tag)
    const up=mesh('Upper'),lo=mesh('Forearm')
    const s=center(source,up,1)
    const cap=item.id==='Clever'?mesh('Elbow'):null
    const end=up.nv/2-2
    const a=center(source,up,end)
    const seam=jacketSeam(model,tag)
    const swing=rotation(up),upper=part(up,up,1,swing)
    // The two V signs straddle the half-turn. Pick the same inward
    // sweep for both sides even when only one wrist has finished turning.
    const inward=item.id==='DoubleV'?(tag==='R'?1:-1)*PI/2:0
    const angle=rotation(lo,inward)
    const lower=part(lo,up,end,angle)
    // The wrist and rib move together. Interpolate that translation over
    // the flexible rows by their fixed texture coordinates, down to zero
    // at the elbow. The two cap rows stay sewn to the upper sleeve.
    const rib=source[5*(lo.start+4)+3],jointUV=source[5*(lo.start+6)+3]
    const band=Array.from({length:lo.nv},(_,j)=>
      Math.max(0,Math.min(1,(jointUV-source[5*(lo.start+j)+3])/(jointUV-rib))))
    const wrist=center(source,lo,1)
    const span=1540*Math.hypot(wrist[0]-a[0],wrist[1]-a[1])
    const room=Math.max(0,Math.min(1,(span-75)/65))
    const palm=rotation(mesh('Hand'),angle)
    const fingers=['Hand','Little','Ring','Middle','Index','Thumb'].map(mesh)
    // A thumb turning out from the palm can cross its own base. Swing
    // around the knuckle, keeping the base itself in the wrist frame.
    function releaseThumb(m){
      const swing=rotation(m,palm),place=part(m,lo,1,palm)
      const root=points=>{
        const a=center(points,m,1),b=center(points,m,2)
        return a.map((x,j)=>x+(b[j]-x)*30/42)
      }
      const rotate=part(m,m,1,swing,root)
      return (w,k,shape)=>{
        place(w,k,shape)
        rotate(root(v),k,shape)
      }
    }
    const hands=fingers.map(m=>m===fingers[5]?releaseThumb(m):part(m,lo,1,palm))
    // Across a wrist turn the index and little finger trade sides.
    // Replay the authored hand locally instead of blending through a
    // second, oppositely oriented hand. Only the wrist follows the cut.
    const phase=item.handPhases?.[tag]
    const skins=['HandBack','PointPalm','SoftBack']
    const surfaces=skins.map(mesh),grip=[...fingers,...surfaces]
    // PointPalm is only a crease. Replaying the lift here would snap
    // the halfway-open wave back into a fully curled pointing hand.
    const rolling=phase&&[mesh('HandBack'),mesh('SoftBack')].some(m=>source[5*m.start+4]>0)
    const cuff=5*(lo.start+2)
    const zoom=1540*Math.hypot(source[cuff+5]-source[cuff],source[cuff+6]-source[cuff+1])/(172*.96)
    function rollHand(w,k){
      const [lift,hold,drop,end]=phase
      const raised=Math.max(0,Math.min(1,(start-lift)/(hold-lift),(end-start)/(end-drop)))
      // Keep the curl uniform within the shorter cut. Both the return
      // and the baked beat are eased, as are the individual joints.
      const open=raised*raised*(3-2*raised)*(1-unEase(k))
      // In TestMic the hand opens to listen. Sample the lift to avoid
      // reopening it on the way back to rest.
      const time=tag==='L'&&item.id==='TestMic'
        ?lift+(hold-lift)*unEase(open):end-(end-drop)*unEase(open)
      // The reaching index in Catch starts nearer to the lens.
      const size=1+1.25*Math.max(0,zoom-1)*Math.max(0,1-2*k)
      saved.set(v)
      const i=5*grip[0].start
      const bearing=a=>atan2(a[i+6]-a[i+1],a[i+5]-a[i])
      const p=model.evaluate({ParamAction:item.i,ParamBeat:100*time/item.seconds})
      const r=bearing(saved)-bearing(p),c=size*cos(r),s=size*sin(r),pin=center(p,lo,1)
      for(const m of grip)for(let j=5*m.start;j<5*(m.start+m.nv);j+=5){
        const x=p[j]-pin[0],y=p[j+1]-pin[1]
        saved[j]=w[0]+c*x-s*y
        saved[j+1]=w[1]+s*x+c*y
        saved[j+4]=p[j+4]
      }
      v.set(saved)
    }
    // A reach can be interrupted at full extension. Bring the additional
    // surfaces back around the same wrist as the hand and the sleeve.
    const boxed=source[mesh('Knuckles').start*5+4]
    const faces=[['Opening',angle],['Knuckles',palm],['Lip',angle],['Offering',palm],...(ace?[['AceGrip',0]]:[]),
      ...skins.map(name=>[name,palm])].map(([name,spin])=>{
      const m=mesh(name),alpha=source[m.start*5+4]
      const place=part(m,lo,1,spin)
      return (w,k,fade)=>{
        // The back of the hand stays flush with the palm until it turns.
        // Surfaces closer to the lens lose their magnification earlier.
        if(name==='AceGrip'&&fade<1){
          // Keep the wrapped fingers on this wrist while the stock fades.
          for(let i=m.start*5;i<(m.start+m.nv)*5;i+=5){
            v[i]=source[i]+w[0]-wrist[0];v[i+1]=source[i+1]+w[1]-wrist[1]
          }
        }else place(w,k,skins.includes(name)?k:k*(2-k))
        for(let i=m.start;i<m.start+m.nv;i++)v[5*i+4]=alpha*(1-fade)
      }
    })
    const holdingMic=mic&&tag==='R'
    const swingOut=tap?(tag==='L'?-.46:.22):(tag==='L'?-.17:.17)
    active.push((k,fadeTime,shift)=>{
      // Let the free hand clear the mic first. Singing needs only the
      // stagger. A tap or a gift also needs a short arc at the elbow.
      if(holdingMic)k-=(song?.55:.83)*close*k*(1-k)
      const joint=jacketSeam(model,tag).map((x,i)=>x+(s[i]-seam[i])*(1-k))
      const parting=tap?close*10.5*fadeTime*(1-fadeTime)**3
        :gift?close*15*fadeTime*(1-fadeTime)**5:0
      upper(joint,k,k,swingOut*parting)
      // Swing about the live socket. The elbow and every row of knit
      // travel along the same arc, even after interrupting a high V.
      // A broad reach folds in towards the chest on the way down.
      // Shorten the projection of the upper arm before the wrist crosses
      // the outside of the arc. Leave both rounded end caps full size.
      const tip=center(v,up,end),arc=sin(PI*k)**2
      const fold=.21*arc*(1.38-.76*k)*Math.min(1,Math.abs(swing)/1.1)
      for(let i=2;i<=end+1;i++){
        const weight=fold*Math.min(1,(i-1)/(end-1))
        for(let j=0;j<2;j++){
          const at=5*(up.start+2*i)+j
          v[at]+=weight*(joint[j]-tip[j]);v[at+5]+=weight*(joint[j]-tip[j])
        }
      }
      // Keep the exposed part of the sleeve on the same moving elbow
      // until the arms have separated and the placket is in front again.
      if(cap){
        const fade=Math.min(1,k/.28),alpha=source[5*cap.start+4]*(1-fade*fade*(3-2*fade))
        for(let j=0;j<cap.nv;j++){
          const i=5*(cap.start+j),p=5*(up.start+up.nv-cap.nv+j)
          v[i]=v[p];v[i+1]=v[p+1];v[i+4]=alpha
        }
      }
      const e=center(v,up,end)
      lower(e,k)
      // Let the forearm turn towards the viewer, keeping the cuff band rigid.
      const w=center(v,lo,1),depth=.24*room*arc*Math.min(1,Math.abs(angle)/2)+parting*(tap?.105:.08)
      const d=w.map((a,j)=>depth*(e[j]-a))
      if(shift&&tag==='L'&&k<.09)for(let j=0;j<2;j++)
        d[j]+=(shift[j]-(joint[j]-s[j]))*(1-k/.09)
      for(let i=0;i<lo.nv;i++){
        const at=5*(lo.start+i)
        v[at]+=band[i]*d[0];v[at+1]+=band[i]*d[1]
      }
      const jointWrist=center(v,lo,1)
      // Keep the grille upright while the tapping index pulls back.
      const turn=holdingMic&&tap?k*(1-.8*close*(1-k)):k
      for(const hand of hands)hand(jointWrist,turn,k*(1-boxed*(1-k)))
      // The palm turns edge-on late in a cupped return. Keep the raised
      // view until the curled fingers have rotated under it.
      const f=Math.max(0,Math.min(1,gift?(k-.613)/.08:(k-.408)/.114))
      const fade=ace?fadeGrip(fadeTime):f*f*(3-2*f)
      for(const face of faces)face(jointWrist,k,fade)
      if(rolling&&k>0&&k<1)return rollHand(jointWrist,k)
      const show=gift?Math.min(1,fade*2):fade
      for(const m of fingers)if(source[5*m.start+4]!==1){
        for(let i=m.start;i<m.start+m.nv;i++)v[5*i+4]=source[5*i+4]*(1-show)+show
      }
    })
  }
  const accents=model.rows.filter(m=>/^ArtMesh(Star|Pop|Heart|Steam|Sweat|Idea|Gleam[RL]|AceP90|AceFlash|AceBanner|AcePip[0-4])$/.test(m.id))
  return (k,opacity,resting)=>{
    // Aim for this frame's breathing pose. The shoulder already follows
    // the jacket, so each segment needs its live offset from that joint.
    if(resting&&k>0){
      saved.set(v)
      target.set(model.evaluate(resting))
      v.set(saved)
    }
    // A cut can land on a shot. Let the braced prop fade on the moving
    // seam before swinging the two arms independently towards idle.
    const shift=seat&&jacketSeam(model,'R').map((x,i)=>x-seat[i])
    const phase=seat?Math.max(0,(unEase(k)-startSwing)/(1-startSwing)):0
    const swing=seat?phase*phase*(3-2*phase):k
    for(const move of active)move(swing,k,shift)
    for(const m of accents){
      const held=ace&&/^ArtMeshAce(P90|Flash)$/.test(m.id)
      const alpha=held?Math.min(opacity,1-fadeGrip(k)):opacity
      for(let i=m.start;i<m.start+m.nv;i++){
        if(held&&shift&&alpha>0){
          v[5*i]=source[5*i]+shift[0];v[5*i+1]=source[5*i+1]+shift[1]
        }
        v[5*i+4]*=alpha
      }
    }
  }
}
// Scene artwork is drawn in the same transparent 880 × 1540 window as
// the character. Pass 0 behind Lulu, 1 behind the fingers and 2 above them.
// Read the posed palm in stage pixels. Its source tile spans (-38,-54)
// to (38,18), with the wrist at (0,0).
function handPoint(model,side,x=0,y=-26){
  const first=model.rows.find(m=>m.id==='ArtMeshHand'+side).start*5,v=model.vertices
  return [0,1].map(d=>{
    const j=first+d
    return (d?770:440)+1540*(v[j]+(x+38)*(v[j+5]-v[j])/76+(y+54)*(v[j+10]-v[j])/72)
  })
}
function handTilt(model,side){
  const [x,y]=handPoint(model,side,0,0),[u,v]=handPoint(model,side,0,-36)
  return Math.atan2(u-x,y-v)
}
// The shaft stays at a fixed angle to the palm, including during a return.
const micOffset=48*Math.PI/180
// The grip is the pivot. Positive distances travel down the shaft and
// towards the lens. Each cross-section has its own depth and ellipse.
const micReach=36
const micShape=(()=>{
  const pitch=46*Math.PI/180,near=Math.sin(pitch),down=Math.cos(pitch)
  function section(d,r){
    const scale=.9/(1-d*.9*near/565)
    return {y:d*down*scale,r:r*scale,ry:r*scale*near}
  }
  const head=section(-108,40)
  return {near,down,head,neck:section(-59,20),band:section(53,18.5),rim:section(65,18.5),end:section(82,18)}
})()
function microphone(model){
  const [x,y]=handPoint(model,'R',0,-micReach)
  const tilt=handTilt(model,'R')-micOffset,{y:dy,r}=micShape.head
  return {x,y,tilt,grille:[x-dy*Math.sin(tilt),y+dy*Math.cos(tilt)],radius:r}
}
const lightOffset=37*Math.PI/180
function lightStick(model,side){
  const [x,y]=handPoint(model,side,0,-41)
  return {x,y,tilt:handTilt(model,side)+(side==='R'?-lightOffset:lightOffset)}
}
// Wrist angle in degrees, and centre-to-wrist distance. R is screen left.
const padAngle=70,gripSpan=148
const padBeats={R:[1.13,1.75,2.34,2.82,3.3,3.74],L:[1.42,2.05,2.59,3.04,3.52,3.74]}
function padInput(t){
  const pulse=b=>{
    const u=Math.max(0,1-Math.abs(t-b)/.151)
    return u*u*(3-2*u)
  }
  const right=padBeats.R.map(pulse),left=padBeats.L.map(pulse)
  const sum=values=>values.reduce((a,b)=>a+b,0)
  return {R:sum(right),L:sum(left),steer:sum(left.map((v,i)=>v*(i%2?-7:7)))}
}
function wristFrame(model){
  const [x,y]=handPoint(model,'R',0,0),[u,v]=handPoint(model,'L',0,0)
  return {x:(x+u)/2,y:(y+v)/2,tilt:Math.atan2(v-y,u-x)}
}
// The upturned palm uses a 3 × 3 grid on (-24,-46)..(80,28).
// Read the front finger pads in the live mesh, including a manual return.
function palmRest(model){
  const u=3*(57+24)/104-2,v=3*(-5+46)/74-1
  const point=tag=>{
    const k=5*(model.rows.find(m=>m.id==='ArtMeshOffering'+tag).start+6),a=model.vertices
    return [0,1].map(d=>{const i=k+d
      return 1540*(a[i]*(1-u-v)+a[i+5]*u+a[i+20]*v)+(d?770:440)
    })
  }
  const a=point('R'),b=point('L')
  return [(a[0]+b[0])/2,(a[1]+b[1])/2]
}
function layers(model,grip=''){
  const {indices,rows}=model
  const start=name=>rows.find(m=>m.id==='ArtMesh'+name).from
  const at=start('LittleR')
  if(!grip)return [indices.subarray(0,at),indices.subarray(at)].map(indices=>({...model,indices}))
  if(grip==='pad'||grip==='lights'){
    // Both thumbs are on the far side. A cylinder also passes in
    // front of the palm and cuff, exposing the tip of its handle.
    const behind=[...indices.subarray(0,at)],front=[]
    for(const tag of ['R','L']){
      const [little,palm,thumb,cuff]=['Little','Hand','Thumb','Forearm'].map(id=>start(id+tag))
      const end=tag==='R'?start('LittleL'):indices.length
      if(grip==='lights'){
        const sleeveEnd=cuff+rows.find(m=>m.from===cuff).ni
        behind.push(...indices.subarray(palm,sleeveEnd))
        front.push(...indices.subarray(little,palm),...indices.subarray(sleeveEnd,end))
      }else{
        behind.push(...indices.subarray(thumb,cuff))
        front.push(...indices.subarray(palm,thumb),...indices.subarray(little,palm),...indices.subarray(cuff,end))
      }
    }
    return [behind,front].map(ix=>({...model,indices:Uint16Array.from(ix)}))
  }
  // Keep the palm, opposing thumb and cuff behind the mic. The four
  // curled fingers and the free hand pass in front of it.
  const palm=start('HandR'),left=start('LittleL')
  return [[...indices.subarray(0,at),...indices.subarray(palm,left)],
          [...indices.subarray(at,palm),...indices.subarray(left)]]
    .map(ix=>({...model,indices:Uint16Array.from(ix)}))
}
// When the hand turns edge on, the order of the index and little finger
// reverses in the palm's coordinate system. Use the actual posed hand so
// scrubbing and interrupted returns have the same occlusion as playback.
function sceneLayers(model,prepare){
  const regular=layers(model).map(prepare),grip=layers(model,'mic').map(prepare)
  const pad=layers(model,'pad').map(prepare),lights=layers(model,'lights').map(prepare)
  const poses={LastLife:pad,Sleepy:pad,Reply:pad,TestMic:grip,Chorus:grip,Lights:lights}
  const index=name=>model.rows.find(m=>m.id==='ArtMesh'+name+'R').start*5
  const finger=index('Index'),little=index('Little'),palm=index('Hand'),v=model.vertices
  const giving=index('Offering')+4
  return item=>{
    const set=poses[item?.id]
    // Once the envelope has disappeared, restore the natural hand order
    // before the two palms turn up and reveal the inside of both cuffs.
    if(!set||item.id==='Reply'&&v[giving]>0)return regular
    const component=d=>(v[palm+d+5]-v[palm+d])*
      (v[finger+d]+v[finger+d+5]-v[little+d]-v[little+d+5])
    if(component(0)+component(1)>=0)return regular
    return set
  }
}
function drawProps(c,model,a,t,pass,Path=globalThis.Path2D){
  if(!a.group||t<=0||t>=a.seconds)return
  const {sin,cos,PI,atan2,min,max}=Math,turn=2*PI
  const clamp=x=>max(0,min(1,x)),lerp=(x,y,k)=>x+(y-x)*k
  const ease=(start,end)=>{const r=clamp((t-start)/(end-start));return r*r*(3-2*r)}
  const cue=(a,b,d,e)=>ease(a,b)*ease(e,d)
  const wave=(speed,offset=0)=>sin(turn*speed*(t-offset))
  const pulse=(n,d=.2)=>max(0,1-Math.abs(t-n)/d)**2
  const lerp2=([x,y],[u,v],q)=>[lerp(x,u,q),lerp(y,v,q)]
  const ink='#393557',deep='#29294c',lav='#b9b1f1',sky='#7ce4f7',pink='#ffa3bf',paper='#fffdf9',gold='#ffd681'
  function group(x,y,r,s,k,f){
    if(k<.002||s<.001)return
    c.save();c.globalAlpha*=min(1,k);c.translate(x,y);c.rotate(r);c.scale(s,s);f();c.restore()
  }
  function grad(y1,y2,...colors){
    const g=c.createLinearGradient(0,y1,0,y2)
    colors.forEach((s,i)=>g.addColorStop(i/(colors.length-1),s))
    return g
  }
  function paint(p,fill,edge,width=4){
    if(fill){c.fillStyle=fill;c.fill(p)}
    if(edge){c.strokeStyle=edge;c.lineWidth=width;c.stroke(p)}
  }
  const path=(d,fill,edge,width)=>paint(new Path(d),fill,edge,width)
  function oval(x,y,w,h,fill,edge,width){
    const p=new Path();p.ellipse(x,y,w,h,0,0,turn);paint(p,fill,edge,width)
  }
  function box(x,y,w,h,r,fill,edge,width){
    const p=new Path();p.roundRect(x,y,w,h,r);paint(p,fill,edge,width)
  }
  function textAt(s,x,y,px,color=ink,maxWidth=800){
    c.textAlign='center';c.textBaseline='middle';c.font='600 '+px+'px "Hiragino Sans GB","PingFang SC",sans-serif'
    c.fillStyle=color;c.fillText(s,x,y,maxWidth)
  }
  function glow(x,y,r,col){
    const g=c.createRadialGradient(x,y,0,x,y,r)
    g.addColorStop(0,col+'cb');g.addColorStop(.38,col+'52');g.addColorStop(1,col+'00')
    oval(x,y,r,r,g)
  }
  function star(x,y,s,col=gold,r=0){
    group(x,y,r,s,1,()=>{
      path('M0 -30 Q4 -6 25 0 Q4 4 0 30 Q-5 5 -25 0 Q-4 -6 0 -30Z',col,paper,3.2)
      oval(-1,-2,3,6,paper)
    })
  }
  function burst(x,y,start,num=9,size=148){
    const f=clamp((t-start)/.82),op=cue(start,start+.08,start+.34,start+.82)
    group(x,y,0,1,op,()=>{
      for(let i=0;i<num;i++){
        const r=turn*(i/num+.045),d=(.4+.6*(1-(1-f)**3))*size*(i%2?.83:1)
        star(cos(r)*d,sin(r)*d*.72+f*f*47,(i%2?.44:.67)*(1-f*.65),[pink,sky,gold,paper][i%4],r+f*2)
      }
    })
  }
  function heart(x,y,s,col=pink,rot=0){
    group(x,y,rot,s,1,()=>{
      path('M0 -19 C-21 -57 -79 -24 -39 17 Q-19 34 0 46 Q20 34 39 17 C79 -24 21 -57 0 -19Z',grad(-32,42,paper,col,col),paper,6)
      path('M-36 -13 Q-35 -23 -24 -23',null,paper,6)
    })
  }
  function note(x,y,s,r,color){
    group(x,y,r,s,1,()=>{
      const d='M-2 5V-46L36 -54V-4C36 13 8 18 8 2Q10 -9 26 -10V-35L8 -31V10C8 24 -19 34 -21 17Q-21 6 -2 5Z'
      path(d,color,paper,6);path(d,color,ink,2)
    })
  }
  // The wrist transforms already include final posture, breathing, lean
  // and the approved head scale. Sample the posed hand, not the timer.
  const pin=(side,x,y)=>handPoint(model,side,x,y)
  const tiltOf=side=>handTilt(model,side)
  function between(alpha,draw){
    const {x,y,tilt}=wristFrame(model)
    const release=max(Math.abs(tiltOf('R')-tilt-62*PI/180),Math.abs(tiltOf('L')-tilt+62*PI/180))
    group(x,y,tilt,1,alpha*clamp((.45-release)/.32),()=>{c.translate(0,-24);draw()})
  }
  function bubble(label,x,y,width,k,color=sky,side=1,size=37){
    group(x,y,0,.84+.16*k,k,()=>{
      box(-width/2, -35,width,80,39,'#39365c46')
      box(-width/2,-44,width,81,39,'#fffefbfa',ink,4)
      path('M'+(-side*width*.24-10)+' 36l'+(-side*13)+' 17l37 -18',paper,ink,3)
      oval(-width/2+35,-4,15,15,color)
      oval(-width/2+30,-9,5,5,paper)
      textAt(label,15,-3,size,ink,width-83)
    })
  }
  function droplet(x,y,k,r=0,joy=false,colour=sky){
    group(x,y,r,k,1,()=>{
      path('M0 -59C-9 -38 -47 -11 -47 14C-47 66 47 66 47 14C47 -12 14 -33 0 -59Z',grad(-56,57,paper,colour,'#949be3'),ink,4)
      path('M-31 2Q-28 -10 -17 -16',null,'#ffffffdd',7)
      for(const a of [-1,1]){
        if(joy)path('M'+(16*a-6)+' 13q6 -9 12 0',null,ink,4)
        else oval(16*a,10,4,6,ink)
        oval(25*a,21,7,3,'#ffa5b2')
      }
      path('M-5 18Q0 25 5 18',null,ink,3)
    })
  }
  const live=cue(0,.45,a.seconds-.58,a.seconds)
  c.save();c.lineCap='round';c.lineJoin='round'
  switch(a.id){
    case 'LastLife':{
      const win=cue(3.81,4.1,5.28,5.74)
      if(pass===1){
        const {x,y,tilt}=wristFrame(model),input=padInput(t)
        // When a scene is interrupted, the hands start to roll apart
        // before they drop. Fade the prop as soon as they lose contact.
        const offset=padAngle*PI/180
        const release=max(Math.abs(tiltOf('R')-tilt-offset),Math.abs(tiltOf('L')-tilt+offset))
        group(x,y,tilt,1,cue(.575,.723,5.6,5.775)*clamp((.4-release)/.3),()=>{
          // The controls face Lulu. Only the shoulder triggers, the upper
          // edge and the curved back of the shell face the camera.
          const shell='M-126 -34 Q-119 -50 -94 -52 Q-75 -54 -60 -46 H60 Q75 -54 94 -52 Q119 -50 126 -34 C144 -4 157 45 134 54 C106 68 93 33 65 22 Q56 18 36 18 H-36 Q-56 18 -65 22 C-93 33 -106 68 -134 54 C-157 45 -144 -4 -126 -34Z'
          path(shell,grad(-51,56,'#fcfcff','#cfd8f4','#939ac7','#747aa7'),ink,5)
          path('M-89 -47Q-67 -42 -61 -40H61Q67 -42 89 -47L80 -27Q56 -30 44 -29H-44Q-56 -30 -80 -27Z',grad(-45,-28,'#aeb6dc','#f8f9ff'),'#8086b3',1.8)
          box(-15,-41,30,9,4.5,deep,'#828ab3',1.5)
          box(-10,-37,20,2,1,'#999ec2')
          for(const dir of [-1,1]){
            c.save();c.scale(dir,1)
            path('M83 -19 Q96 -20 131 -21 C143 0 155 45 133 54 Q115 62 99 43 Q106 36 92 18Z',grad(-18,57,'#999eca','#777ca5','#4d5075'),ink,2.6)
            path('M91 29Q111 59 130 48',null,'#cad8ff8c',3)
            path('M68 -34Q67 -54 77 -58Q97 -64 118 -56Q126 -52 127 -35L111 -21L80 -21Z',grad(-61,-24,'#767ba4','#343659'),ink,3.5)
            path('M76 -49Q91 -57 115 -49',null,'#ced3f8',3)
            path('M69 -16Q66 7 86 27',null,'#7076a8',2)
            path('M73 -17Q69 5 88 23',null,'#f0f2ffae',2.6)
            // Concave shoulder, under the crook of the index.
            const pull=input[dir<0?'R':'L']
            c.save();c.translate(1.5*pull,3.1*pull)
            path('M70 -17Q70 -36 82 -39Q106 -45 124 -35L132 -21Q121 -10 87 -8Q74 -8 70 -17Z',grad(-41,-8,'#838bb9','#474b74',deep),ink,3.4)
            path('M78 -28Q90 -39 116 -32',null,'#adb8e6',2.5)
            c.restore()
            // Soft contact on the trigger and recessed rubber grip.
            path('M130 -20Q116 -27 105 -21',null,'#201b4440',18)
            path('M126 -4Q101 -11 96 -1Q93 5 104 14L111 25Q128 26 133 9Z','#29204942')
            for(const [u,v] of [[56,-18],[81,12]]){
              oval(u,v,3.8,4,'#727ba9','#e3e7ff',1.4)
              path('M'+(u-1.3)+' '+(v+.9)+'l2.6 -1.8',null,ink,1.6)
            }
            c.restore()
          }
          // Recessed panel and a small embossed water-drop emblem.
          box(-41,-21,82,32,9,'#9ea7cc','#f6faff',1.7)
          box(-41,-23,82,32,9,grad(-22,9,'#c7cfee','#b3bddf'),'#8088b5',1.8)
          path('M0 -18C-2 -14 -9 -8 -7 -3C-5 4 5 4 7 -3Q9 -8 0 -18Z','#8a96c3','#edf5ff',1.5)
          path('M-3 -7Q-5 -4 -2 -2',null,'#d4e5fa',1.7)
          for(const d of [-1,1])for(let i=0;i<3;i++)box(d*(17+7*i)-1.5,-11,3,9,1.5,'#868fba')
        })
      }
      if(pass===2){
        for(const side of ['R','L'])for(const b of padBeats[side]){
          const h=cue(b-.08,b,b+.03,b+.24),sgn=side==='R'?-1:1
          if(h>0)group(440+194*sgn,609-38*h,sgn*.4,.86,h,()=>star(0,0,.79))
        }
        // Keep the life counter above her shoulder, clear of the gamepad.
        group(99,324,-.11,.90,cue(.77,1.06,5.22,5.71),()=>{
          for(const [j,life] of [null,2.59,1.45].entries()){
            const loss=life?(1-win)*ease(life-.08,life+.08):0
            const k=.43+.03*wave(1.7,.08*j)+.06*win
            group((j-1)*54,2*wave(1.7,.08*j),0,1-.25*loss,1-.28*loss,()=>{
              heart(0,0,k,loss>.5?'#a2a8ce':win>.2?gold:j===0?pink:sky)
            })
          }
          if(win>.2){star(-72,-36,.59);star(75,28,.52)}
        })
        group(734,334,.15,.8+.23*win,win,()=>{
          path('M-52 -29L-21 -7L0 -49L21 -7L52 -29L42 29H-42Z',grad(-46,40,'#fff2c0',gold,'#ed9656'),ink,4)
          for(const x of [-52,0,52])oval(x,x===0?-49:-29,7,7,paper,ink,3)
          oval(0,6,10,13,sky,ink,3)
        })
        burst(444,621,3.97,12,302)
      }break
    }
    case 'Beat':{
      for(const [hand,seq,col,x] of [['R',[1.18,1.99,2.79,3.19,3.99,4.79],sky,111],['L',[1.58,2.39,3.59,4.39,4.79],pink,769]]){
        const hit=max(...seq.map(b=>pulse(b,.17)))
        const q=cue(.22,.66,5.32,5.79)
        if(pass===1)group(x,537,0,1,q,()=>{
          box(-43,-404,86,412,42,'#ffffff5e','#ffffffcb',3)
          path('M0 -346V-40',null,'#fff9',3)
          glow(0,0,96,col)
          oval(0,0,60+hit*11,60+hit*11,col,ink,4);oval(0,0,49,49,deep,paper,4)
          star(0,0,1.2,col)
          for(const b of seq){
            const f=clamp((t-b+.79)/.79)
            if(f>0&&f<1)group(0,-370+370*f,0,1,min(1,f*7),()=>{
              oval(0,0,28,28,col,ink,4);oval(-7,-8,9,7,paper)
            })
          }
        })
        if(pass===2){
          for(const b of seq)if(t>b&&t<b+.45){
            const f=(t-b)/.45
            group(x,537,0,1,1-f,()=>oval(0,0,58+44*f,58+44*f,null,paper,8))
          }
        }
      }
      if(pass===2){
        const n=[1.18,1.58,1.99,2.39,2.79,3.19,3.59,3.99,4.39,4.79,4.79].filter(v=>t>=v-.012).length
        group(440,895,0,1,cue(.92,1.24,5.57,5.96),()=>{
          box(-133,-45,266,90,43,deep,paper,5)
          textAt(n===11?'全 连 ！':n+' 连击',0,1,45,n===11?gold:paper)
        })
        burst(440,895,4.77,10,244)
      }break
    }
    case 'Crane':{
      if(pass===0)break
      const press=pulse(1.62,.24),u=ease(1.63,3.22)-ease(3.64,4.68),v=ease(4.65,5.87)
      const grip=cue(3.02,3.46,5.8,6.16),x=lerp(260,546,ease(.42,1.52))-296*v,y=656+198*u
      group(733*.22,890*.22+160*(1-live),0,.78,live,()=>{
        if(pass===1){
          box(696,936,163,125,36,lav,ink,6)
          oval(775,939,74,32,deep,ink,3)
          box(715,875+press*26,120,63-press*25,25,'#dd647e',ink,4)
          oval(775,880+press*26,59,25,pink,ink,3)
          oval(765,872+press*26,25,5,paper)
          return
        }
        // Tiny tabletop cabinet with a clear window, a moving carriage,
        // independently hinged jaws, and a soft toy that drops into the tray.
        box(109,551,610,625,68,grad(561,1075,'#eaffff','#acdcf8','#8c8cc9'),ink,7)
        box(138,616,552,424,28,grad(625,1010,'#383365','#6869aa','#94cfed'),ink,5)
        for(let j=0;j<7;j++)star(192+j*71,744+(j%3)*47,.37,'#fff9dc')
        box(170,632,488,16,7,lav,ink,3)
        box(x-46,621,92,39,13,pink,ink,4)
        path('M'+x+' 660V'+(y+14),null,ink,12)
        path('M'+x+' 660V'+(y+14),null,'#cee1ff',5)
        for(const [j,col] of [pink,lav,gold].entries())
          droplet(386+j*114,978+(j%2)*9,1.1,j%2?.2:-.16,false,col)
        box(145,960,175,85,16,deep,ink,5)
        oval(233,967,82,15,'#242345',lav,4)
        const fall=clamp((t-5.95)/.54)**2
        if(t<6.41)droplet(t<3.34?546:x,(t<3.34?933:y+79)+372*fall,1.14,.13*sin(v*PI*2),t>3.6)
        group(x,y+9,0,1,1,()=>{
          for(const dir of [-1,1])group(13*dir,5,dir*(-.46+.48*grip),1,1,()=>{
            const d='M0 0l'+(dir*53)+' 54l'+(-dir*25)+' 58'
            path(d,null,ink,22);path(d,null,'#f2edff',12)
          })
          oval(0,0,27,25,gold,ink,4);oval(0,0,14,14,'#fff5cf')
        })
        path('M148 650L164 625H217L149 794ZM231 626H258L151 878V827Z','#edefff32')
        box(176,547,471,67,29,grad(547,617,'#ffe9f0','#ef9bb8'),ink,5)
        for(let j=0;j<10;j++)oval(216+43*j,581,11,11,(Math.floor(t*4)+j)%2?paper:gold,ink,2)
        box(109,1017,610,166,44,grad(1018,1180,'#ebf6ff','#92a7dc'),ink,5)
        box(161,1039,223,121,22,deep,ink,4)
        path('M187 1053H359',null,'#6f71a0',8)
        if(t>=6.41)group(255,1100-16*pulse(6.59),0,.91,ease(6.41,6.5),()=>droplet(0,0,1.04,.12,true))
        heart(574,1097,.64,pink)
        burst(276,1072,6.4,9,163)
      });break
    }
    case 'TestMic':
    case 'Chorus':{
      const song=a.id==='Chorus',k=cue(.37,.54,song?6.37:5.52,song?6.61:5.73)
      const {x,y,tilt,grille}=microphone(model)
      if(pass===0&&song)group(440,0,0,1,live,()=>{
        for(const dir of [-1,1]){
          group(dir*316,60,dir*(.25+.095*wave(.37)),1,1,()=>{
            path('M-33 27H33L230 1357H-230Z',grad(0,1320,'#fffefdea','#e3e7ff86','#fff6fd10'))
            box(-49,-28,98,52,19,deep,ink)
            oval(0,24,46,14,dir<0?sky:pink,ink,3)
            glow(0,34,130,dir<0?sky:pink)
          })
        }
        oval(0,1488,348,37,'#55559043','#fffb',4)
        oval(0,1488,327,27,'#95d5ff33',paper,3)
      })
      if(pass===1)group(x,y,tilt,1,k,()=>{
        const {head,neck,band,rim,end,near,down}=micShape
        const {y:cy,r}=head
        // A round capsule tilted away from us. Project the visible half
        // of each wire on the sphere, including the front of its belt.
        const mesh=c.createRadialGradient(-.36*r,cy-.55*r,2,0,cy,1.04*r)
        const glint=[paper,'#c6c8f5','#8e92c6','#51567e']
        glint.forEach((v,i)=>mesh.addColorStop(i/3,v))
        oval(0,cy,r,r,mesh,ink,3.8)
        function wire(lat,lon,n,edge,w){
          const line=new Path()
          let visible=false
          for(let i=0;i<=n;i++){
            const u=lat??PI*(i/n-.5),v=lon??turn*i/n
            const a=cos(u)*cos(v),b=sin(u),z=cos(u)*sin(v)
            const front=near*b+down*z>0
            if(front)line[visible?'lineTo':'moveTo'](a*r,cy+r*(down*b-near*z))
            visible=front
          }
          paint(line,null,edge,w)
        }
        for(let j=-4;j<=4;j++)if(j)wire(j*.325,null,56,'#38376378',1.3)
        for(let j=0;j<18;j++)wire(null,j*turn/18,28,'#39345e77',1.4)
        wire(0,null,64,ink,8.5)
        wire(0,null,64,'#4f5076',4.5)
        oval(0,cy,r,r,null,ink,3.3)
        oval(-.44*r,cy-.42*r,4.6,6.2,paper)
        // The front arc of each ring rises in the middle. The cap faces
        // the viewer, so its own ellipse and the inset socket stay visible.
        function tube(a,b,fill,edge,width){
          const p=new Path()
          p.ellipse(0,a.y,a.r,a.ry,0,PI,turn)
          p.lineTo(b.r,b.y)
          p.ellipse(0,b.y,b.r,b.ry,0,0,PI,true)
          p.closePath()
          paint(p,fill,edge,width)
        }
        const body=c.createLinearGradient(-17,0,17,0)
        const colors=['#333150','#7886b2','#4e537b','#323451','#24223f']
        colors.forEach((v,i)=>body.addColorStop(i/4,v))
        tube(neck,end,body,ink,3)
        path('M-11 -28L-10 39',null,'#c6d5f4',1.7)
        tube(band,rim,gold,ink,1.6)
        oval(0,end.y,end.r,end.ry,'#505174',ink,2.9)
        oval(0,end.y,end.r*.67,end.ry*.67,deep,'#949ac5',1.6)
        oval(0,end.y,4,2.7,'#171833')
        group(0,neck.y+1.5,0,.85,1,()=>{
          oval(0,-2,24,13,gold,ink,2.6)
          path('M0 -1Q-12 -12 -25 -12Q-31 -1 -25 12L0 2L25 12Q31 -1 25 -12Q11 -11 0 -1Z',sky,ink,3)
          path('M-18 -2L-6 0L-17 4M18 -2L6 0L17 4',null,'#459dcc',1.8)
          oval(0,0,8,7.5,paper,ink,2.4)
        })
      })
      if(pass===0&&song){
        for(let i=0;i<10;i++){
          const start=.73+.51*i,r=(t-start)/1.48,dir=i%2?1:-1
          if(r<0||r>1)continue
          const dx=dir*(306+28*sin(r*PI*2+i)),dy=638-r*476
          group(440+dx,dy,0,1,sin(PI*r)**.6,()=>{
            glow(0,-14,79,i%2?'#ff9dbb':'#65e9f5')
            note(0,0,1.27,-.21+.31*wave(.85,i),[pink,sky,gold][i%3])
            star(-dir*58,-49,.48)
          })
        }
      }
      if(pass===2&&song)burst(433,399,3.8,13,344)
      if(pass===2&&!song){
        const [ex,ey]=pin('L',-6,-33)
        for(const [start,u,v,dir] of [[1.21,grille[0]-12,grille[1],-1],[1.59,grille[0]-11,grille[1]-5,-1],[3.3,ex+30,ey-15,1],[3.64,ex+37,ey-22,1]]){
          const k=(t-start)/.83
          if(k<0||k>1)continue
          group(u,v,.12,1,1-k,()=>{
            c.beginPath();c.arc(0,0,31+93*k,(dir===1?0:PI)-.61,(dir===1?0:PI)+.61)
            c.strokeStyle=ink;c.lineWidth=14;c.stroke();c.strokeStyle=dir===1?pink:sky;c.lineWidth=8;c.stroke()
          })
        }
        bubble('听到啦！',489,916,258,cue(3.31,3.62,4.87,5.21),pink,-1,43)
        star(746,300,.82*cue(4.36,4.54,4.86,5.33))
      }
      break
    }
    case 'Lights':{
      const k=cue(.66,.86,5.42,5.66)
      if(pass===1)for(const side of ['R','L']){
        const {x,y,tilt}=lightStick(model,side),col=side==='R'?sky:pink
        const shown=side==='R'?k:cue(.725,.918,5.36,5.625)
        // Let the light go out on a mid-swing interruption before
        // the glint leaves the canvas. Never swivel it out of the grip.
        const glint=side==='R'?-35:35,edge=x+glint*cos(tilt)+238*sin(tilt)
        group(x,y,tilt,1,shown*clamp((min(edge,880-edge)-16)/12),()=>{
          for(let j=0;j<5;j++)glow(0,-62-j*44,j?82:57,col)
          // The dark handle and its end cap continue below the little finger.
          box(-13,-40,26,91,10,grad(-40,51,'#4c4e77',deep,'#515682'),ink,3.5)
          path('M-7 -31V42',null,'#898cba',2.3)
          box(-14,38,28,12,6,col,ink,3)
          box(-24,-253,48,219,23,col,ink,4)
          box(-16,-245,32,204,14,grad(-238,-54,paper,col,paper))
          path('M-10 -225V-74',null,paper,5)
          box(-27,-65,54,30,11,grad(-66,-35,'#edeaff',lav,'#8488c0'),ink,3.8)
          star(0,-50,.61)
          star(glint,-238,.43+.13*wave(2.84))
        })
      }
      if(pass===0)group(0,0,0,1,k,()=>{
        for(let i=0;i<6;i++){
          const x=90+53*i+(i>2?426:0),color=i%2?sky:pink
          group(x,1490,.21*wave(1.4,i*.05),.9,.83,()=>{
            glow(0,-105,80,color)
            box(-10,-121-25*sin(i),20,106+25*sin(i),10,color,paper,4)
            box(-10,-15,20,29,7,deep)
          })
        }
      })
      if(pass===2)burst(415,418,3.75,11,350)
      break
    }
    case 'Read':{
      // Keep the stars between the hair and the waving hand.
      if(pass===1)burst(669,526,4.38,6,115)
      if(pass!==2)break
      const r=cue(.07,.38,1.57,1.98),l=cue(1.78,2.15,3.34,3.8),found=cue(3.72,4.12,5.95,6.46)
      // Chat stays at the edge until she finds the sender.
      bubble('左边',107,389+43*(1-r),180,r,sky,1,46)
      bubble('右边',773,389+43*(1-l),180,l,pink,-1,46)
      bubble(a.comment||'露露看这里！',440,902-26*found,a.comment?480:362,found,sky,-1,44)
      for(let j=0;j<3;j++){
        const phase=(t+.61*j)%1.83/1.83
        if(found>0)group(134+j*45,901-267*phase,.25*sin(j+t),.37+.28*phase,found*sin(PI*phase),()=>heart(0,0,1,[pink,sky,gold][j]))
      }
      break
    }
    case 'Sleepy':{
      if(pass===1){
        const z=cue(.58,.97,2.39,2.76)
        for(let j=0;j<3;j++){
          const p=(j*1.25+t*1.33)%3.75/3.75
          group(720+54*p+11*sin(PI*2*p),329-219*p,-.21+.1*sin(t),.86+.6*p,z*sin(p*PI),()=>{
            const line='M-17 -20H18L-17 20H18'
            path(line,null,paper,17);path(line,null,'#7973ac',10)
          })
        }
        between(cue(3.79,3.95,5.92,6.085),()=>{
          const l=160
          box(-l,-103,l*2,219,31,'#877bb5',ink,6)
          box(-l,-111,l*2,214,32,grad(-108,85,'#fffefc','#ffe8e4'),ink,6)
          box(-l+12,-100,2*l-24,192,24,null,'#de92a4',3)
          textAt('没  困 ！',0,1,57,deep)
          star(-78,-67,.44);star(75,60,.45,pink)
          path('M-77 47Q-9 42 73 45',null,'#f6ad9d',7)
        })
      }
      if(pass===2){
        bubble(a.comment||'困了就眨眨眼',440,881,a.comment?480:394,cue(.64,.96,3.03,3.64),lav,1,43)
        burst(445,591,2.83,8,269)
      }
      break
    }
    case 'Reply':{
      const k=cue(.82,1.02,3.31,3.68),open=ease(.96,1.41)
      if(pass===1)between(k,()=>{
        const y=-78-88*open
        path('M-131 -63L0 '+(-59-107*open)+'L131 -63Z','#dab1bb',ink,4)
        box(-133,-69,266,152,18,'#ffc6cb',ink,4)
        box(-112,y,224,157,16,paper,'#855f82',3)
        path('M-81 '+(y+82)+'h137m-137 21h160',null,'#a1b5d6',7)
        textAt('辛苦啦',-3,y+43,43)
        path('M-130 -64L0 16L130 -64V62Q130 81 110 81H-110Q-130 80 -130 62Z','#ffe4df',ink,3)
        path('M-122 70L-36 3 M122 70L36 3',null,'#d292a0',4)
        heart(0,12,.53,pink)
      })
      if(pass===2){
        if(a.comment)bubble(a.comment,440,960,480,cue(.02,.36,2.83,3.42),sky,1,42)
        const r=ease(4.57,5.92),give=ease(3.676,4.34),angle=-.084+.41*r
        const scale=.64+.805*give+.043*wave(2)-.5*r
        const [x,y]=palmRest(model),base=46*scale
        // Peel away to the outside before climbing past her eyes.
        const hx=lerp(x+sin(angle)*base,754,1-(1-r)**3.5)
        const hy=lerp(y+5-cos(angle)*base,188,r**1.18)
        const k=cue(3.63,4.099,5.79,6.19)
        group(hx,hy,angle,scale,k,()=>{
          glow(0,0,93,pink)
          for(const dir of [-1,1])group(37*dir,0,dir*wave(3.61)*.37,1,1,()=>{
            c.scale(dir,1)
            path('M0 0Q58 -40 54 -17Q53 -7 40 -1Q64 1 40 14Q47 29 0 22Z',paper,'#877dab',3)
          })
          heart(0,0,1)
        })
        burst(440,581,4.12,9,189)
        bubble('你也辛苦啦',426,902,333,cue(4.38,4.68,5.94,6.44),pink,-1,45)
      }
      break
    }
  }
  c.restore()
}

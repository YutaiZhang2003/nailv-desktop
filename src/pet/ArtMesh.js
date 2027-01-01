// JavaScriptCore adapter for the same local mesh, curves and prop paths as the artist's player.
// Rig names are ASCII identifiers. No DOM, URLs, file APIs or web view.
class TextDecoder { decode(bytes){return String.fromCharCode(...bytes)} }
function mountRig(buffer,items,tracks){
  const bytes=new Uint8Array(buffer)
  if(bytes[0]!==77||bytes[1]!==79||bytes[2]!==67||bytes[3]!==51||bytes[4]!==3)throw Error('Invalid rig')
  const model=openRig(buffer,globalThis.blendPositions),idle=new Companion(),orders=[]
  const layersFor=sceneLayers(model,p=>orders.push(p.indices)-1)
  // The permanent accessory wins over a temporary pair in an eyewear clip.
  const normalChannels=model.params.filter(id=>id!=='ParamGlasses')
  const supportsGlasses=normalChannels.length!==model.params.length
  tracks=tracks.map((text,i)=>{
    const channels=items[i].eyewear?model.params:normalChannels
    const m=JSON.parse(text)
    if(m.Meta.Duration!==items[i].seconds||m.Curves.length!==channels.length||
       m.Curves.some(({Id,Segments:k},j)=>Id!==channels[j]||!(k.length>=5&&(k.length-2)%3===0)||
       !k.every(Number.isFinite)||Math.abs(k[k.length-2]-m.Meta.Duration)>.001))throw Error('Invalid track')
    return m
  })
  let arms
  function withdraw(index,t){arms=returnArms(model,items[index],t)}
  function frame(dt,x,y,sway,index,t,release,glasses=false,allowShift=false){
    const resting=idle.step(dt,x,y,index<0&&allowShift)
    resting.ParamAngleZ+=sway*4.2
    resting.ParamBodyAngleX-=sway*1.05
    if(index<0){model.evaluate({...resting,ParamGlasses:Number(glasses)});return null}
    const item=items[index],pose=sample(tracks[index],t)
    const blend=1-ease(0,.16,Math.min(t,item.seconds-t))
    for(const key in resting)pose[key]=mix(pose[key],resting[key],blend)
    const {k,lift}=returnPhase(release),opacity=1-ease(0,.42,release)
    if(release>0){
      for(const key in resting)pose[key]=mix(pose[key],resting[key],k)
      for(const name of ['Weight','Hem','Shoulder','ClavicleR','ClavicleL','Gather','Mouth','Blush','Cry','Sob','Grin'])
        pose['Param'+name]*=1-k
      pose.ParamLiftR*=lift;pose.ParamLiftL*=lift
    }
    pose.ParamGlasses=glasses?1:(pose.ParamGlasses??0)*(1-k)
    model.evaluate(pose)
    if(release>0)arms(k,opacity,resting)
    if(!item.group)return null
    const drawing=[0,1,2].map(pass=>{
      const c=new PropCanvas(opacity)
      drawProps(c,model,item,t,pass,PropPath)
      return c.visible?c.ops:null
    })
    return [...layersFor(item),...drawing]
  }
  return {vertices:model.vertices,indices:model.indices,orders,frame,withdraw,supportsGlasses}
}

// Record only the small Canvas subset used by the three transparent prop layers.
// In particular the mic and the controls sit between two different hand meshes.
class PropCanvas {
  ops=[];stack=[];visible=false
  constructor(opacity){this.globalAlpha=opacity}
  save(){this.stack.push(this.globalAlpha);this.ops.push(['save'])}
  restore(){this.globalAlpha=this.stack.pop();this.ops.push(['restore'])}
  translate(x,y){this.ops.push(['translate',x,y])}
  rotate(a){this.ops.push(['rotate',a])}
  scale(x,y){this.ops.push(['scale',x,y])}
  createLinearGradient(...axis){return this.gradient(axis)}
  createRadialGradient(...axis){return this.gradient(axis)}
  gradient(axis){const stops=[];return {axis,stops,addColorStop(x,s){stops.push([x,s])}}}
  beginPath(){this.path=new PropPath()}
  arc(x,y,r,a,b){this.path.ellipse(x,y,r,r,0,a,b)}
  stroke(p=this.path){this.paint(p,this.strokeStyle,this.lineWidth)}
  fill(p){this.paint(p,this.fillStyle,0)}
  paint(p,style,w){this.visible=true;this.ops.push(['path',this.globalAlpha,style,w,p.ops])}
  fillText(s,x,y,maxWidth){
    this.visible=true
    this.ops.push(['label',this.globalAlpha,this.fillStyle,s,x,y,parseFloat(this.font.split(' ')[1]),maxWidth])
  }
}
class PropPath {
  ops=[]
  constructor(svg){
    if(!svg)return
    const tokens=svg.match(/[a-zA-Z]|[-+]?(?:\d*\.?\d+)(?:e[-+]?\d+)?/g)
    let x=0,y=0
    for(let i=0;i<tokens.length;){
      const key=tokens[i++],verb=key.toUpperCase(),relative=key!==verb
      const px=()=>+tokens[i++]+(relative?x:0),py=()=>+tokens[i++]+(relative?y:0)
      if(verb==='Z'){this.closePath();continue}
      let args=[]
      if(verb==='C')args.push(px(),py())
      if(verb==='C'||verb==='Q')args.push(px(),py())
      if(!'MLHVQC'.includes(verb))throw Error('Unsupported path: '+key)
      if(verb!=='V')x=px()
      if(verb!=='H')y=py()
      this.ops.push([verb==='V'||verb==='H'?'L':verb,...args,x,y])
    }
  }
  ellipse(x,y,w,h,r,a,b,ccw=false){this.ops.push(['E',x,y,w,h,a,b,ccw])}
  roundRect(x,y,w,h,r){this.ops.push(['R',x,y,w,h,r])}
  lineTo(x,y){this.ops.push(['L',x,y])}
  moveTo(x,y){this.ops.push(['M',x,y])}
  closePath(){this.ops.push(['Z'])}
}

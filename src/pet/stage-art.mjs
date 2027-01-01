// Draw original, individually articulated set pieces. Coordinates share the rig's 880 × 1540 stage.
import { createCanvas, Path2D, loadImage } from '@napi-rs/canvas'
import fs from 'node:fs'
const print=await loadImage('Keepsake.png')
const W=4096,H=5120,D=.92,canvas=createCanvas(W,H),c=canvas.getContext('2d'),sprites=[]
const ink='#482f39',gold='#f4c365',cream='#fff5d9',brown='#764635',mint='#b7e3b3'
const {PI,sin,cos}=Math
const path=s=>typeof s==='string'?new Path2D(s):s
function draw(d,f,l=ink,w=5){
 d=path(d)
 if(f){c.fillStyle=f;c.fill(d)}
 if(l){c.lineWidth=w;c.strokeStyle=l;c.stroke(d)}
}
const fill=(d,f)=>draw(d,f,null)
const line=(d,l=ink,w=5)=>draw(d,null,l,w)
function box(x,y,w,h,r,...args){let d=new Path2D();d.roundRect(x,y,w,h,r);draw(d,...args)}
function oval(x,y,a,b,...args){let d=new Path2D();d.ellipse(x,y,a,b,0,0,PI*2);draw(d,...args)}
function at(x,y,angle,scale,fn,sy=scale){c.save();c.translate(x,y);c.rotate(angle);c.scale(scale,sy);fn();c.restore()}
function inside(d,fn){c.save();c.clip(path(d));fn();c.restore()}
function grad(x,y,u,v,...colors){const g=c.createLinearGradient(x,y,u,v);colors.forEach((col,i)=>g.addColorStop(i/(colors.length-1),col));return g}
const v=(a,b,...cs)=>grad(0,a,0,b,...cs), h=(a,b,...cs)=>grad(a,0,b,0,...cs)
const brass=(a,b)=>h(a,b,'#c27d42','#fff7ae','#e5ad58','#fff0a4','#a86d3f')
function glow(x,y,r,col){let g=c.createRadialGradient(x,y,0,x,y,r);g.addColorStop(0,col);g.addColorStop(1,col.slice(0,7)+'00');oval(x,y,r,r,g,null)}
function sprite(name,x,y,w,h,fn){
 // Only the rocket fills the camera in close-up. Keep both faces sharp.
 sprites.push({name,x,y,w,h,fn,density:name==='Rocket'?1.65:(name.startsWith('Wish')||name.startsWith('Cheer')||name==='RainGrip'||name==='RainThumb'||name==='Clasp'||name==='Cradle')?1.9:D})
}
function star(x,y,k,colour='#fff9c8',l='#a66439'){
 at(x,y,0,k,()=>draw('M0 -34 Q4 -5 26 0 Q4 4 0 34 Q-4 4 -26 0 Q-4 -5 0 -34Z',colour,l,4))
}
function leaf(x,y,ang,scale,col=0){
 const pal=[['#ffff8a','#a9c444','#457749'],['#cbf59c','#63af78','#32655d'],['#bdffdd','#66b698','#367779']][col]
 at(x,y,ang,scale,()=>{
  draw('M0 1 Q-47 -49 8 -117 Q48 -37 0 1Z',v(-117,0,...pal),'#354c3a',4)
  fill('M4 -101 Q11 -41 -1 -3 Q40 -58 4 -101Z','#38654361')
  line('M-1 0 Q4 -40 3 -87','#f4ffc4c5',3)
  line('M-12 -53 L1 -41 M22 -69 L4 -51','#35665790',2)
 })
}
function petals(x,y,k,ang=0,pink=false){
 at(x,y,ang,k,()=>{
  for(let i of [1,3,5,0,2,4])at(0,0,PI*i/3,1,()=>{
   draw('M0 7 C-24 -3 -40 -33 -25 -57 Q-14 -71 -9 -89 C-3 -83 20 -76 24 -55 Q32 -21 0 7Z',
    v(-89,0,pink?'#fff2da':'#fffffa',pink?'#ffbcab':'#fff9da',pink?'#da6871':'#d3d383'),pink?'#833c49':'#776049',3.6)
   fill('M0 0 Q2 -48 -11 -78 Q20 -48 0 0Z',pink?'#ffffffa0':'#fffef4')
   line('M-2 -12 L-14 -42 M5 -10 L11 -36',pink?'#e78d70':'#e0b453',2)
  })
  for(let i=0;i<6;i++)at(0,0,PI*i/3+.51,1,()=>{
    line('M0 0 Q5 -12 1 -26','#867238',3);oval(1,-26,3,6,'#ffc949','#90512d',2)
  })
  oval(0,0,6,6,gold,'#975631',2)
 })
}
function sprig(x,y,k,rot=0,col=0){at(x,y,rot,k,()=>{leaf(-1,5,-.93,.77,col);leaf(-3,4,.76,.96,(col+1)%3)})}
function badge(x,y,r){oval(x,y,r,r,ink,gold,4);sprig(x,y+r*.38,r/104,0,0)}
function vessel(x,y,k){
 at(x,y,0,k,()=>{
  draw('M-110 -147 L-87 -25 Q-82 3 0 4 Q83 3 87 -25 L110 -147Z',h(-100,106,'#944634','#ee9262','#ffc883','#dd6d46','#934643'))
  line('M-84 -93 L-76 -43','#ffdd9e',8)
  line('M-89 -48 Q0 -14 89 -48','#b55535',6)
  box(-125,-151,250,51,18,h(-122,122,'#c26641','#ffc67d','#ffad64','#a94337'))
  oval(0,-143,123,24,'#764134');oval(0,-140,98,13,'#492e32',null)
  badge(0,-66,30)
 })
}
sprite('Shadow',-412,-70,824,140,()=>{oval(0,0,401,65,'#4424383d',null);oval(0,0,308,40,'#2e202930',null)})
sprite('Flash',-35,-43,70,86,()=>star(0,0,1))
sprite('Glow',-98,-98,196,196,()=>glow(0,0,94,'#fff5a2d9'))
sprite('Drop',-14,-24,28,48,()=>{
 draw('M0 -20 Q20 15 0 18 Q-20 15 0 -20Z',v(-17,19,'#e1ffff','#5fc5ea','#97e4ff'),'#336994',2.6)
 oval(-3,6,3,5,'white',null)
})
sprite('Rain',-8,-52,16,104,()=>{line('M0 -43V43','#36618a88',8);line('M-1 -43V43',v(-41,41,'#abebff44','#f3ffff'),4.4)})
sprite('Ripple',-90,-22,180,44,()=>{oval(0,0,85,17,null,'#55849e',5);oval(0,-2,85,16,null,'#cef6ff',4)})
sprite('Pool',-430,-74,860,148,()=>{
 draw('M-402 12 Q-430 -35 -278 -43 C-235 -101 139 -41 273 -55 Q417 -27 353 -8 C492 40 234 56 96 47 Q22 92 -184 47 Q-352 55 -402 12Z',v(-54,58,'#88bdd3ca','#c0e8f2dd','#7bb7d78c'),'#465976',4)
 line('M-335 -5 H-216 M141 27 L301 22 M-159 31 L-48 35','#edfcff',6)
})
// Light spills from a 24-hour store onto the pavement.
sprite('Market',-424,-1330,848,1350,()=>{
 const glass=v(-1070,-35,'#426075','#76a4ac','#ffd997','#d58856')
 box(-378,-1144,756,1142,31,glass,ink,9)
 for(let x of [-340,202])for(let j=0;j<4;j++){
  let y=-793+j*202
  box(x-24,y,182,27,7,'#f1ae63',brown)
  for(let i=0;i<4;i++){
   let a=x+35*i,b=65+16*((j+2*i)%4)
   box(a,y-b-17,24,31,6,cream,brown,4);box(a-3,y-b,30,b,8,['#cd6957','#9cb471','#f2ca6d','#7cbdbc'][(i+j)%4],brown,4)
   box(a-3,y-b*.7,30,26,1,'#fff6cd',null)
  }
 }
 box(-169,-1040,338,1036,3,glass,ink,9)
 line('M0 -968 V-12 M-168 -500 H167',ink,9)
 for(let x of [-32,32])box(x-9,-625,18,201,9,cream,brown)
 fill('M-365 -956 H-189 L-365 -596Z M185 -642 L368 -931 V-854 L185 -565Z M-130 -835 L76 -1039 H125 L-130 -737Z','#fffbd74a')
 box(-408,-1263,816,232,28,v(-1263,-1031,'#fefeee','#ffefc8','#ffc06d'),ink,9)
 box(-401,-1239,802,36,3,'#e36741',null)
 box(-401,-1194,802,26,2,'#68b779',null)
 box(-401,-1083,802,35,4,'#347674',null)
 box(-327,-1295,216,223,38,v(-1290,-1060,'#3b756d','#255061'),ink,9)
 box(-316,-1282,194,199,27,null,'#b5ebc6',5)
 c.font='bold 117px Helvetica';c.fillStyle='#fffbcf';c.textAlign='center';c.fillText('24',-222,-1155)
 line('M-277 -1125H-166',gold,8)
 for(let i=0;i<4;i++){const x=-23+105*i;box(x,-1149,81,48,14,'#da8451',null);box(x+6,-1145,65,14,7,'#ffe69e',null)}
 box(-405,-62,810,79,20,v(-61,16,'#ced9cb','#768495'),ink,8)
})
// A three-place stand, open towards the pavement. The clear umbrella
// is the articulated prop in the last bay. No painted copy is left
// when the customer pulls it through the two fingers of the bracket.
const enamel=(l,r)=>h(l,r,'#254456','#478886','#9ccebb','#54918c','#336368','#243f53')
const steel=(l,r)=>h(l,r,'#4b6274','#f4fff4','#aac8cd','#617c8d')
function parkedUmbrella(x,lean,size,base,light,shade){
 at(x,-19,lean,size,()=>{
   const hook='M0 -304 V-372 C0 -413 45 -413 45 -375'
   line('M0 -18V-341',ink,11);line('M0 -18V-341',steel(-4,4),6)
   line(hook,ink,20);line(hook,base,13)
   line('M-3 -355V-374Q-2 -394 14 -396',light,3.6)
   line('M45 -380V-375',ink,19);line('M45 -380V-375',light,11)
   box(-9,-357,18,13,3,brass(-9,9),ink,3.5)
   const fabric='M-21 -321 Q-14 -316 -9 -325 L-1 -318 L8 -329 L15 -320 L23 -324 Q22 -185 4 -20 H-4 Q-21 -153 -21 -321Z'
   draw(fabric,h(-22,22,shade,base,light,base,shade),ink,4.5)
   inside(fabric,()=>{
     fill('M-7 -326Q-4 -202 0 -17L3 -325Z',shade+'88')
     line('M14 -322 Q14 -163 2 -23 M-11 -312 Q-15 -222 -3 -93',shade,2.7)
     line('M-16 -299L-15 -257M6 -310Q8 -215 4 -172',light,2.8)
   })
   box(-21,-210,42,21,5,base,ink,3.5)
   line('M-16 -205H10',light,2.6);oval(9,-199,4.5,4.5,gold,ink,2)
   box(-6,-33,12,23,4,steel(-6,6),ink,3.5)
 })
}
sprite('Rack',-111,-454,222,478,()=>{
 oval(0,4,109,14,'#19365646',null)
 for(const x of [-74,74])box(x-13,-14,26,24,5,'#354152',ink,4)
 box(-95,-57,190,45,12,enamel(-95,95),ink,5)
 box(-92,-54,184,33,11,'#193949','#b2d6ca',3)
 for(const x of [-60,0,60]){
   oval(x,-34,24,7,'#517884','#203549',2)
   line('M'+(x-16)+' -34q9 -5 19 -4','#a7d7d7',2.5)
 }
 for(const x of [-89,89])box(x-6,-232,12,203,5,steel(x-6,x+6),ink,4)
 box(-97,-244,194,29,9,enamel(-97,97),ink,5)
 line('M-90 -237H89','#e0f6d9',3)
 for(const x of [-60,0,60])oval(x,-223,28,10,'#173d50','#8eb9ad',3)
 parkedUmbrella(-60,-.046,1.032,'#ce585b','#ffb49c','#8a3f54')
 parkedUmbrella(0,-.015,.933,'#e69638','#fff0ae','#a85531')
})
sprite('Shaft',-12,-852,24,868,()=>{
 box(-7,-843,14,850,5,h(-7,7,'#668693','#dceff3','#7894a3'),'#323446',4)
 line('M-2 -835 V-49','#ffffffef',3.4)
 box(-10,-246,20,25,4,h(-9,9,'#466a7b','#d0e7ed','#506474'),'#323446',3)
})
// The upper grip goes behind the curled fingers. The crook starts
// at the mint ferrule and passes in front of the knit cuff.
sprite('Hook',-24,-70,48,113,()=>{
 line('M0 -46L0 36',ink,29)
 line('M0 -46L0 36',h(-12,12,'#97b9c6','#f4faf8','#b2cfd8'),20.5)
 box(-15,-56,30,16,4,brass(-14,14),ink,4.2)
})
sprite('Crook',-21,27,114,87,()=>{
 const curve='M0 47 L0 52 C0 100 68 102 68 56'
 line(curve,ink,29);line(curve,h(-11,84,'#acd0da','#fffef9','#e1f0f3','#96bbcb'),20.5)
 line('M-4 46 L-4 58 Q-3 88 32 90','#ffffff',4.5)
 line('M68 59V54',ink,30);line('M68 59V54',mint,20)
 box(-13,31,26,13,3,mint,ink,3.8)
})
sprite('Folded',-63,-29,126,565,()=>{
 // Through the folded vinyl the far ribs are fainter than the edge
 // nearest the viewer. Leave the steel tube visible under both.
 const pvc='M-2 5 Q23 155 48 506 Q32 494 13 478 L3 519 Q-13 500 -35 498 L-47 507 Q-28 183 -2 5Z'
 draw(pvc,h(-45,43,'#8bc4dfbc','#ecffffc9','#83bddb87','#e3ffffcf'),'#345a71',5)
 inside(pvc,()=>{
   fill('M-1 17 Q-17 302 -37 499 L-7 486 L9 509Z','#4d90b94d')
   fill('M4 117 Q7 310 17 475 L37 489Z','#fffefca0')
   line('M1 29 L31 489 M-1 68 L-12 502','#3d709585',3.7)
   line('M-2 33 L13 478 M-3 50 L-35 498','#4f829e',4)
   line('M0 62 L7 461 M-7 113L-17 298 M-23 379 L-31 474','#eeffff',4)
   fill('M-48 358H44L30 371L5 366L-40 390Z','#264d7d38')
   line('M-37 377L-14 361M8 315L22 291 M-13 305L4 320','#4394a994',3.6)
   line('M24 407L30 462 M-17 431L-20 457 M-10 175L-5 116','#ffffffec',6)
   for(const [x,y] of [[-23,394],[22,276],[-13,241],[31,440]]){
     oval(x,y,3.3,6,'#cdf9ffae','#659aac',1.5);oval(x-1,y-2,1.4,2.3,'white',null)
   }
 })
 for(const [x,y] of [[-46,506],[-35,498],[3,519],[13,478],[47,505]])
   oval(x,y,4.4,5.2,cream,'#355779',2.8)
 box(-38,321,76,36,9,h(-39,39,'#7dabc3','#c7f6fd','#ecffff','#9bc9dd'),'#335b81',4)
 line('M-27 326H27','#f9ffff',3)
 draw('M-34 327 H15 Q27 339 15 351 H-34Z','#b6e7ee','#4e819b',2.5)
 oval(11,339,7,7,brass(4,18),ink,3)
})
sprite('Dome',-418,-53,836,447,()=>{
 const cap='M-397 340 C-368 122 -189 -3 0 0 C190 -3 368 122 397 340 Q315 292 218 354 Q110 310 0 370 Q-107 309 -218 354 Q-312 295 -397 340Z'
 draw('M-397 340 Q-235 226 0 281 Q237 225 397 340 Q0 -228 -397 340Z','#d4effe5c','#53799a',5)
 for(let x of [-396,-219,220,396])line('M0 139 L'+x+' 336','#476c8477',5)
 draw(cap,v(0,368,'#ebffffb0','#90e3f9a8','#589acf71','#c2fbff93'),'#355779',8)
 inside(cap,()=>{
  fill('M-362 342 Q-219 11 4 4 Q-255 156 -279 347Z M14 6 Q275 143 318 334 L373 331 Q273 80 14 6Z','#ffffff73')
  fill('M0 0 L0 375 L218 358 Q215 70 0 0Z','#6696c020')
  line('M-317 163 Q-248 62 -107 29 M-335 205 L-327 190 M91 27 Q178 47 239 107','#ffffffdd',13)
  for(let i=0;i<22;i++){let x=sin(12*i+.21)*347,y=55+i*13
    oval(x,y,5+i%4,10+i%6,'#85cdea99','#518ab4',2.5);oval(x-2,y-4,3,4,'white',null)}
 })
 for(let x of [-218,0,218]){let p='M0 0 Q'+(.87*x)+' 33 '+x+' '+(x===0?369:353);line(p,'#3c6c8d',5);line(p,'#ebffff',2)}
 line('M-396 339 Q-312 295 -218 354 Q-107 309 0 370 Q110 310 218 354 Q315 292 396 340','#f7ffff',5)
 for(let i=-2;i<=2;i++)oval([-397,-218,0,218,397][i+2],370-Math.abs(i)*15,9,13,cream,'#325369',4)
})

// The florist's window, foliage and a brass-trimmed enamel can.
sprite('Conservatory',-428,-1388,856,1400,()=>{
 const arch='M-377 -42 L-377 -948 C-377 -1489 377 -1489 377 -948 L377 -42Z'
 draw(arch,v(-1350,0,'#64998b','#bae6c8','#ffe9ab','#fff7dda0','#7eac8a'),'#493837',10)
 inside(arch,()=>{
  fill('M-388 -779 L188 -1354 H313 L-390 -651Z M-380 -598 L372 -1351 L375 -1315 L-380 -559Z','#ffffeda0')
  for(let i=-2;i<=2;i++){line('M0 -932 L'+i*374+' -1360 M'+i*158+' -934 v934','#477d66',17);line('M0 -932 L'+i*374+' -1360 M'+i*158+' -934 v934','#e1da91',6)}
  for(let j=0;j<3;j++){let y=-932+332*j;line('M-396 '+y+' h800','#356852',19);line('M-392 '+(y-3)+' h800','#eadb95',6)}
  oval(0,-930,160,172,null,'#457859',13)
  for(let i=0;i<16;i++)glow(303*sin(i*1.74),-1220+i*72,28+i%3*25,'#fffaccdb')
 })
 line(arch,'#cca461',5)
 for(let sign of [-1,1]){
  at(sign*382,-965,0,sign,()=>{
   line('M-40 -156 Q39 -59 -18 115 T-7 416','#456941',9)
   for(let i=0;i<8;i++){sprig(-25+11*sin(4*i),-64+i*59,.56,.9+sin(i),i%3)}
   petals(-29,-119,.7,.2,true);petals(-3,4,.48)
  },1)
 }
 box(-406,-98,812,79,19,h(-407,406,'#5d7b4b','#d6bd78','#85a465'),ink,7)
})
sprite('Bush',-203,-376,418,390,()=>{
 for(let i=-3;i<=3;i++)leaf(19*i,-131,i*.45,1.75-.09*Math.abs(i),Math.abs(i)%3)
 petals(-64,-237,.64,.3,true);petals(34,-282,.66,-.1);petals(81,-194,.52,1,true)
 vessel(0,0,.96)
})
sprite('Pot',-140,-182,280,204,()=>vessel(0,0,1))
sprite('Lily',-145,-312,300,356,()=>{
 line('M0 8 Q-31 -147 28 -218','#344633',15);line('M0 8 Q-31 -147 28 -218','#9abd52',7)
 leaf(-6,4,-.76,1.65);leaf(-5,3,.79,1.54,1);leaf(-5,-81,-.8,1.26,1)
 leaf(-5,-53,.35,1.2)
 petals(29,-210,1.06,.46)
 petals(-59,-132,.7,-.26)
})
sprite('LilyBud',-135,-296,280,322,()=>{
 line('M0 8 Q-31 -147 28 -218','#526538',12)
 leaf(-6,4,-.76,1.65);leaf(-5,3,.79,1.54,1);leaf(-5,-81,-.8,1.26,1)
 draw('M7 -151 Q-27 -214 39 -264 Q77 -185 7 -151Z',v(-260,-155,'#fffcf2','#f8edaa','#779639'))
 line('M36 -248 Q34 -196 9 -161','#c9b471',4)
})
sprite('Can',-152,-58,474,320,()=>{
 const handle='M-109 128 Q-119 -34 -1 -13 Q115 -19 82 102'
 line(handle,ink,35);line(handle,brass(-99,88),23);line('M-104 39 Q-84 -26 0 -16','#fff7bc',5)
 draw('M54 108 L160 105 Q201 82 241 -1 L267 8 Q229 150 147 190 L54 219Z',v(12,204,'#c4f7ce','#5eb2a2','#226469'),ink,7)
 line('M145 130 Q212 92 242 20','#dfffc9',8)
 at(256,5,.46,1,()=>{
  draw('M-16 18 Q-21 1 -49 -12 H48 Q20 -2 16 19Z',brass(-35,44))
  box(-54,-26,108,21,9,'#ffdb79')
  for(let i=-2;i<3;i++)oval(i*17,-16,4,4,brown,null)
 })
 draw('M-125 84 Q-146 174 -108 220 Q11 254 112 211 Q133 141 99 83Z',h(-128,117,'#2c706e','#72ceb1','#a8e9cb','#46aa99','#27616b'),ink,7)
 line('M-115 192 Q-8 231 116 190',gold,7)
 line('M-93 119 Q-102 148 -92 172','#d8ffe3',12)
 oval(-12,86,120,24,'#234c53');oval(-9,89,98,15,'#74c0ba',null)
 line('M-131 82 Q-92 118 108 85',gold,9)
 badge(1,159,40)
})
// A mint mechanical keyboard, a lit gaming chair and a three-quarter monitor.
sprite('Chair',-353,-976,706,988,()=>{
 box(-27,-203,54,150,11,h(-29,30,'#302a3c','#675c75','#302436'))
 for(let side of [-1,1]){
   line('M0 -80 L'+side*169+' -27',ink,32)
   line('M0 -80 L'+side*169+' -27','#615869',21)
   oval(side*169,-19,23,22,'#343141',ink,6);oval(side*169,-19,10,10,'#94c9c2',null)
 }
 box(-244,-277,488,69,28,v(-277,-209,'#687598','#323241'),ink,7)
 const d='M-274 -267 L-316 -651 L-220 -904 Q-207 -950 -145 -950 H145 Q211 -950 228 -904 L316 -651 L262 -267Z'
 draw(d,h(-291,308,'#294452','#517a84','#242937','#252535','#586781','#223347'),ink,10)
 line('M-261 -289 L-287 -637 L-201 -874 Q-180 -937 -110 -923 H111 Q192 -933 208 -853 L288 -637 L267 -286','#b7f4dd',18)
 for(let sign of [-1,1])at(sign*274,-626,sign*.2,1,()=>{box(-53,-66,106,383,42,v(-32,451,'#283146','#7ccaca','#424266','#322d44'),ink,7);line('M-24 -31 V279','#b8ffdd',8)})
})
// One camera for every surface on the desk. X along the front edge, Y up,
// Z away from the viewer. Bake the projection once, before packing the atlas.
const deskOrigin=[440,1100], keysOrigin=[284,1060], monitorOrigin=[695,1100]
function project([ox,oy],x,y,z){
 const f=2150/(2150+z)
 return [440+x*f-ox,155+(945-y)*f-oy]
}
const level=(origin,y)=>(x,z)=>project(origin,x,y,z)
// A round corner belongs to the plane, so project it with the other edges.
function surface(map,a,b,u,w,r,...style){
 const d=new Path2D()
 for(const [x,y,k] of [[u-r,w-r,0],[a+r,w-r,1],[a+r,b+r,2],[u-r,b+r,3]]){
  for(let j=0;j<=6;j++){
   const t=(k+j/6)*PI/2, p=map(x+r*cos(t),y+r*sin(t))
   if(!k&&!j)d.moveTo(...p)
   else d.lineTo(...p)
  }
 }
 d.closePath()
 draw(d,...style)
}
function edge(p,q,col,w){
 let d=new Path2D();d.moveTo(...p);d.lineTo(...q);line(d,col,w)
}
sprite('Desk',-428,-115,856,516,()=>{
 for(let x of [-359,308]){
  box(x,59,57,328,16,h(x,x+56,'#413045','#76524a','#352939'))
  box(x-8,334,73,55,12,brass(x-5,x+66))
 }
 const top=level(deskOrigin,0), pad=level(deskOrigin,4)
 surface(level(deskOrigin,-31),-391,-130,391,250,34,v(32,98,'#f6be74','#db8063','#784446'),ink,8)
 surface(top,-391,-130,391,250,34,v(-100,65,'#daa480','#ffe7b7'),ink,6)
 edge(top(-350,-115),top(350,-115),'#fff6d1',4)
 line('M-383 76 H372','#f69260',5)
 surface(pad,-306,-88,145,204,27,h(-310,145,'#526b85','#4b4663','#34324b'),ink,4)
 edge(pad(-277,-69),pad(113,-69),h(-277,113,'#db9adb','#88ecfa','#b3f8b7'),5)
 oval(-338,0,42,11,'#642f4252',null)
})
sprite('Keys',-154,-60,308,118,()=>{
 const deck=level(keysOrigin,14), cap=level(keysOrigin,21)
 surface(level(keysOrigin,3),-299,-25,-18,152,16,'#534251')
 surface(deck,-299,-25,-18,152,16,'#abd9ce',ink,4)
 // The long space key is nearest the player, at the far edge.
 for(let i=3;i>=0;i--)for(let j=0;j<11;j++){
  if(i===3&&j>1&&j<8)continue
  const x=-289+24*j,z=-11+i*38,span=i===3&&j===1?165:21
  const col=(i===0&&j===0)||(j===10&&i===2)?'#ffa384':(i>1&&j%3===0?'#a5e9ea':'#fff8e5')
  surface(cap,x,z,x+span,z+31,5,col,'#48465b',2.5)
 }
})
sprite('Mouse',-60,-57,120,110,()=>{
 oval(0,7,48,37,'#21192a99',null)
 oval(0,-3,44,36,v(-38,34,'#ffffff','#b0e3db','#7196bd'))
 line('M0 32 V6 M-41 0 Q-10 -10 41 0','#544056',3)
 box(-7,0,14,21,5,'#fea781',ink,3)
 line('M-27 12 Q-19 25 -10 24','#dcfff8',4)
})

// Rear face towards us, LCD towards the player. The base and panel turn
// around the same vertical column. Keep the near edge on the left.
const yaw=.535, cs=cos(yaw),sn=sin(yaw)
const monitor=(u,y,d)=>project(monitorOrigin,247+cs*u+sn*d,y,24+sn*u-cs*d)
const back=d=>(u,y)=>monitor(u,y,d),foot=y=>(u,d)=>monitor(u,y,d)
// A reversed depth sign makes the far edge taller. Check the projected
// panel and all corners of its foot before writing either atlas file.
const panelHeight=u=>back(0)(u,128)[1]-back(0)(u,342)[1]
if(panelHeight(-178)<=panelHeight(178))throw Error('reversed display perspective')
for(let u of [-94,90])for(let d of [-24,93]){
 if(Math.abs(247+cs*u+sn*d)>391 || 24+sn*u-cs*d < -130 || 24+sn*u-cs*d > 250)
  throw Error('monitor base outside desk')
}
sprite('Monitor',-186,-418,372,484,()=>{
 const shell=back(0), rim=back(-18)
 const dark='#30283d'
 // Contact shadow and bevel lie flat on the same plane as the keyboard.
 surface(foot(0),-102,-31,98,99,18,'#45274654',null)
 surface(foot(1),-94,-24,90,93,15,'#323147',dark,5)
 surface(foot(12),-94,-24,90,93,15,grad(-80,-32,94,21,'#989bc0','#554e70','#34334e'),dark,4)
 edge(foot(12)(-68,80),foot(12)(68,80),'#94fbea',5)
 // Extruded bezel. The small gleam on the LCD side picks up the key presses.
 surface(rim,-178,128,178,342,16,'#96a4bd',dark,7)
 surface(back(-10),-178,128,178,342,16,'#a7e3ee',dark,3)
 edge(rim(-173,146),rim(-173,319),'#e4ffff',6)
 surface(shell,-178,128,178,342,16,grad(-130,-336,73,-127,'#8d9dbc','#474865','#27293e','#635376'),dark,7)
 surface(shell,-163,144,163,327,10,null,h(-139,130,'#b8b1f8','#50e5e4','#a8ffb2'),6)
 for(let side of [-1,1])for(let i=0;i<4;i++)
  edge(shell(83*side,162+7*i),shell(137*side,162+7*i),'#241e37',3)
 const p=shell(0,261),q=shell(1,261),b=shell(0,260)
 c.save();c.transform(q[0]-p[0],q[1]-p[1],b[0]-p[0],b[1]-p[1],...p)
 badge(0,0,41);c.restore()
 surface(back(6),-47,133,47,198,10,'#434364',dark,4)
 surface(back(17),-42,141,42,190,9,'#74718e',dark,4)
 // Join the side and top faces of the stand to the mounting plate.
 surface((d,y)=>monitor(-28,y,d),15,12,42,177,4,'#454058',dark,4)
 surface(foot(177),-28,15,28,42,4,'#8789a6',dark,4)
 surface(back(42),-28,12,28,177,5,h(-17,54,'#726984','#474461','#333047'),dark,4)
 edge(monitor(-19,28,42),monitor(-19,165,42),'#a8adc7',4)
})

sprite('Cup',-63,-171,126,189,()=>{
 line('M0 -79 L-16 -158',ink,13)
 draw('M-45 -105 L-36 -4 Q-4 11 39 -4 L47 -105Z',h(-45,48,'#9d7747','#f8eabd','#c38d54'))
 for(let j=0;j<7;j++)oval(-26+9*j,-15-14*(j%2),7,7,ink,null)
 box(-54,-117,108,20,7,'#fff7da');badge(0,-68,24)
})
sprite('Card',-64,-86,128,172,()=>{
 box(-56,-78,112,156,16,v(-78,78,'#c5fff7','#4799a0','#415270'),ink,7)
 box(-46,-68,92,136,12,null,cream,4);star(0,-4,1.21,gold,brown)
 for(let i of [-1,1])oval(30*i,50*i,6,6,cream,null)
})
sprite('Press',-23,-18,46,36,()=>{box(-15,-11,30,22,4,'#fff9b6','#79ffff',4)})
sprite('Medal',-111,-116,222,232,()=>{
 draw('M-70 0 L-105 94 L-62 83 L-24 109 L0 6 L31 109 L68 83 L104 94 L60 0Z','#e66d56')
 oval(0,-17,79,79,brass(-75,81),ink,7);oval(0,-17,62,62,'#ce7745','#fff2b1',5)
 at(0,-17,0,.87,()=>{draw('M0 -65 L19 -25 L64 -18 L31 14 L40 60 L0 37 L-40 60 L-31 14 L-64 -18 L-19 -25Z','#fff7b8','#824724',4)})
})

// A little recital stage. The mic is split from the character, below her fingers.
sprite('Arc',-424,-1468,848,1494,()=>{
 for(let i of [-1,1])at(i*358,-327,0,i,()=>{
  const d='M-30 250 Q-77 -123 -20 -428 Q-106 -742 -211 -1001 L-23 -952 Q26 -749 27 -477 L43 234 Q4 268 -30 250Z'
  draw(d,h(-155,40,'#84374b','#ba5761','#642c4d','#a43558','#562441'),ink,6)
  line('M-163 -979 Q-26 -749 -9 -526 M4 -403 Q-18 -192 9 221','#ef9d76',9)
  box(-44,-456,88,36,13,brass(-46,44));oval(-30,-438,24,27,cream,brown,6)
 },1)
 let rail='M-395 -90 V-1024 C-395 -1565 395 -1565 395 -1024 V-90'
 line(rail,ink,30);line(rail,brass(-408,403),18)
 for(let i=0;i<17;i++){
  const t=PI*i/16,x=-394*cos(t),y=-1026-sin(t)*403
  glow(x,y,42,'#fff6bdce');oval(x,y,15,15,i%2?'#ffbf87':'#fffacb',brown,4)
 }
 for(let x of [-342,322,-198,220]){
  const y=-1424+x*x*.00153,h=Math.abs(x)>250?156:90
  line('M'+x+' '+y+'v'+h,gold,4);star(x,y+h,1.1)
 }
 oval(0,-75,410,97,'#4e253f',ink,7)
 oval(0,-114,410,99,v(-195,-7,'#753952','#c96a6c'),gold,9)
 for(let i=-6;i<=6;i++){let x=61*i;oval(x,-35-x*x*.00032,10,10,cream,brown,4)}
})
sprite('Spot',-183,-18,366,1288,()=>{
 fill('M-20 0 L-179 1211 Q-4 1304 180 1211 L20 0Z',v(0,1203,'#fffcd581','#fdf68c50','#fabeba12'))
})
sprite('Mic',-63,-192,126,321,()=>{
 draw('M-32 -91 L-18 101 Q0 133 19 101 L33 -91Z',h(-28,32,'#3d776a','#c9ffc7','#acd570','#508878','#2e5554'),ink,6)
 box(-24,74,48,27,6,brass(-24,24))
 box(-38,-105,76,46,9,brass(-38,38))
 box(-39,-83,78,19,4,'#526657',ink,4)
 box(-43,-93,86,12,5,'#ffe38b',brown,3)
 const head='M-38 -94 Q-62 -124 -47 -158 C-27 -198 30 -197 46 -157 Q61 -124 36 -94Z'
 draw(head,grad(-37,-163,41,-100,'#fffbf1','#fff7d6','#94ad99','#52767d'),ink,6)
 inside(head,()=>{
  for(let i=-10;i<=10;i++){
   line('M'+(11*i-48)+' -185 l84 100 M'+(11*i+48)+' -185 l-84 100','#5265659e',2.5)
  }
  fill('M-37 -100 L-17 -182 L-4 -185 L-18 -86Z','#fffbe39c')
 })
 line('M-49 -124 Q0 -115 48 -125',ink,12)
 line('M-49 -124 Q0 -115 48 -125',gold,6)
 box(-11,-52,22,31,5,ink);oval(0,-42,5,5,'#ceff93',null)
})
for(let [i,col] of ['#f3bf57','#92e7bc','#ff9c8b'].entries()){
 sprite('Note'+i,-69,-90,138,180,()=>{
  let d=i===1?'M-45 -45 L42 -77 L42 35 C42 77 -23 80 -16 43 Q-14 16 22 18 L22 -36 L-22 -21 L-22 51 C-25 86 -80 81 -61 44 Q-57 30 -45 30Z':'M-7 -72 C5 -53 59 -64 47 -7 Q40 -23 14 -25 L14 41 C11 75 -46 85 -51 51 Q-54 21 -7 18 Z'
  line(d,'#fff8cf',12);draw(d,v(-67,67,'#fff1af',col,col),ink,5)
 })
}
// A folded microfibre cloth. Its upper fold touches the lens; the lower
// corner has its own pivot so it can swing behind the wiping fingers.
sprite('Kerchief',-86,-78,174,168,()=>{
 const d='M-71 -24 Q-77 -35 -63 -42 L-29 -63 Q-21 -67 -8 -58 L56 -42 Q69 -40 67 -25 L65 28 Q72 43 56 44 L23 54 Q11 68 -4 59 L-55 32 Q-72 27 -68 15Z'
 draw(d,grad(-42,-56,42,61,'#ffffdf','#b4eddb','#68bba8','#4c958f'),'#3c4145',4.8)
 inside(d,()=>{
   fill('M-32 -65 L-14 13 L-48 39 L-38 -69 M-3 -60 L32 5 L16 55 L57 2Z','#3d9a985f')
   fill('M-29 -60 Q2 -30 2 21 L-4 51 L-14 7Z M51 -45 L63 -14 L48 5Z','#ffffff91')
   line('M-62 28 L-59 -27 L-25 -53 L57 -32 L55 32 L13 46','#fff8d7',4)
   for(let i=0;i<9;i++)line('M-49 '+(-22+i*6)+'l0 2','#3f8582',2)
   sprig(-33,-10,.166,-.27,0)
 })
})
sprite('Hem',-64,-12,126,144,()=>{
 const d='M-49 -7 L29 0 Q25 31 46 58 Q58 70 41 76 L24 84 Q16 106 1 105 L-41 116 Q-55 118 -48 98 Q-31 40 -49 -7Z'
 draw(d,grad(-43,5,35,107,'#51847c','#8bd4c0','#c6efce'),'#354449',4)
 inside(d,()=>{
   fill('M-40 0 Q-8 42 -38 111 L-12 107 Q0 46 -10 0Z M16 0 Q8 66 1 102 L24 82Z','#448b85a8')
   line('M-48 106 L-3 93 L17 75 L46 64','#fffad1',4)
 })
})
sprite('NoseWire',-37,-19,74,38,()=>{
 const curve='M-31 3 Q-6 -15 30 3'
 line(curve,'#402825',8)
 line(curve,brass(-32,32),3)
})
sprite('Lens',-72,-46,144,92,()=>{
 const d='M-61 -10 Q-61 -37 0 -34 Q59 -31 61 -8 Q62 32 1 32 Q-61 34 -61 -10Z'
 draw(d,grad(-20,-33,18,33,'#eaffffdb','#c9e7f496','#68abc685','#fffcdebd'),'#715142',3.6)
 inside(d,()=>{
  line('M-42 35 L-6 -36 M-8 38 L29 -37','#edfffa86',9)
  line('M-50 11 Q-35 31 9 26','#ffefbb',4)
 })
})
// A small garden terrace. Leave a quiet sky over the beret for the burst.
sprite('Twilight',-429,-1473,858,1500,()=>{
 const a='M-411 -66 L-411 -1090 C-411 -1575 411 -1575 411 -1090 L411 -66 Q408 15 315 15 H-315 Q-408 15 -411 -66Z'
 draw(a,v(-1470,-26,'#070814','#12182e','#34345b','#d6798b','#ffd58e'),'#352942',9)
 inside(a,()=>{
  glow(-263,-810,374,'#889bfb45');glow(238,-602,383,'#fd98a43e')
  for(let i=0;i<109;i++){
   const x=393*sin(3.7*i+.1), y=-1440+967*((i*137)%211)/211
   oval(x,y,1+i%3,1+i%3,i%3?'#fff4c68a':'#b1fbec99',null)
  }
  // New moon and the last low clouds of the evening.
  fill('M-278 -999 A47 47 0 1 0 -252 -917 A55 55 0 1 1 -278 -999Z','#ffedb9')
  for(let i=0;i<6;i++){
   let y=-633+63*i
   oval(316*cos(i*4),y,186,11,'#fdd9c124',null)
  }
  for(let k=0;k<2;k++)for(let i=0;i<17;i++){
   let x=-437+i*54+21*k,y=-372+89*k+sin(5*i+3*k)*75
   box(x,y,63,381,3,k?'#282d50':'#53507c',null)
   for(let j=0;j<9;j++)if(sin(j*17+i*4+k)>-.1)
     box(x+9+17*(j%3),y+13+24*Math.floor(j/3),9,13,2,i%3?'#ffce8f':'#ff96a2',null)
  }
  box(-415,-138,830,176,6,v(-150,12,'#2c3349','#544862','#35334a'),null)
  for(let i=0;i<6;i++)line('M-418 '+(-115+i*i*5)+'h836','#dabebd37',3)
  for(let k of [-1,1])for(let j=0;j<7;j++)
    sprig(k*(390-20*j),-129,.37+.15*sin(j*3),.32*k,1)
  for(let x=-417;x<450;x+=150)box(x,-523,12,388,4,'#302c42','#161f37',3)
  box(-419,-532,838,24,9,'#39314c','#25253e',4)
  line('M-417 -438 Q-263 -266 -59 -423 Q183 -303 414 -483','#211f38',4)
  for(let i=0;i<18;i++){
   let t=i/9,x=i<9?-418+330*t:-59+472*(t-1)
   let y=i<9?-432+343*t-328*t*t:-419+240*(t-1)-300*(t-1)*(t-1)
   glow(x,y+10,37,'#ffc3589c');oval(x,y+11,6,10,'#fff9c9','#c28950',2)
  }
 })
 line(a,'#e7bc73',3)
})
// The instant print uses the neutral render already distributed with the
// pet. There is no remote image, runtime font or network dependency.
sprite('Stand',-100,-40,200,363,()=>{
 oval(0,298,96,13,'#100e2194',null)
 box(-8,-20,16,312,4,h(-8,8,'#7b4932','#e1bd78','#9f704d'),'#2c2031',4)
 draw('M-32 192 L-38 268 L-78 284 L-78 296 Q-2 308 78 296 L78 284 L38 268 L32 192Z',h(-65,66,'#642039','#c3503d','#e9764b','#972c32'),ink,5)
 box(-40,185,80,24,8,brass(-40,40),ink,4)
 line('M-62 286 Q0 297 64 286','#ffd38d',5)
 badge(0,239,21)
})
sprite('Rocket',-108,-393,216,414,()=>{
 box(-42,-293,84,293,11,h(-41,42,'#151a29','#383641','#504553','#252337','#131424'),'#171323',6)
 box(-44,-32,88,22,4,brass(-41,42),ink,4)
 draw('M-62 -273 Q-42 -317 0 -376 Q48 -313 62 -273 Q-4 -261 -62 -273Z',h(-62,56,'#211c35','#44334b','#18182b'),'#130e20',6)
 line('M-51 -275 Q0 -266 53 -275',gold,6)
 at(0,-151,-.098,1,()=>{
   box(-87,-102,178,222,4,'#16142588',null)
   c.imageSmoothingQuality='high'
   c.drawImage(print,-92,-109,184,224)
 })
 // Keep the tie below both faces and above the two signatures.
 for(let i of [0,8]){
   let tape='M-93 '+(-91-i)+' Q-1 '+(-85-i)+' 91 '+(-94-i)
   line(tape,'#784028',5.4);line(tape,'#f8cc75',3)
 }
})
sprite('Lighter',-130,-46,186,91,()=>{
 // Slim enough to close a hand around. The moving key seats in the
 // brass collar. The barrel and its flame share a centre at (-110,-4).
 box(-114,-11,70,14,4,v(-11,3,'#564453','#bfb1a5','#756271','#392d3b'),ink,3)
 line('M-108 -6v4 M-101 -6v4','#362839',2.6)
 draw('M-46 -14 L31 -11 C43 -11 44 10 32 12 L-46 14 Z',
      v(-14,14,'#a53231','#ff915b','#ef5942','#993039'),ink,3.2)
 line('M25 -7L32 -6','#ffdc90',2.4)
 line('M-26 -13L-17 -12 M-26 13L-17 12','#922f32',3.5)
 box(-51,-13,8,19,2,brass(-51,-43),ink,2.5)
 box(-45,-16,8,31,2,brass(-45,-37),ink,2.5)
 line('M33 -10 Q40 -2 34 10','#ffce79',2.8)
})
sprite('Flame',-39,-91,78,105,()=>{
 glow(0,-33,38,'#ff922ca9')
 fill('M-8 0 C-31 -21 3 -54 -4 -79 C12 -61 28 -34 13 -5 Q6 5 -8 0Z',v(-70,-1,'#ff8a24','#ffde44','#75cfff'))
 fill('M1 0 Q-12 -11 4 -47 Q18 -13 4 -1Z','#ffffea')
})
sprite('Wick',-11,-35,91,119,()=>{
 line('M3 -4 Q19 -6 62 65','#281b2b',9)
 line('M3 -4 Q19 -6 62 65','#ffdda8',4)
})

for(let i=0;i<3;i++){
 const bright=['#fff9d5','#fff2b0','#ffd494'][i],med=['#ffc068','#ffc274','#ff8130'][i]
 sprite('Ember'+i,-26,-26,52,52,()=>{
   glow(0,0,25,med+'cf')
   oval(0,0,8,8,bright,null);oval(0,0,4,4,'#fffff7',null)
 })
 sprite('Streak'+i,-12,-6,24,84,()=>{
   fill('M-7 1 Q0 -8 7 1 L0 75Z',v(0,75,bright,med+'ac',med+'00'))
   fill('M-3 1 L3 1 L0 48Z',v(0,48,'#fffef9','#ffffff00'))
 })
}

// Draw the message from hand-lettered pen strokes. Each short segment
// also seeds a string of individual sparks that can separate as they fall.
const sparkPoints=[]
const lettering=[
 [ [[-13,-128],[-11,-72],[-12,-31]], [[-9,-84],[28,-90],[89,-97]],
   [[-126,-19],[-66,-26],[44,-36],[124,-38]], [[-11,-30],[-10,21],[-12,79],[-13,129]],
   [[13,4],[48,21],[81,49]] ],
 [ [[-67,-124],[-103,-66],[-125,-39],[-66,-52]],
   [[-49,-80],[-82,-26],[-122,24],[-53,5]], [[-127,89],[-90,69],[-56,50]],
   [[-26,-100],[26,-107],[91,-111],[81,-32]], [[-16,-64],[79,-72]],
   [[-44,-19],[40,-29],[127,-37]],
   [[29,-23],[30,64],[28,118],[1,102]], [[-32,6],[-7,27]],
   [[3,48],[-24,74],[-57,95]], [[100,-1],[66,28]], [[37,4],[59,44],[91,75],[134,98]] ]
]
for(const [i,strokes] of lettering.entries()){
 let n=0
 const paths=strokes.map(points=>{
  let d=new Path2D()
  d.moveTo(...points[0])
  for(let k=1;k<points.length;k++){
   const [x,y]=points[k-1],[u,w]=points[k],steps=Math.ceil(Math.hypot(x-u,y-w)/7)
   for(let j=1;j<=steps;j++){
    n++
    const a=Math.round(x+(u-x)*j/steps+sin(n*2.932)*.9)
    const b=Math.round(y+(w-y)*j/steps+cos(n*1.747)*.8)
    d.lineTo(a,b);sparkPoints.push([a,b,i])
   }
  }
  return d
 })
 sprite('Word'+i,-160,-167,320,334,()=>{
  c.shadowColor='#ff9a2c';c.shadowBlur=14
  for(let d of paths)line(d,'#ffb74460',19)
  c.shadowBlur=0
  for(let d of paths){line(d,'#ffd484',11);line(d,'#ffefbb',7);line(d,'#fffff1',4)}
 })
}


// Ulnar profiles for the wish. The origin is the centre of the knitted
// cuff. In each local frame the contact edge runs 64 units from the wrist.
for(const i of [0,1])sprite('Wish'+i,i?-70:-26,-126,96,152,()=>{
 c.scale(i?-1:1,1)
 c.translate(64,0)
 const outline='M-80 -9 C-69 -19 -61 -26 -56 -39 Q-53 -49 -49 -57 L-41 -76 Q-39 -81 -35 -80 L-29 -96 Q-27 -102 -22 -100 L-18 -110 C-16 -115 -10 -116 -8 -110 Q-2 -113 -.3 -105 L-.3 -36 Q-1 -24 -15 -19 L-34 -12 Q-41 -9 -53 17Z'
 fill(outline,h(-64,0,'#eead9f','#ffe1d7','#fff7ef','#fffaf4','#ffc6b6'))
 inside(outline,()=>{
   fill('M-85 -5 L-78 -24 C-65 -21 -62 -37 -50 -51 Q-49 -41 -59 -25 L-71 -5Z M-46 -81 Q-44 -63 -49 -58 L-40 -61 L-34 -86Z M-32 -99 L-35 -73 L-20 -104Z','#ed9c8580')
   fill('M1 -113 C-8 -93 -3 -63 -7 -58 Q-10 -51 -7 -38 Q-9 -28 -27 -21 Q-47 -15 -51 -1 L-50 20 H6Z','#e3827259')
   fill('M-86 -17 Q-64 -10 -50 13 L-52 22 H-85Z','#b8685d72')
   fill('M-45 -38 Q-39 -51 -29 -49 Q-36 -46 -45 -30Z M-30 -76 L-24 -95 L-27 -78Z','#fffdf8ce')
   line('M-35 -80 Q-37 -65 -43 -55 M-22 -100 C-26 -79 -31 -73 -31 -58 M-8 -110 Q-11 -85 -18 -61','#bf6155',1.85)
   line('M-39 -73 L-41 -68 M-27 -94 L-29 -88 M-14 -108 L-16 -102 M-4 -103 L-4 -98','#fffcf5',2.7)
   line('M-39 -60 l4 1 M-27 -71 l4 1 M-14 -77 l4 1 M-10 -32 Q-13 -27 -20 -27','#e5a296',1.2)
 })
 line(outline,'#4d292a',3.8)
 line('M-.3 -104 L-.3 -36','#8b4940',2.1)
})



// Props for the ten-scene tour and the echo gesture. All lettering is
// baked once so the desktop app has no dependency on installed fonts.
function label(text,x,y,size,col=ink,font='Hiragino Sans GB'){
 c.save();c.font='bold '+size+'px "'+font+'"';c.textAlign='center';c.textBaseline='middle'
 c.fillStyle=col;c.fillText(text,x,y);c.restore()
}
const teal='#255753',lime='#e3f886',navy='#273148'
// Ribbed mat, reusable flask and a silk tie on an elastic band.
sprite('Mat',-412,-96,824,150,()=>{
 const rim='M-326 -86H326 Q345 -86 352 -70 L403 25 Q412 47 384 48H-384Q-412 47 -403 25L-352 -70Q-345 -86 -326 -86Z'
 draw(rim,h(-401,401,'#385c58','#83c1ac','#3c706a','#315255'),ink,6)
 const top='M-326 -87H326Q345 -87 352 -71L403 20Q410 34 384 34H-384Q-410 34 -403 20L-352 -71Q-345 -87 -326 -87Z'
 draw(top,v(-84,33,'#488476','#71b899','#89c7a5','#abdab0'),teal,4)
 inside(top,()=>{
   for(let i=-82;i<=32;i+=7)line('M-406 '+i+'h813','#ebffcc39',1.8)
   for(let i of [-1,1])at(312*i,-31,0,i,()=>{
      line('M-12 -51L38 62 M-28 -51L22 62','#fff0b6',6)
      star(30,12,.42,cream,teal)
   },1)
   line('M-350 24H350','#dcf5ce',2)
 })
})
sprite('Flask',-60,-201,120,219,()=>{
 oval(0,0,57,13,'#2348415e',null)
 box(-27,-183,54,54,17,null,ink,9);box(-27,-183,54,54,17,null,'#e29d65',4)
 draw('M-44 -105Q-44 -121 -24 -132V-143H24V-132Q44 -118 44 -105V-15Q45 0 0 0Q-43 0 -44 -15Z',h(-44,46,'#d17765','#ffe0ad','#fda681','#a75451'),ink,5)
 box(-36,-158,72,30,10,h(-38,38,'#225350','#598984','#255650'),ink,5)
 line('M-34 -143H34 M-40 -22H40','#f4cc82',5)
 line('M-25 -101V-53','#fff8cb9e',7)
 badge(0,-72,25)
})
sprite('Headband',-245,-61,490,153,()=>{
 const shape='M-220 6 Q-19 -87 214 -2 L227 57 Q9 -17 -214 71Z'
 draw('M-219 7L-211 80Q4 -6 220 66L214 1Z','#42243344',null)
 draw(shape,h(-218,224,'#173c44','#2c766b','#7ec39b','#368375','#215257','#163b41'),ink,5)
 inside(shape,()=>{
   for(let x=-219;x<=227;x+=7)line('M'+x+' -55l7 129','#d1ffd623',1.6)
   line('M-225 22 Q10 -78 225 14 M-225 56 Q5 -30 238 47','#faec9c',5)
   line('M-225 32Q20 -64 230 23','#fff9cc66',2.5)
   fill('M-186 -28L-139 79L-89 69L-158 -44Z M45 -64L96 66H111L63 -64Z','#fffbd628')
 })
 at(0,-11,-.02,1,()=>{
  oval(0,0,32,32,brass(-30,31),ink,4)
  oval(0,0,26,26,'#224d4e','#fff0ab',2)
  sprig(1,12,.24,.04,0)
 })
 at(-211,29,-.17,1,()=>box(-22,-22,42,48,13,v(-25,23,'#80b79b','#1f554c'),ink,4))
})
sprite('BandEnd',-99,-19,135,141,()=>{
 draw('M24 4 Q-16 28 -2 104 L-25 91L-41 116Q-64 33 3 -10Z',v(0,105,'#19494b','#6cad8f','#276359'),ink,4.5)
 line('M-15 15Q-42 51 -26 89','#c0d98f',4)
 draw('M4 -13Q-43 -17 -93 37L-72 40L-69 61Q-45 36 10 20Z',h(-84,9,'#317661','#81c4a0','#255f56'),ink,4.5)
 line('M-77 34 Q-45 7 -12 7','#ffdc84',4)
})
// Texture across the width of the spring. Its long dimension follows
// arc length in Stage; cross section stays round as the ring compresses.
sprite('Spring',0,-17,410,34,()=>{
 box(0,-17,410,34,0,v(-17,17,'#1d1828','#453745','#1d3339','#6ead99','#193c42','#222434','#211d2a'),null)
 line('M0 -14H410 M0 15H410','#201727',3)
 line('M0 -7H410','#f7c56e',3.7)
 for(let x of [0,102,205,307,410]){
   box(x-7,-14,14,28,2,brass(x-6,x+5),ink,2)
   line('M'+(x-10)+' -14v28M'+(x+10)+' -14v28','#fcd890',2)
 }
})
sprite('Handle',-39,-96,78,192,()=>{
 box(-29,-87,58,174,23,h(-27,27,'#152530','#4b575f','#322737','#211b26'),ink,5)
 box(-27,-73,54,146,19,h(-28,26,'#26444b','#61b68f','#317b68','#25464e'),navy,4)
 for(let y=-54;y<68;y+=13)line('M-22 '+y+'l44 -8','#163e44af',3)
 for(let y of [-77,66])box(-29,y,58,12,4,brass(-30,31),ink,3)
})
sprite('Pin',-46,-40,92,80,()=>{
 box(-42,-28,84,54,18,brass(-42,42),ink,4)
 box(-33,-21,66,39,15,'#243846',ink,3)
 for(let j of [-15,0,15])box(j-4,-10,8,18,4,'#d7f7aa',null)
})

sprite('Rush',-48,-54,96,108,()=>{
 for(let i of [-1,0,1])at(0,0,i*.71,i?.76:1,()=>draw('M2 0 L-15 -43Q-2 -54 14 -46Z','#ffcb51','#844633',4))
})
sprite('Breath',-62,-48,124,96,()=>{
 draw('M-55 14 Q-29 6 -35 -4C-50 -44 -4 -45 5 -27 C23 -56 66 -30 46 -2 C74 23 23 50 3 28Q-6 12 -55 22Z','#fffff9ee','#957576',4)
 line('M15 -18 Q29 -32 37 -14','#d8c6c1',5)
})
// The incoming message uses the same portrait as the firework print.
function portrait(x,y,r){
 let d=new Path2D();d.ellipse(x,y,r,r,0,0,2*PI)
 inside(d,()=>{c.imageSmoothingQuality='high'
  c.drawImage(print,60,260,406,406,x-r,y-r,2*r,2*r)
 })
 draw(d,null,'#fffaee',6)
}
// The goal and scoreboard are mounted separately from the stadium.
// All positions below use the centre of the pitch as their zero.
const arena='M-375 -52 Q-368 -139 -197 -150 Q0 -166 202 -149 Q375 -136 376 -41 L391 88 Q391 130 338 145 Q0 174 -337 145 Q-400 132 -391 86Z'
sprite('CupFinal',-403,-171,806,345,()=>{
 draw(arena,grad(-250,-152,310,111,'#25213f','#334570','#24466c','#443654'),navy,8)
 inside(arena,()=>{
   for(let j=0;j<4;j++){
     at(0,-99+j*32,0,1,()=>{
       line('M-382 14 Q0 -67 382 14','#1c2542',30)
       line('M-382 10 Q0 -71 382 10',j%2?'#47acd5':'#7dc2b1',3)
       for(let i=0;i<71;i++){
         const k=i*11-386,y=-17+34*(k/386)**2+sin(i*1.4+j*3)*5
         oval(k,y,3.4+sin(i*j),4,['#9fe1ed','#d08d9c','#f2c686','#a29ab5'][(i*47+j)%4],null)
       }
     })
   }
   for(let x of [-303,25,281])at(x,-110,0,1,()=>{
    fill('M-47 -12L-153 172H116L50 -10Z',v(-12,171,'#b1f9ff47','#c8fcff00'))
    for(let i=-2;i<3;i++){glow(i*22,0,42,'#c4f4ffb0');box(i*22-8,-6,15,12,4,'#f3ffff',null)}
   })
   draw('M-399 42Q-81 -16 397 25 L403 201H-405Z',v(6,160,'#26645c','#38a276','#a5d57e'),navy,5)
   for(let i=-6;i<5;i+=2)fill('M'+(i*85+61)+' 25l-65 153h121l30 -154Z','#11384821')
   line('M-379 57Q-82 9 393 39 M22 21L-49 116 L348 136L349 34 M49 73 L15 100 L329 119L327 58','#dfffe3ad',4)
   line('M-19 73 C-88 60 -122 92 -38 103','#e8ffca94',4)
   line('M-411 121Q-230 177 408 130','#224364',12)
 })
 line(arena,'#233047',7)
 line('M-247 -137Q0 -162 239 -136 M-342 135Q-49 169 342 135','#ffe19d',3)
})
sprite('Score',-116,-54,232,108,()=>{
 box(-111,-48,222,96,15,v(-48,48,'#202d4a','#151a31'),navy,5)
 box(-106,-43,212,86,11,null,brass(-110,111),3)
 for(let i of [-1,1])box(i*91-5,-28,10,56,4,i<0?'#78deae':'#fb9578',null)
 label('0 : 0',0,1,61,'#ffedaa','Helvetica')
})
sprite('Goal',-14,-19,279,164,()=>{
 const net='M0 1L216 11L257 135L32 125L1 111Z'
 draw(net,'#12365596','#c8e8e9',3)
 inside(net,()=>{
   for(let j=0;j<16;j++)line('M'+(j*16-10)+' -11l31 155','#d5f4ffa0',2.6)
   for(let j=0;j<9;j++)line('M0 '+(5+j*16)+'l270 14','#e2fafbb0',2.2)
   fill('M215 5L216 125L263 143Z','#14274455')
 })
 line('M0 114V0L216 10V124','#1a2740',16)
 line('M0 114V0L216 10V124','#d3e7ff',11)
 line('M-2 110V-2L214 8V120','#fffef8',6)
 line('M2 114L45 129L257 138L219 123','#c2e6dc',4)
})
sprite('Ball',-54,-54,108,108,()=>{
 oval(0,0,48,48,grad(-25,-49,20,53,'#fffefe','#fffee9','#a6c3d4','#5c7099'),navy,5)
 for(let i=0;i<5;i++)at(0,0,i*PI*.4,1,()=>{
  line('M0 -17V-34 L-32 -40 M-17 -43 L-44 -8','#475372',2.3)
  fill('M0 -29L-19 -43Q0 -53 19 -43Z',navy)
 })
 fill('M0 -19 L18 -5L11 15H-11L-18 -5Z',navy)
 glow(-18,-21,23,'#ffffffba');oval(-18,-26,7,5,'#ffffffaa',null)
})
sprite('BallTrail',-150,-32,150,64,()=>{
 fill('M-146 0L0 -28V28Z',h(-146,0,'#d0f8fc00','#fffbedb0'))
 line('M-121 3L-19 6M-88 -6L-22 -13','#fffcdda0',3)
})
sprite('Bounce',-65,-43,130,86,()=>{
 for(let i of [-1,1])at(0,0,0,i,()=>{
   line('M24 -33 Q41 -4 22 31 M42 -23Q55 -4 43 16',ink,11)
   line('M24 -33 Q41 -4 22 31 M42 -23Q55 -4 43 16','#ffea9b',5)
 },1)
})
sprite('HeadbandMic',-281,-371,562,364,()=>{
 const d='M-251 -33 C-300 -434 239 -467 254 -40'
 line(d,'#201c35',41);line(d,'#624253',29);line(d,'#ebb777',7)
})
sprite('Headset',-307,-132,614,243,()=>{
 for(let sign of [-1,1])at(246*sign,-5,.15*sign,sign,()=>{
  line('M-15 -117 Q7 -70 -7 -48',navy,24)
  line('M-15 -117 Q7 -70 -7 -48',brass(-28,12),12)
  box(-52,-81,81,169,36,h(-50,22,'#282336','#594357','#211c2a'),navy,6)
  box(-26,-68,72,148,31,h(-30,42,'#9c4f32','#f7cb87','#dab274','#985736'),ink,5)
  box(-18,-58,60,126,26,v(-68,80,'#5e5866','#31283d','#231d35'),navy,4)
  oval(11,0,24,34,'#336968','#efbd77',3)
  sprig(9,13,.234,.18,1)
  line('M6 45H18','#94ffb6',6)
  line('M-11 -36Q-8 -54 6 -51','#faeddb92',4)
 },1)
})
sprite('Boom',-23,-20,221,116,()=>{
 line('M0 0 Q40 81 130 62',navy,17);line('M0 0 Q40 81 130 62','#f7cf83',6)
 oval(0,0,15,15,brass(-15,15),navy,5)
 at(153,60,-.13,1,()=>{
   box(-43,-22,82,45,21,v(-25,22,'#594052','#372538','#242136'),navy,4)
   for(let j=0;j<3;j++)line('M'+(14+j*7)+' -9v16','#99838c',2)
   line('M-28 -4H-10','#ff9782',6)
 })
})

sprite('Freeze',-63,-17,126,132,()=>{
 for(let i=0;i<4;i++)box(-46+i*26,-10,13,70+34*(i%2),6,v(-10,97,'#293556eb','#799bceaa'),null)
})


// Outside of a hand-bound flower shop dictionary. Only the page edges
// are visible from this side of the spine.
const wine='#823549', leather='#412538'
function gilt(x,y,r){
 at(x,y,r,1,()=>{
   line('M-31 0 Q-9 -1 -5 -11Q0 -17 5 -11Q9 -1 31 0 M0 -11V8','#ffd883',3)
   star(0,-12,.26,'#fff2aa','#b5713a')
 })
}
for(let front of [true,false])sprite(front?'Binding':'Endboard',-111,-153,222,306,()=>{
 const giltEdge=grad(-98,-140,97,126,'#fff2b5','#d69c5e','#fff3b4','#d4914e','#fcd98a')
 box(-104,-146,208,292,10,leather,'#321c30',6)
 box(-101,-144,202,284,8,h(-101,101,'#4a1b2d','#a74547','#80273c','#651c34','#903444','#4d1930'),leather,3)
 inside('M-97 -141H97V137H-97Z',()=>{
   for(let j=-5;j<=5;j++){
     at(j*55,0,0,1,()=>{
       line('M-84 -144L84 144 M84 -144L-84 144','#ffd9981e',2)
     })
   }
 })
 box(-90,-132,180,260,6,null,giltEdge,4)
 box(-82,-124,164,244,8,null,'#ecbd79',1.75)
 for(let i of [-1,1])for(let j of [-1,1])at(i*86,j*128-2,0,-i,()=>{
    draw('M-15 -15L31 -15Q18 -11 18 1Q1 1 0 20Q-12 20 -15 34Z',giltEdge,'#774128',2)
    line('M-11 -10H13Q-5 -7 -10 13Z','#824531',2)
    line('M-1 38Q8 9 22 24C30 31 36 13 23 9Q13 6 16 15M4 5Q4 25 30 1','#efbc69',2.7)
 },-j)
 if(front){
   draw('M0 -120Q19 -99 52 -98L65 -78V76Q38 85 0 111Q-33 86 -65 76V-78L-52 -98Q-19 -99 0 -120Z',v(-122,111,'#702238','#53192d','#842941'),giltEdge,3)
   for(const [word,y] of [['奶',-47],['典',36]]){
     label(word,3,y+5,83,'#300e22','Songti SC')
     label(word,1,y,83,'#ffd77b','Songti SC')
     label(word,0,y-1,81,'#fff4c9','Songti SC')
   }
   gilt(0,111,0);star(0,-100,.34)
 }else{
   oval(0,-2,62,82,v(-86,88,'#361b2a','#6d2335'),giltEdge,4)
   oval(0,-2,54,74,null,'#dea558',2)
   line('M-9 59Q16 34 -7 -10','#ffd67a',4)
   leaf(1,44,.79,.5,1);leaf(3,50,-.69,.44,0);petals(-3,-21,.53,.29)
   for(let k of [-1,1]){
     gilt(0,k*111-2,k==1?0:PI)
     star(k*59,-1,.48)
   }
 }
})
sprite('BindingSide',-29,-158,58,316,()=>{
 box(-24,-150,48,300,9,h(-24,24,'#2b1621','#793345','#ac4950','#692333','#321826'),leather,4)
 for(let y of [-129,-107,-59,67,110,130]){
   line('M-21 '+y+' q21 -7 42 0','#441b2e',12)
   line('M-21 '+y+' q21 -8 42 0',brass(-21,21),7)
 }
 for(let y of [-30,33])star(0,y,.35)
 oval(0,1,8,13,'#417568','#ffdd85',3)
})
sprite('GildedEdge',0,0,208,38,()=>{
 box(0,0,208,38,4,v(0,38,'#845230','#faf0c3','#ffd989','#fffae5','#e8ad63'),'#7b483d',3)
 for(let y of [7,13,21,28])line('M3 '+y+' Q92 '+(y-6)+' 207 '+y,'#c78a49',1.4)
})
sprite('Paper',0,0,200,94,()=>{
 box(0,0,200,94,5,v(0,94,'#fffdf1','#fff1c9','#e8b86e'),'#a36745',3.8)
 line('M12 7H191','#dfad5f',2)
})
sprite('Ribbon',-13,0,26,107,()=>{
 draw('M-10 0H10V90L0 103L-10 90Z',h(-10,9,'#0f4946','#6cb897','#1b7063'),leather,3)
 line('M-6 3V88L0 94L6 88V3','#f1bb60',1.8)
})
sprite('Tassel',-25,-12,50,79,()=>{
 draw('M0 0 Q7 24 19 49 Q0 61 -19 49Q-7 24 0 0',h(-14,14,'#783047','#df5865','#83334e'),leather,3)
 for(let k of [-1,0,1])line('M0 5L'+k*11+' 48','#ffbc82',2.3)
 oval(0,3,10,12,brass(-10,10),ink,3)
})
sprite('GoldDust',-24,-24,48,48,()=>{
 glow(0,0,23,'#ffda6688');star(0,0,.53,'#fffbd3','#a1642c')
})

// Clear green phone case with a pressed lily, brass lens rings and a
// loose beaded charm. Only the camera side is shown to the viewer.
sprite('Phone',-103,-162,206,324,()=>{
 box(-85,-141,178,293,31,h(-85,95,'#6f4a48','#ffd895','#7f4e42'),ink,6)
 box(-92,-150,177,294,30,grad(-75,-135,85,136,'#174b4c','#447b64','#94c495','#37715e','#16363d'),ink,6)
 box(-83,-141,160,276,23,null,brass(-79,76),3)
 inside('M-77 -107Q-79 -134 -54 -134H47Q71 -134 71 -106V99Q71 129 46 129H-52Q-77 129 -77 94Z',()=>{
  for(let x of [-149,-100,9,48])at(x,0,.45,1,()=>box(-12,-202,27,405,5,'#fafddb16',null))
  for(let i=0;i<13;i++)oval(55*sin(1.7*i),107*cos(.82*i),2.3,2.5,'#fce795',null)
 })
 line('M-8 98 Q21 65 3 17','#ffe6a1',4)
 leaf(1,81,.56,.55,1);leaf(5,82,-.83,.59,0)
 petals(-3,12,.57,-.31);star(41,-56,.48);star(-39,88,.3)
 box(-78,-133,84,94,20,v(-134,-34,'#8bb5a0','#174745'),ink,4)
 for(let y of [-108,-66]){
   oval(-49,y,19,19,brass(-69,-31),ink,3)
   oval(-49,y,14,14,'#1d2535','#15222a',2)
   oval(-45,y+2,6,6,'#3d4c62',null)
   oval(-54,y-4,5,5,'#b9dbec',null)
 }
 oval(-14,-93,7,7,'#fff8cd',null)
 line('M77 -82V-35 M77 -18V0','#c3e8c4',4)
 oval(48,133,7,7,brass(41,55),ink,3)
})
sprite('Strand',-12,-4,24,98,()=>{
 line('M0 0V90',ink,6);line('M0 0V90',gold,3)
 for(let j=0;j<5;j++)oval(0,11+j*16,8,8,j%2?brass(-8,8):v(j*16+2,j*16+20,'#fffedf','#cbafae'),ink,2.5)
})
sprite('Gem',-35,-15,70,66,()=>{
 draw('M0 43 Q-7 34 -26 16 C-39 -6 -11 -18 0 1 C12 -19 39 -7 25 16Z',v(-8,37,'#ff94a7','#b71a59','#5a1c41'),ink,6)
 line('M0 37L-21 14Q-26 -4 -13 -5 M4 2Q22 -13 23 7','#ffdb87',3)
 oval(-12,6,5,4,'#fff0ce',null)
})
sprite('Text',-307,-115,614,257,()=>{
 box(-289,-89,586,196,55,'#44153343',null)
 box(-296,-103,586,197,57,v(-100,89,'#fff9e5','#fff6f3','#ffebec','#f6c9d7'),'#482237',7)
 box(-284,-91,562,173,47,null,'#cf9157',3)
 draw('M-128 80Q-123 108 -158 130Q-101 125 -71 80',v(76,126,'#ffe1e6','#f6c9d7'),'#482237',6)
 line('M-130 82H-68','#f7d0da',13)
 oval(-187,-6,83,83,brass(-269,-108),wine,4)
 portrait(-187,-6,74)
 box(-82,-75,152,46,21,v(-75,-28,'#b73d60','#792545'),wine,3)
 label('莉莉丝',-6,-53,34,'#fff6e6')
 line('M81 -52H206','#ce995e',3);star(219,-51,.36,'#ffd47e','#b56d47')
 at(-234,-70,-.33,1,()=>{
   draw('M-32 -21 L-15 -6 L0 -30L14 -5L33 -21L25 12H-25Z',brass(-28,28),wine,4)
   box(-28,7,56,10,5,gold,wine,3)
   oval(0,-4,6,8,'#d04569','#fff2a7',2)
 })
})
sprite('Message',-160,-53,320,108,()=>{
 label('挺好的',0,3,86,'#672539')
 star(142,-5,.49,'#ffd883','#aa5d4b')
})
sprite('Typing',-17,-17,34,34,()=>oval(0,0,14,14,v(-14,11,'#d07687','#792944'),null))
sprite('Wisp',-86,-91,172,236,()=>{
 const d='M-70 -2 C-71 -100 68 -112 68 -7 C68 33 35 37 33 65 Q32 83 65 74 C24 146 -61 121 -61 60 Q-54 30 -70 -2Z'
 draw(d,v(-87,128,'#fffdf4','#ebedf2','#b7bacd','#9499b85c'),'#544961',4.8)
 inside(d,()=>{
   fill('M-81 16 Q-11 81 70 12L57 88Q-32 147 -78 84Z','#8a829b2b')
   line('M-53 -24Q-42 -60 -12 -63 M-32 66Q-28 83 -16 87','#fffef5',6)
 })
 for(let i of [-1,1])at(i*25,-10,-i*.21,1,()=>{
   oval(0,0,7.3,14,'#585066',null)
   line('M-8 -22Q1 -19 8 -26','#7a6981',4)
 })
 oval(0,20,10,13,'#93859e','#4a415b',3)
 line('M-47 21Q-37 5 -24 28 M44 21Q37 5 24 28','#82758d',4)
})

sprite('EchoBubble',-247,-74,494,166,()=>{
 box(-233,-57,472,127,55,'#67374c4d',null)
 box(-240,-68,472,127,55,v(-68,66,'#fffde9','#fff7d6','#fad398'),ink,7)
 draw('M-34 55Q-5 62 3 85 L27 56', '#fbd59a',ink,6)
 line('M-34 55 H26','#fbd59a',8)
 label('本质上来说',-4,-8,77,'#61383a')
})
sprite('Steam',-60,-61,120,122,()=>{
 for(let k=0;k<4;k++)at(0,0,k*PI/2,1,()=>{
   let d='M-28 -48 Q-6 -46 -6 -16'
   line(d,'#fff9df',21);line(d,'#c63f37',13)
 })
})
sprite('Burst',-93,-93,186,186,()=>{
 for(let i=0;i<7;i++)at(0,0,i*PI*2/7,1,()=>{
   draw('M0 -41L-8 -78Q1 -88 9 -79Z',i%3===0?mint:gold,ink,4)
 })
})
// Same wrist as Sweep and Cheek. A three-quarter palm with a long
// index, three descending folded fingertips and the thumb across them.
for(let side of [0,1]){
 sprite('Point'+side,-77,-155,154,184,()=>at(0,0,0,side?-2:2,()=>{
  skin('M-14 11 Q-13 3 -18 -6 C-22 -13 -24 -23 -23 -30 Q-23 -38 -15 -36 Q-14 -44 -6 -41 Q-3 -49 4 -44 L6 -64 C7 -75 17 -75 17 -66 L16 -40 Q16 -33 19 -32 C27 -31 27 -23 24 -17 Q22 -11 17 -6 Q13 -1 14 11Z',
       'M10 -64L9 -51 M-19 -19Q-18 -13 -15 -11 M7 -10Q12 -13 13 -16',
       'M4 -44L5 -34 M-15 -36L-13 -24Q-11 -19 -7 -22Q-6 -23 -6 -26L-6 -41 M-22 -27Q-21 -18 -16 -21L-14 -24',
       'M8 -55L12 -54 M8 -40L12 -41 M-20 -30L-17 -30 M-12 -34L-9 -34 M-3 -38L1 -38',
       [[-18,-25,-.21],[-10,-27,-.15],[-1,-31,.18]])
  fill('M21 -30 Q12 -35 0 -29 C-8 -25 0 -17 8 -22 Q18 -14 12 -6 Q18 -9 23 -19Z','#da806764')
  draw('M22 -29 C19 -34 10 -33 1 -29 C-6 -26 -3 -19 4 -21 L10 -23 Q14 -17 13 -14',h(-4,19,'#ffd5c6','#fff3e7','#ffe0cc'),skinEdge,2.45)
  line('M1 -26L4 -27 M16 -29L19 -28','#fffdf5',1.7)
 },2))
}

// Right hand seen from the back, thumb at screen left. The thumb
// folds on the far side and is visible only along the radial edge.
// The renderer mirrors both pieces together for the other wrist.
sprite('CheerThumb',-32,-67,60,85,()=>{
 const thumb='M9 7 C-9 2 -23 -15 -23 -32 Q-24 -50 -15 -56 C-9 -61 -2 -61 4 -56 L17 -45 L15 -20 L16 3 Z'
 fill(thumb,grad(-19,-58,8,-6,'#ffdfd1','#ffd1ba','#df8a79'))
 line(thumb,'#5e3335',4.4)
 line('M-15 -45Q-20 -36 -17 -29','#fff5e2',3.5)
})
sprite('CheerBack',-54,-117,108,132,()=>{
 const shape='M-20 12 C-20 -11 -36 -17 -40 -36 Q-45 -50 -43 -78 L-42 -86 C-41 -102 -23 -102 -22 -86 L-21 -69 L-20 -86 C-19 -102 0 -102 1 -86 L2 -69 L3 -86 C4 -102 21 -102 22 -86 L23 -69 L24 -86 C25 -102 41 -102 42 -86 L43 -63 C42 -44 38 -31 27 -19 Q20 -8 20 12Z'
 fill(shape,h(-42,43,'#e99c8c','#ffdbc8','#fff4e9','#ffe9da','#f5b39d'))
 inside(shape,()=>{
   fill('M-48 -62 Q-20 -31 11 -36 Q34 -38 49 -65 L40 -92 L-46 -118Z',v(-91,-36,'#ffd7c7','#ffe8da','#fff9ee55'))
   fill('M-48 -46 Q-21 -12 10 -26 Q28 -31 46 -59 L34 -6 L30 14H-44Z','#ea8f804f')
   fill('M-32 -7 Q3 -18 27 -6 L24 12 L-33 14Z','#b6615b44')
   line('M-21 -71Q-21 -66 -19 -61 M2 -71L3 -62 M23 -71L23 -63','#bd7065',3)
   line('M-36 -85Q-32 -91 -29 -88 M-14 -85Q-11 -91 -7 -88 M8 -85Q11 -91 15 -88 M28 -84Q32 -91 34 -88','#fffaf0',4)
   line('M-34 -54Q-28 -49 -28 -44 M26 -22Q23 -18 17 -16','#d78a79',2.2)
   line('M-34 -65L-30 -67 M-13 -66L-8 -66 M9 -66L13 -66 M29 -66L33 -66','#fff9f0ce',4)
 })
 line(shape,'#583134',4.45)
})

// Palm centre at the origin. The right wrist rests to the left of
// the pole. The far thumb and the near fingers sandwich the handle.
sprite('RainThumb',-23,-51,60,73,()=>{
 const d='M-18 -5C-12 -31 10 -48 21 -40Q32 -34 20 -24L11 -10L12 11H-15Z'
 draw(d,h(-18,27,'#d58778','#ffcabb','#fff2e6'),'#593035',4.1)
 line('M17 -36L20 -35','#fff9f0',3)
})
sprite('RainGrip',-57,-47,100,114,()=>{
 const border='#512c2f',crease='#b56b5c'
 const d='M-49 48 Q-41 35 -42 15 C-45 -3 -41 -23 -27 -30 Q-10 -39 10 -36 C27 -35 29 -23 20 -18 C35 -15 34 -4 24 0 Q34 10 22 16 Q27 26 13 30 Q4 32 -1 40 L-8 64Z'
 fill(d,h(-42,29,'#e79e8f','#ffddce','#fff3e9','#ffdfd2','#f4b09b'))
 inside(d,()=>{
   fill('M-49 2 Q-17 31 21 19L12 38 L-12 69 H-55Z','#d5615553')
   fill('M-52 41Q-21 29 1 54 L-9 67 L-54 52Z','#ab595452')
   line('M22 -18 Q7 -21 -12 -15 M25 0 Q9 -3 -5 1 M24 16 Q13 12 -1 16',crease,3)
   line('M-26 -22Q-18 -28 -8 -28 M-9 -10L2 -12 M-4 6L5 5 M-2 21L6 20','#fff9f1',4.6)
   line('M-37 15Q-33 22 -27 23','#d58270',2)
   for(const [x,y] of [[14,-27],[20,-10],[18,8],[13,23]]) {
     oval(x,y,5,3.5,'#ffddd2','#d28b7c',1.2)
     line('M'+(x-1.8)+' '+(y-1)+'h3.2','#fff9f3',1.8)
   }
 })
 line(d,border,4.25)
})
// Curved profiles for the fore-edge of a book or phone and the two
// padded handles. The two wrists can roll without rescaling fingers.
for(const round of [false,true])sprite(round?'Clasp':'Cradle',-55,-66,113,168,()=>{
 const skin=h(-47,46,'#db907f','#ffddd0','#fff5e9','#ffe8d9','#efa997'),edge='#552f30',crease='#c37667'
 const d=round?
   'M-22 94 C-19 66 -33 45 -39 25 C-46 2 -45 -21 -37 -34 Q-28 -50 -9 -49 C3 -49 18 -48 26 -45 C36 -42 39 -32 31 -26 C43 -22 44 -10 35 -4 Q43 8 31 16 Q32 31 16 35 Q8 51 19 93Z':
   'M-20 94 Q-20 70 -32 43 C-46 17 -45 -6 -34 -22 Q-28 -34 -7 -45 Q10 -50 12 -41 Q14 -35 9 -31 L20 -34 Q36 -38 36 -25 Q36 -19 28 -15 C47 -20 50 -3 36 3 Q43 12 34 19 C15 31 2 30 10 58 L22 92Z'
 fill(d,skin)
 inside(d,()=>{
   fill('M-48 1 Q-19 36 18 24 L30 75 L-31 67Z','#ef968350')
   fill('M-30 72Q-1 49 33 69L31 96H-29Z','#ba62575e')
   if(round){
     // Round the knuckles into the foam. The distal ends of the fingers
     // turn away from us, leaving only a narrow view of the nails.
     fill('M10 -51 H45 V40 H10Z',h(10,42,'#c5756200','#b4625255'))
     fill('M-23 -23 Q-14 -34 6 -34 Q24 -34 38 -27 Q4 -31 -23 -23 M-15 0 Q-3 -14 36 -7 L39 -3 Q5 -9 -15 0 M-10 17 Q10 6 32 13 L33 18 Q18 11 -10 17','#be564034')
     fill('M-10 -28 Q8 -34 32 -26 Q17 -29 -10 -28 M-5 -6 Q15 -11 36 -4 Q16 -7 -5 -6 M0 14 Q11 9 32 16 Q11 13 0 14','#b8655c')
     line('M32 -26Q24 -29 11 -29 M36 -4Q24 -8 12 -7 M32 16Q20 12 11 13',crease,2.35)
     line('M-22 -38Q-18 -42 -11 -41 M-15 -16L-8 -17 M-7 3H-3','#fffdf892',2.8)
     line('M-18 44Q-10 51 -4 51','#d68a7c',2)
     for(const [x,y,r,k] of [[27,-36,.22,.95],[32,-15,.07,1],[29,6,-.07,.93],[21,23,-.32,.83]]){
       at(x,y,r,k,()=>draw('M-4 -1Q-4 -5 1 -5Q5 -5 5 0Q5 5 1 5Q-4 5 -4 -1Z',h(-4,5,'#fff4ea','#f1b9a7'),'#cc86789a',1.05))
     }
   }else{
     line('M10 -31Q-4 -28 -18 -14 M28 -15Q6 -8 -7 1 M36 3Q9 9 0 18',crease,3.2)
     line('M-28 -20L-15 -31 M-6 -18L4 -23M2 -2L15 -7 M8 13L15 9','#fffdf8cc',4)
     line('M-18 44Q-10 51 -4 51','#d68a7c',2)
     for(const [x,y] of [[3,-39],[26,-26],[34,-6],[30,11]]){
       at(x,y,-.36,1,()=>{oval(0,0,6,4,'#ffdcd8','#d98677',1);line('M-2 -2H2','#fff6ea',1.7)})
     }
   }
 })
 line(d,edge,4)
})


// Daily poses are drawn at their actual size on the character's stage.
// The heel is embedded in the rib knit. Preserve space between the
// fingers for bending and for the opposite thumb on the upturned palm.
const insets=[]
function hand(name,x,y,w,h,fn){insets.push({name,x,y,w,h,fn,density:2.4})}
const skinEdge='#522c2b',foldInk='#b4645d'
function nail(){
 draw('M-2.7 2.8Q-3.6 -4.4 .1 -4Q3.5 -4 2.7 2.4Q.5 4.6 -2.7 2.8Z',v(-4,4,'#fff9ef','#ffd2cb'),'#cf897b',.9)
 line('M-1.3 -.4Q-1.6 -2 0 -2.2','#fffdf5',1.15)
}
function skin(d,shine,creases,detail,nails=[]){
 fill(d,h(-26,26,'#da8879','#ffcdbb','#ffede1','#fff5ea','#f4ae98'))
 inside(d,()=>{
   fill('M-34 12L-34 -73Q-19 -38 -15 -27Q-10 -12 20 -8L33 16Z','#d6786748')
   fill('M-31 5Q-14 -6 22 -7L32 15H-31Z','#bb5e4f37')
   if(shine)line(shine,'#fffcf2df',2.6)
   if(creases)line(creases,foldInk,1.7)
   if(detail)line(detail,'#e6a391',1.2)
   for(const [x,y,r] of nails)at(x,y,r,1,nail)
 })
 line(d,skinEdge,2.9)
}
hand('Sweep',-38,-85,76,101,()=>{
 // Keep the heel and knuckle arch continuous behind the moving fingers.
 skin('M-14 3 C-13 -5 -22 -15 -21 -34 Q-20 -42 -9 -42 Q7 -45 15 -34 C23 -30 24 -18 16 -9 Q12 -2 13 3 C13 18 -14 18 -14 3Z',
      'M-10 -30L-8 -23',null,'M-2 -17L1 -23')
})
hand('Cheek',-39,-82,78,98,()=>{
 // Narrow three-quarter view, fingers curved around the cheek.
 draw('M-11 -5Q-26 -12 -27 -41Q-25 -50 -16 -46L0 -21Z',h(-28,-6,'#cc796b','#ffe7d6'),skinEdge,2.4)
 skin('M-15 12 Q-12 -2 -19 -21 L-22 -39 L-25 -58 Q-26 -66 -21 -66 Q-16 -67 -15 -60 L-11 -46 L-10 -68 C-9 -77 -1 -77 0 -69 L1 -46 L7 -62 C11 -69 18 -66 16 -58 L12 -36 L19 -46 C24 -51 30 -46 27 -39 L23 -26 Q21 -16 16 -9 Q12 -4 13 11Z',
      'M-20 -57L-18 -51 M-6 -63L-5 -48 M10 -57L7 -43 M22 -40L20 -34 M4 -31L1 -23',
      'M-11 -46L-10 -36 M1 -46L0 -34 M12 -36Q11 -29 9 -25',
      'M-19 -48L-15 -49 M-7 -51L-2 -51 M7 -47L11 -46M-8 -29L-7 -24 M5 -24L4 -20',
      [[-20,-60,-.18],[-5,-68,0],[11,-60,.19],[22,-41,.38]])
})
hand('ScrollThumb',-19,-52,42,65,()=>{
 const thumb='M-11 7 Q-15 -6 -10 -21 L-5 -39 C-2 -50 10 -49 11 -40 Q12 -35 7 -25 L4 -8 L9 8Z'
 draw(thumb,grad(-12,-20,8,-31,'#c87664','#e59986','#ffcaba','#ffddcf'),skinEdge,2.45)
 line('M-7 -23Q-4 -21 1 -21','#b46053aa',1.45)
 line('M4 -40 Q6 -37 4 -33','#fff4eac6',1.85)
})
hand('PhoneHold',-44,-42,91,111,()=>{
 // Seen over the back of the phone. The index turns over the edge
 // first, the middle and ring fingers settle against each other and
 // the little finger curves back into the heel.
 const index='M-31 65 C-27 42 -38 26 -31 7 Q-29 -3 -23 -9 L-11 -19 Q-6 -23 3 -26.5 C9 -29.4 13.7 -26.4 12 -22.2 Q11 -19.3 5 -16.4'
 const middle=' Q14 -20.5 20 -18 C25.2 -16 25.2 -11.1 20 -9 Q18 -8 13 -7.3'
 const ring=' Q22 -8.8 22 -.9 C21.7 3.3 15.2 5.2 8.1 6.8'
 const little=' Q18 5.9 14.6 13 Q12.8 17.6 4 21.9 C-4 25.6 -6.1 30 -3.2 45.2 L-2 65Z'
 const back=index+middle+ring+little
 fill(back,grad(-36,28,3,-13,'#e8ab9a','#ffd6c8','#ffe9df','#fff1e8'))
 inside(back,()=>{
   // Round the palm into the cuff with a soft shadow on its ulnar side.
   fill(back,grad(-13,9,-6,27,'#d26e5900','#df836d19','#bc66594d'))
   fill(back,grad(6,4,28,1,'#ffb09900','#efa68b29','#ef997e61'))
   fill('M-33 23 Q-34 7 -23 -4 C-24 6 -25 11 -27 23Z','#ffefe27a')
   fill('M-14 0 Q-4 -9 9 -22 L12 -19 L5 -16Z M-11 6 Q4 -1 22 -11 L22 -7Z M-11 13 Q7 7 21 -.5 L20 4Z','#d6806844')
   // Taper the interdigital creases towards the knuckles. Keep the
   // gaps narrow enough for the adjacent pads to read as one grip.
   fill('M5 -17.6 Q-8 -10 -17 -1.5 Q-9 -7.2 5.5 -15.3Z M14 -8.6 Q1 -3.5 -14 5 Q-2 -.4 13.4 -6.3Z M9 5.5 Q-4 9 -12 13.4 Q-4 10.8 8.8 7.9Z','#9d4c44ec')
   line('M-24 2Q-22 -2 -19 -4 M-20 10L-18 9 M-8 -17L-5 -19 M3 -11L7 -12.5','#fffaf3cf',1.8)
   line('M-8 -15L-7 -13 M1 -9L2 -7.5 M.5 1L1 2.4 M-4 12L-3.6 13.2','#c9736275',1.05)
   // Just the visible foreshortened crescent of each nail.
   for(const [x,y,r,s] of [[7,-23,-.52,1],[19,-13.8,-.18,1.05],[17,-1.8,-.23,.98],[10.4,11.9,-.48,.86]]){
     at(x,y,r,s,()=>{
       draw('M-3 .5 Q-2.8 -2.3 1 -2 Q3.8 -1.5 3 .9 Q.7 2.5 -3 .5Z','#fff4eb','#e9aa99',.69)
     })
   }
 })
 line(back,skinEdge,2.45)
})

// Each digit shares the wrist origin and the open hand's colour ramp.
// Feather just the join so two overlapping fingers keep separate outlines.
hand('BrushThumb',-32,-52,29,52,()=>{
 draw('M-8 -6Q-24 -13 -28 -32C-30 -41 -27 -49 -22 -47Q-19 -46 -18 -39L-8 -29Z',h(-28,-7,'#d27f6c','#ffdbc5'),skinEdge,2.4)
})
function digit(name,x,y,w,base,d,shine,crease){
 hand(name,x,y,w,base-y,()=>{
   skin(d,shine,null,crease)
   inside(d,()=>fill(d,v(y+2,y+13,'#e5867380','#ffc1ab00')))
   c.globalCompositeOperation='destination-in'
   c.fillStyle=v(base-17,base-8,'#000','#0000')
   c.fillRect(x,y,w,base-y)
 })
}
digit('BrushIndex',-25,-76,24,-23,
 'M-21 -28 Q-22 -50 -16 -66 C-13 -74 -5 -73 -6 -65 L-9 -44 L-8 -27Z',
 'M-15 -60Q-18 -50 -17 -44','M-16 -52L-13 -51')
digit('BrushMiddle',-13,-84,26,-23,
 'M-10 -26 L-9 -44 Q-8 -62 -3 -75 C-1 -81 9 -80 8 -72 L3 -44 L0 -26Z',
 'M0 -65L-4 -50','M-5 -55L0 -54')
digit('BrushRing',-4,-74,30,-18,
 'M-1 -22 L3 -44 L12 -66 C15 -73 23 -70 22 -63 L15 -35 L10 -22Z',
 'M14 -58L10 -44','M9 -49L13 -48')
digit('BrushLittle',6,-57,30,-10,
 'M10 -16 L15 -35 L23 -49 C27 -56 34 -51 32 -45 C28 -32 23 -17 18 -12Z',
 'M25 -42L21 -34','M19 -33L22 -32')
hand('BrushNail',-5,-6,10,12,nail)

// Looking down the white cotton sleeve. The turning edge, inside shade
// and wrist share a centre. The fingers pass in front independently.
hand('BrushRim',-30,-30,60,60,()=>{
 const rim='M-26 0 C-26 -16 -15 -25 0 -25 C15 -25 26 -15 26 0 C26 15 16 25 0 25 C-16 25 -26 15 -26 0Z'
 draw(rim,grad(-5,-25,6,24,'#a49bad','#ece8ed','#fffdfa','#d6cfda'),'#523e49',2.6)
 inside(rim,()=>{
   for(let i=0;i<26;i++)at(0,0,i*PI/13,1,()=>{
     line('M0 -28Q-1 -23 1 -17','#84778982',1.3)
     line('M2 -28Q1 -23 3 -17','#ffffffb5',1.25)
   })
   oval(0,-1,20.7,19.5,v(-20,18,'#645363','#9d8a93','#c7a69d'),'#655160',1.7)
   line('M-15 16Q0 25 15 16','#fffbf6a6',1.8)
 })
})
hand('BrushBand',-30,-4,60,25,()=>{
 const band='M-26 -3 L-24 11 Q-24 16 -18 16 H18 Q24 16 24 11 L26 -3Z'
 draw(band,h(-26,26,'#a29aaa','#e2dce3','#faf6f5','#dcd8e1','#a199ac'),'#503c46',2.5)
 inside(band,()=>{
   for(let i=-4;i<=4;i++){
     line('M'+(i*5.6)+' -4L'+(i*5.2)+' 16','#88788380',1.15)
     line('M'+(i*5.6+1.4)+' -4L'+(i*5.2+1.4)+' 16','#fffefaa0',1.4)
   }
   fill(band,v(2,17,'#603f4700','#603f475e'))
 })
})

// Near forks leave the front of each slot open. The low lip hides the
// ferrules and stays in front until the moving tip clears the tray.
insets.push({name:'RackFront',x:-111,y:-252,w:222,h:274,density:1.35,fn:()=>{
 for(const x of [-91,-30,30,91]){
   const outer=Math.abs(x)>60
   const width=outer?12:7
   box(x-width/2,-217,width,183,3,steel(x-6,x+6),'#342e3e',3.4)
   box(x-10,-242,20,34,7,v(-239,-209,'#9ac5b5','#4c8c85','#294f60'),ink,4)
   box(x-12,-224,24,22,6,enamel(x-13,x+13),ink,4)
   line('M'+(x-8)+' -219h16','#d5f0d2',2.5)
   oval(x,-211,3.6,3.6,gold,'#584039',2)
 }
 // The drip tray has a raised lip, a rolled edge and an enamel badge.
 box(-98,-44,196,45,10,enamel(-99,99),ink,5)
 box(-102,-50,204,15,6,v(-50,-35,'#eaffde','#99cdc1','#4d7e83'),ink,4)
 line('M-91 -46H90','#f5ffde',2.6)
 line('M-87 -9H85','#233e50',4)
 for(const x of [-82,-68,-54,-40,40,54,68,82]){
   box(x-3,-30,6,15,3,'#22384b',null)
   line('M'+(x+3)+' -26v9','#b5e6ce',1.6)
 }
 oval(0,-28,27,24,'#28636c',ink,4)
 oval(0,-28,23,20,'#234f5e','#e7bb70',2.6)
 line('M0 -41V-20 Q0 -12 6 -17',cream,3)
 fill('M-15 -26 Q-13 -39 0 -39 Q13 -39 15 -26 Q10 -31 5 -26 Q0 -31 -5 -26 Q-10 -31 -15 -26Z',cream)
}})
// Paired rubber-tipped arms on the front of each open slot.
insets.push({name:'RackClip',x:-7,y:-10,w:35,h:21,density:1.9,fn:()=>{
 const edge='M0 -6Q8 -2 20 -3L20 6Q8 7 0 3Z'
 draw(edge,v(-6,6,'#d8f4d6','#70b4a6','#336067'),ink,3)
 line('M4 -3Q10 0 18 -1','#eeffd9',2)
 box(16,-6,9,15,4,'#294959',ink,2.6)
 line('M19 -3V-1','#b6e0d1',2.2)
}})

// One metal tip for both meshes. Expanding the canopy must not
// stretch the cap into a needle or paint it twice during the turn.
insets.push({name:'Ferrule',x:-16,y:-29,w:32,h:57,density:1.57,fn:()=>{
 box(-9,-23,18,42,8,steel(-9,9),'#37516b',4.5)
 box(-12,9,24,13,4,h(-10,10,'#688a98','#dffeff','#6792ad'),'#345471',3)
}})

function paint(s,x,y){
 s.u=x+12;s.v=y+12
 c.save();c.translate(s.u,s.v);c.scale(s.density,s.density);c.translate(-s.x,-s.y)
 c.beginPath();c.rect(s.x,s.y,s.w,s.h);c.clip();c.lineJoin=c.lineCap='round';s.fn();c.restore()
}
// The heel extends under the ribbing. The thumb has a rounded pad and
// a shallow saddle where the web joins the first metacarpal.
const sparkPalm='M10 -50 C7 -40 6 -33 0 -32 C-6 -31 -12 -37 -18 -36 C-23 -36 -29 -33 -31 -30 C-34 -26 -31 -21 -26 -22 L-19 -23 Q-15 -23 -18 -18 C-22 -13 -22 -5 -23 2 L-24 20 C-24 28 -16 31 -13 22 L-13 27 C-13 34 -3 35 -1 26 C2 34 10 32 11 22 C17 28 21 24 22 15 L25 -2 C22 -13 21 -22 23 -30 Q25 -39 31 -47 Z'
hand('SparkPalm',-40,-54,78,90,()=>{
 const skin=sparkPalm
 fill(skin,grad(-22,-29,15,23,'#ffefe5','#ffe4d8','#f9d1c4','#efb7ad'))
 inside(skin,()=>{
   // The shadow cast by the handle belongs to its moving edge. Keep
   // just the soft thumb pad and the hollow of the palm in the paint.
   fill('M-34 -27 Q-26 -24 -20 -27 C-11 -30 -7 -26 -8 -20 Q-10 -14 -24 -12 L-34 -19Z',v(-28,-16,'#d6817033','#bd605b84','#cf786600'))
   fill('M19 -41 Q18 -24 12 -14 Q8 -3 15 16 L34 20 L32 -41Z',h(10,26,'#ae565000','#ae565057'))
   fill('M-22 -32 Q-15 -35 -7 -30 Q-10 -27 -24 -29Z','#fff7ed5c')
   fill('M-3 -35 Q11 -22 23 -27 L27 -42 L0 -44Z',v(-39,-24,'#a5585554','#bf716120'))
   line('M-19 -23 Q-16 -24 -14 -22 M-10 -17 Q-6 -19 -6 -23','#cd8275',1.06)
   line('M-13 25 Q-12 18 -11 9 M-1 27 L0 11 M11 24 L12 9','#bc796e',1.48)
   line('M-15 -16 Q-5 -9 -10 -3 M-11 2 Q-5 5 4 3','#d888787d',1.1)
   draw('M-31 -28 Q-30 -31 -27 -31 C-23 -32 -23 -28 -26 -27 Q-31 -25 -31 -28Z',v(-31,-26,'#fff4eb','#f4cabc'),'#cd857bbb',.8)
 })
 line(skin,skinEdge,2.55)
})

// Only the folded fingertips come in front of the barrel. Index on
// the left, short fifth finger on the right. The nails point upwards.
const sparkFingers='M-20 14 Q-24 7 -24 1 C-25 -7 -16 -10 -12 -3 C-12 -11 -2 -12 0 -5 C5 -10 11 -6 12 0 C15 -4 21 -1 22 6 C23 13 21 18 15 18 Q10 23 4 20 Q-3 24 -10 20 Q-17 21 -20 14Z'
hand('SparkFingers',-29,-16,59,43,()=>{
 const fingers=sparkFingers
 line('M-23 7 Q-26 -4 -15 -1 Q-7 -12 0 -2 Q9 -8 14 4 Q22 1 22 9','#47213678',5.2)
 fill(fingers,grad(-6,-9,5,22,'#ffe6db','#fff0e6','#fedccf','#e8a69b'))
 inside(fingers,()=>{
   fill('M-26 3 Q-22 16 -15 14 L-12 7 Q-10 19 0 16 L2 8 Q5 17 11 14 L13 8 Q18 15 24 7 L24 25 H-27Z',v(6,22,'#c86f6225','#b7554c64'))
   fill('M-13 -6 Q-13 4 -10 13 Q-16 10 -16 -4 Z M0 -6 Q-1 6 3 14 Q-4 10 -4 -5Z M12 -2 Q11 8 15 13 Q8 12 9 -1Z','#c4766f6b')
   fill('M8 -7 H24 V21 H8Z',h(9,23,'#bb5d5600','#aa514955'))
   line('M-12 -5 Q-13 3 -10 12 M0 -7 Q-1 4 3 13 M12 -2 Q10 6 14 12','#a95e57',1.45)
   for(const [x,y,r,size] of [[-18,-1,-.19,1],[-6,-4,-.1,1.03],[6,-1,-.14,.94],[17,4,-.23,.79]]){
     at(x,y,r,size,()=>{
       fill('M-4 1 Q-5 6 -2 12 Q-1 13 1 12 Q-2 7 -2 1Z',v(1,12,'#fff9f000','#fff6e968','#fff6e900'))
       fill('M-2.8 1 Q-3 -3 0 -3 Q3 -3 2.8 1 Q2.3 3 .2 2.8 Q-2.4 3 -2.8 1Z',v(-3,3,'#fff6ea','#ecb9af'))
       line('M-2.8 0 Q-3 -2.8 0 -3 Q3 -3 2.8 1 Q2.3 3 .2 2.8 Q-1.4 2.8 -2 2','#c37e74aa',.72)
     })
   }
 })
 line(fingers,skinEdge,2.38)
})

hand('SparkKey',-11,-3,22,16,()=>{
 box(-6,3,12,9,2,'#6b4243',ink,2)
 box(-9,0,18,6,2,brass(-9,9),ink,2)
})

// Append masks last to preserve the original UVs. Each light patch
// follows the same outline, pivot, scale and grid as the skin beneath.
function sparkLight(name,shape,paint){
 const {x,y,w,h}=insets.find(s=>s.name===name)
 hand(name+'Light',x,y,w,h,()=>inside(shape,paint))
}
sparkLight('SparkPalm',sparkPalm,()=>{
 fill(sparkPalm,grad(-32,-32,-7,-15,'#ffdb9596','#ffb0603d','#ffbe6d00'))
 line('M-30 -27 Q-29 -32 -21 -34 M-19 -34 Q-16 -35 -13 -34','#fff6cbbf',1.6)
})
sparkLight('SparkFingers',sparkFingers,()=>{
 fill(sparkFingers,grad(-23,-4,-1,10,'#ffd68c99','#ffb65e3c','#ffc87600'))
 line('M-22 5 Q-24 -5 -18 -5 M-10 -4 Q-9 -8 -6 -8','#fff4c2b3',1.4)
})

// Rear digit of the ring grip. Only the side of the pad shows in
// the gap inside the hoop. The foam covers the web and the nail.
hand('ClaspThumb',1,-62,50,68,()=>{
 const d='M5 -6 Q16 -29 19 -43 C20 -56 29 -59 36 -54 Q46 -48 45 -32 C44 -14 31 -8 19 -4 Z'
 fill(d,grad(36,-55,31,-9,'#ffe9da','#ffcfbc','#db8a79','#bc6357'))
 inside(d,()=>{
   fill('M19 -55 Q38 -49 32 -31 L26 -11 H6Z',h(21,36,'#974b4b93','#bd695c21'))
   line('M29 -36 Q35 -34 39 -36','#cb7f70',1.35)
   line('M33 -51 Q37 -49 38 -46','#fff8ebb0',1.8)
 })
 line(d,skinEdge,3.55)
})

let x=0,y=0,row=0
const gaps=[]
for(let s of [...sprites].sort((a,b)=>b.h*b.density-a.h*a.density)){
 const w=Math.ceil(s.w*s.density),ht=Math.ceil(s.h*s.density)
 if(x+w+24>W){gaps.push({x,y,height:row});y+=row;row=x=0}
 row=Math.max(row,ht+24)
 if(y+row>H)throw Error('atlas overflow '+s.name+' '+(y+row))
 paint(s,x,y)
 x+=w+24
}
// Use the empty shelf ends in order. Leave every old UV untouched.
let gap=gaps.shift(),a=gap.x,b=0,r=0
for(const s of insets){
 const w=Math.ceil(s.w*s.density)+24,ht=Math.ceil(s.h*s.density)+24
 if(a+w>W){a=gap.x;b+=r;r=0}
 while(a+w>W||b+ht>gap.height){
   gap=gaps.shift()
   if(!gap)throw Error('no room for '+s.name)
   a=gap.x;b=r=0
 }
 paint(s,a,gap.y+b);a+=w;r=Math.max(r,ht);sprites.push(s)
}
const height=Math.ceil((y+row)/32)*32
const atlas=createCanvas(W,height);atlas.getContext('2d').drawImage(canvas,0,0)
fs.writeFileSync('Stage.png',atlas.toBuffer('image/png'))
fs.writeFileSync('StageAtlas.hpp',[
 '#pragma once','// Generated by stage-art.mjs. Origin is the physical pivot of each sprite.','namespace tea {',
 'enum class Tile { '+sprites.map(s=>s.name).join(', ')+' };',
 'struct Cut { double x,y,w,h,u,v,du,dv; };',
 'inline constexpr int stageWidth='+W+',stageHeight='+height+';',
 ...Object.entries({deskOrigin,keysOrigin,monitorOrigin}).map(([name,xy])=>'inline constexpr Pt '+name+'={'+xy+'};'),
 'inline constexpr Cut cuts[]={',
 ...sprites.map(s=>' {'+[s.x,s.y,s.w,s.h,s.u/W,s.v/height,s.w*s.density/W,s.h*s.density/height].join(',')+'}, // '+s.name),
 '};','struct SparkPoint { short x,y,glyph; };','inline constexpr SparkPoint sparkPoints[]={',
 ...sparkPoints.map(p=>' {'+p+'},'),
 '};','}',''].join('\n'))
console.log(sprites.length, W,height)

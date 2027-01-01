// Compile the folds, binding, forearms and wrists into one character atlas.
// From src/pet, with @napi-rs/canvas installed:
// node cape-art.mjs <unmodified 2048x2560 shoulder atlas> Costume.png <portrait.png>
import {createCanvas,loadImage,Path2D} from '@napi-rs/canvas'
import {writeFileSync} from 'node:fs'

const [source,output,drawing]=process.argv.slice(2)
if(!source||!output||!drawing||[source,drawing].includes(output))
  throw Error('Supply shoulder atlas, separate output path and original portrait')
const base=await loadImage(source)
const portrait=await loadImage(drawing)
if(portrait.width!==1066||portrait.height!==1475)throw Error('Expected the original 1066 x 1475 drawing')
if(base.width!==2048||base.height!==2560)throw Error('Expected the 58-piece shoulder rig')
const atlas=createCanvas(2048,2816),g=atlas.getContext('2d')
g.drawImage(base,0,0)
// Position in the original 1066 px drawing. The neckline, belt,
// brooch, finished front strips and both fringes keep their own art.
g.translate(8-194,8-480)
g.globalCompositeOperation='source-atop'
function fill(path,color){g.fillStyle=color;g.fill(new Path2D(path))}
function line(path,color,w){g.strokeStyle=color;g.lineWidth=w;g.stroke(new Path2D(path))}
function clip(path,paint){g.save();g.clip(new Path2D(path));paint();g.restore()}
function grad(x,y,u,v,...stops){
  const gradient=g.createLinearGradient(x,y,u,v)
  for(let i=0;i<stops.length;i++)gradient.addColorStop(i/(stops.length-1),stops[i])
  return gradient
}
// The dark twill has short, pale picks. Keep their spacing measured
// across the warp as the band slopes down and rounds a fold.
function twill(path,x,y,pitch,angle){
  const d=new Path2D(path)
  g.save()
  g.lineWidth=15.5
  g.strokeStyle=grad(x,y-90,x+122,y,'#704437','#61392e','#724639','#5b362f')
  g.stroke(d)
  g.clip(d.stroke({width:15.5}))
  for(let i=-2;i<20;i++){
    const a=x+i*pitch
    line(`M${a} ${y+18}l${angle} -165`,'#e3b998d9',2.2)
  }
  g.restore()
}

// Right arm (left of the screen). Two bias bands continue from the
// lapel. The looser rear fold falls behind the front edge at the hip.
const right='M334 725 L417 707 C426 758 422 808 409 884 Q397 956 378 1047 Q349 1054 324 1068 Q337 1013 307 969 L294 947 Q306 911 302 852Z'
clip(right,()=>{
  fill(right,grad(282,859,426,894,'#64392f','#925f53','#aa7866','#a36a57','#693f35'))
  fill('M277 787 Q337 870 410 1015 L437 963 Q372 823 303 749Z',
      grad(300,763,422,980,'#a17162','#b68877','#cea48d','#c3977e'))
  fill('M251 820 Q315 894 374 1061 L390 1065 Q336 887 282 817Z','#a7614d72')
  fill('M292 870 Q350 948 383 1053 L378 1055 Q344 949 284 869Z','#f8d3ad94')
  fill('M352 677 L452 817 L457 924 Q388 787 320 721Z',
       grad(369,736,435,840,'#c9a58e','#d5b099','#bd967c'))
  twill('M277 890 C326 854 377 798 429 777',295,893,9.4,14)
  twill('M271 970 C305 947 364 904 425 873',281,975,9.1,32)
  // Light rolls off the outer fold, with a narrow cast shadow under the lapel.
  fill(right,grad(304,861,408,885,'#401e1a50','#f9d2bd12','#eecdb209','#421e1e48'))
  fill('M432 664 Q430 922 362 1083 L391 841 L419 729Z',
       grad(400,842,424,847,'#48212100','#38201c42'))
  fill('M289 921 Q314 954 327 987 Q303 968 302 1008 L283 967Z','#48252847')
  fill('M302 967 Q347 997 397 1016 L386 1055 L317 1082Z',
       grad(334,992,350,1049,'#7041357d','#c18f7b','#ae7e6e'))
  fill('M307 971 Q351 1002 394 1015 Q343 1001 307 971Z','#68393084')
  fill('M313 978 Q355 1008 394 1017 Q359 1014 313 978Z','#efbba353')
})

// The opposite panel is much narrower. Let its second band turn away
// under the overhanging lapel without crossing onto the front strip.
const left='M690 740 Q715 792 720 857 Q723 913 714 942 L715 977 L686 1006 Q660 936 672 862 Q681 796 690 740Z'
clip(left,()=>{
  fill(left,grad(668,865,723,870,'#714339','#a36d59','#a0725e','#65372e'))
  fill('M660 784 Q691 861 736 900 L738 939 Q690 902 655 819Z','#ecc29e90')
  fill('M678 949 Q718 965 731 968 L731 1023 L670 1008Z','#d1a485')
  twill('M662 815 Q692 792 722 752',665,826,8,26)
  twill('M651 944 Q703 913 736 878',654,954,9.3,30)
  fill(left,grad(672,887,719,883,'#35171168','#ffdcc209','#3b181d63'))
})
// Fade only at the original soft folds. The twill remains sharp right
// across the exposed area. Do not enlarge the character's silhouette.
const original=createCanvas(2048,2560).getContext('2d')
original.drawImage(base,0,0)
for(const [x0,x1,y0,y1] of [[290,425,704,1070],[654,726,735,1010]]){
  const rect=[x0-186,y0-472,x1-x0,y1-y0],rightArm=x0<440
  const baked=g.getImageData(...rect),a=baked.data,b=original.getImageData(...rect).data
  const ramp=v=>Math.min(1,Math.max(0,v))
  for(let y=y0,p=0;y<y1;y++)for(let x=x0;x<x1;x++,p+=4){
    const w=rightArm?ramp((y-745+(x-355)*.57)/31)*ramp((y1-y)/47)*ramp((x-300-.73*(y-962))/18):
                    ramp((y-744)/27)*ramp((y1-y)/22)
    for(let k=0;k<3;k++)a[p+k]=b[p+k]+(a[p+k]-b[p+k])*w
    a[p+3]=b[p+3]
  }
  g.putImageData(baked,rect[0],rect[1])
}
// Turn the outer edge down towards the fringe, past both wrists.
for(const edge of [
  'M377 625 C359 666 327 722 322 765 L303 855 Q305 910 296 945 Q310 977 294 1010 Q284 1044 290 1107',
  'M663 625 Q679 649 683 695 C719 750 733 875 714 943 Q734 1010 746 1078'
]){
  line(edge,'#4a2728a9',17)
  line(edge,'#d3a48499',9)
  line(edge,'#562e29',6)
}
g.resetTransform()
g.globalCompositeOperation='source-over'
// Recover the fabric supported by the two hands from the unsplit artwork.
// Keep only the outside face, ending at the diagonal selvage. In particular
// the dark return under each hand, the white cuffs and the fingers must stay
// separate. Use the two vacated sleeve slots in the old shoulder atlas.
g.clearRect(0,2048,1376,512)
for(const [left,x0,slot,face,edge] of [
  [true,222,32,
   'M226 613 H382 L383 674 L365 697 L387 720 L420 715 C438 779 403 927 383 1051 L228 884 Z',
   'M242 881 C260 879 282 901 305 926 C335 962 368 1012 383 1049'],
  [false,604,704,
   'M826 613 H658 L669 649 L682 704 Q698 756 677 842 Q659 936 678 996 L823 896 Z',
   'M785 881 C763 876 735 912 713 943 Q691 973 678 996']
]){
  g.save()
  g.translate(slot-x0,2072-612)
  g.beginPath()
  g.rect(x0,612,220,462)
  g.clip()
  clip(face,()=>clip(edge+(left?' H442 V612 H222 Z':' H604 V612 H824 Z'),()=>{
    g.drawImage(portrait,0,0)
    // The opening is just the far side of a folded length of cloth.
    // Run the binding to the long point without curving back around a wrist.
    g.globalCompositeOperation='source-atop'
    line(edge,'#593227',11)
    line(edge,'#301b1a',7)
  }))
  g.globalCompositeOperation='destination-in'
  g.fillStyle=grad(0,left?665:674,0,left?732:744,'#0000','#000')
  g.fillRect(x0,612,220,462)
  g.restore()
  // The shaded reverse is several fingers behind the face. Its outside
  // edge drops under the hand and turns into the long fold at the hip.
  g.save()
  g.translate(slot+256-x0,2072-612)
  g.beginPath()
  g.rect(x0,876,220,192)
  g.clip()
  const returnEdge=left?'M244 880 Q264 921 287 949 Q305 975 303 1002':
                        'M782 880 Q750 923 717 943 Q710 958 710 994'
  const reverse=returnEdge+(left?' L382 1048 L359 938 L281 878Z':' L679 995 L689 929 L750 880Z')
  fill(reverse,grad(left?265:756,888,left?322:715,990,'#392020','#58403a','#714b40','#97695a'))
  clip(reverse,()=>{
    line(edge,'#32191851',42)
    line(edge,'#28131675',17)
  })
  line(returnEdge,'#382320',3.1)
  g.globalCompositeOperation='destination-in'
  g.fillStyle=grad(0,left?937:922,0,left?1010:958,'#000','#000e','#0000')
  g.fillRect(x0,876,220,187)
  g.restore()
}
// The front drawing has white cuffs at both wrists and a folded rib at
// the upper arm. Continue the cotton beneath the checked wrap.
// y=0 is the wrist, y=150 the elbow. The second slot allows the full
// rounded elbow to come forward when the palm turns towards the face.
function forearm(bent){
  g.save()
  if(bent)g.setTransform(0,-1.7,2,0,1210,2688)
  else g.setTransform(2,0,0,2,1556,2116)
  g.lineJoin=g.lineCap='round'
  if(!bent)g.clip(new Path2D('M-60 -16H60V150L36 150Q19 162 8 158C-4 154 -18 148 -30 155L-60 155Z'))
  const cuff='M-23 -6 Q-5 -10 22 -6'
  const crease='M-24 19 Q-6 14 23 18'
  const outline=cuff+' L23 17 Q28 22 26 31 C25 57 33 89 32 111 Q35 120 32 125 '+
    'Q36 136 32 141 C34 164 26 176 9 181 Q-21 188 -31 163 Q-35 151 -33 137 '+
    'Q-36 132 -33 124 Q-35 113 -31 96 C-29 71 -24 48 -26 29 Q-28 23 -24 19Z'
  fill(outline,grad(-34,85,34,79,'#99919f','#dad6df','#f5f2f4','#fdfafa','#eeecf1','#c8c5d1','#948b9e'))
  clip(outline,()=>{
    // Cool folds on the inside of the bend and a diffuse, warm light
    // down the outside. Keep the narrower rib pitch at the bound wrist.
    fill('M-5 13 C-20 44 -15 103 -28 136 Q-31 154 -11 184 L-45 194V8Z',
         grad(-24,24,-25,173,'#84758657','#afa6b535','#74677861'))
    fill('M20 15 C13 61 27 94 22 111 Q9 116 10 131 Q28 133 17 151 Q6 158 2 186 H40V12Z',
         grad(11,82,35,80,'#867a910d','#84788c70'))
    for(let k=-3;k<=3;k++){
      const x=k*6
      const rib='M'+x+' 15 C'+(x-4)+' 49 '+(x*1.5+2)+' 88 '+(x*1.52)+' 119 q-2 7 1 14 l-1 10 q1 22 -6 39'
      line(rib,grad(0,17,0,179,'#8b819135','#978da23e','#8f82993d','#93869819'),1.2)
      g.save();g.translate(1.1,0);line(rib,'#fffefb65',1);g.restore()
    }
    fill('M-27 17 Q-17 26 16 26 Q-4 30 -14 28 L-4 37 Q-21 28 -30 32Z','#8c809451')
    fill('M-25 31 Q-10 33 -3 39 Q-16 35 -25 38Z','#fffaf6cf')
    fill('M34 100 Q28 116 -14 122 Q5 116 11 111 Q29 109 34 100Z','#796f884b')
    fill('M32 106 Q30 120 -9 123 Q21 116 32 106Z','#fffdfbbf')
    fill('M36 117 Q29 125 6 128 Q26 131 31 142 L34 151 Q24 140 -4 136 Q10 134 16 132 Q11 127 -12 126 Q11 124 36 117Z',
         grad(-6,122,36,131,'#aca2b026','#76698272','#67597590'))
    line('M27 123 Q14 128 2 127','#8d809564',1.1)
    fill('M-33 128 Q-29 135 -9 137 Q-31 138 -34 134Z','#8e839762')
    line('M-30 137 Q-23 141 -15 140','#fffbf5a6',1.7)
    fill('M-34 138 Q-18 178 14 165 Q27 162 35 143 V195 H-39Z',
         grad(4,142,5,184,'#b9afbe18','#7b6e846f'))
    fill('M-32 170 Q-6 185 17 165 L34 160 V188H-38Z','#81728336')
    fill(cuff+' L24 18 Q-5 13 -25 20Z',grad(-24,3,23,1,'#bbb5c2','#f1eced','#fffdfb','#efedf1','#b5aebd'))
    for(let x=-18;x<=18;x+=6){
      line('M'+x+' -8 l-1 27','#8b83966c',1.45)
      line('M'+(x+1.5)+' -8 l-1 26','#fffefac4',1)
    }
    line(crease,'#82768b8c',1.8)
    line('M-19 20 Q-4 16 21 19','#fffefaac',1.6)
  })
  line(outline,grad(-32,110,32,121,'#4e3941','#685563','#50404b'),3.15)
  g.restore()
}
forearm(false)
forearm(true)
// The crease runs along the upper arm. Its underside darkens where
// the elbow compresses the wrap, with a soft shadow on the checks below.
g.save()
g.translate(1782,2162)
g.scale(1.5,1.5)
const hollow='M-32 0 C-37 30 -36 77 -14 92 C9 107 37 86 42 52 Q56 17 41 -26 Q1 -53 -32 0Z'
fill(hollow,grad(0,-43,0,104,'#52252400','#5627209c','#47231fd6','#47231f77','#4d2c2600'))
const armInside='M-26 -5 C-30 21 -32 62 -24 89 Q1 106 18 80 Q28 63 30 33 L27 -3 C18 -22 -15 -25 -26 -5Z'
fill(armInside,grad(-27,50,28,44,'#d28573','#ffddcb','#ffecdf','#ffc5b5','#d78174'))
clip(armInside,()=>{
  fill(armInside,grad(-15,20,18,86,'#cb74540b','#c0746155','#793f36bf'))
  fill('M-32 32 Q-4 61 33 12V-30H-32Z','#bd61463d')
  line('M-22 37 Q-22 50 -19 55','#fff9e880',3.7)
})
line(armInside,'#5c322c',3.3)
fill('M-26 88 C-2 94 21 76 27 39 Q37 77 10 98 Q-6 104 -26 88Z','#734434')
line('M-26 88 C-2 94 21 76 27 39','#47241f',2.7)
line('M-15 95 Q16 90 24 65','#db977f83',2)
fill('M38 49 Q56 18 41 -24 Q63 7 38 49Z','#4a211b5a')
g.restore()
// The lip is in front of the forearm. Its tips return into the fold
// while the middle runs over the compressed part of the fabric.
g.save()
g.translate(1872,2414)
g.scale(3,3)
const lip='M-30 2 C-18 -5 -4 1 8 5 Q19 9 36 -2'
const turn=lip+' Q21 22 -1 18 Q-22 12 -26 28 Q-33 21 -30 2Z'
fill(turn,grad(0,1,0,26,'#4e281f','#774235','#8a5543c7','#a5725200'))
line(lip,grad(-30,3,36,3,'#341d19','#41221d','#44251d','#37201c','#62332900'),3.6)
line('M-30 3 Q-33 12 -27 26',grad(0,3,0,26,'#321717','#512c28a0','#77452d00'),3.1)
line('M-26 7 Q-18 3 5 11 Q16 15 27 8','#f5c59982',1.9)
fill('M-24 14 Q-16 9 -1 16 Q16 21 28 12 Q19 24 -1 20 Q-19 14 -24 14Z','#522d233d')
g.restore()
// Narrow ribbing overlaps the heel of the palm. Its bound edge stays
// at the wrist even when the forearm points straight at the camera.
g.save()
g.translate(1968,2152)
g.scale(3,3)
g.beginPath()
g.rect(-24,-20,48,52)
g.clip()
const joint='M-22 21 L-21 -7 Q-3 -10 21 -7 L22 21'
fill(joint+'Z',grad(-22,6,22,6,'#bbb5c2','#f1eced','#fffdfb','#efedf1','#b5aebd'))
for(let x=-15;x<20;x+=6){
  line('M'+x+' -7l1 22','#948a9b77',1.4)
  line('M'+(x+1.4)+' -7l1 21','#fffefac4',1.2)
}
line(joint,'#53404a',2.7)
g.globalCompositeOperation='destination-in'
g.fillStyle=grad(0,4,0,20,'#000','#0000')
g.fillRect(-24,-16,48,42)
g.restore()
// The cloth hangs from the underarm, behind the brooch and front strip.
// Its ribs stay in fabric coordinates when the plaid slides over them.
// Store the length across the atlas and the width down, at twice scale.
g.save()
g.setTransform(0,2,2,0,16,2576)
g.lineCap=g.lineJoin='round'
const sleeve='M46 5 C68 1 92 22 94 53 L97 109 Q101 146 92 154 Q95 179 83 189 L78 224 Q52 240 22 225 Q15 208 14 187 Q4 168 9 150 C-1 129 5 103 7 70 Q6 16 46 5Z'
g.save();g.clip(new Path2D(sleeve))
g.fillStyle=grad(-2,130,97,144,'#a39da8','#d3cdd2','#f5eff0','#ece6eb','#c1bdcb','#98919e')
g.fillRect(-5,-5,118,280)
const pleat='M5 -9 C31 47 3 90 13 141 Q21 196 6 264 L-9 284 L-8 -9Z'
fill(pleat,grad(10,28,5,231,'#84788790','#6b637457','#e9e3e610','#67596991'))
fill('M35 -5 Q68 39 38 85 C12 124 29 151 18 196 C33 144 16 142 47 87 Q72 47 35 -5Z',
     grad(21,147,54,30,'#99919c07','#887e914c','#a7a1b338'))
fill('M76 0 Q58 96 80 145 Q68 197 61 254 L108 245 L107 0Z',
     grad(60,130,101,140,'#938d9c11','#8e84917e','#4a4054c4'))
for(let k=0;k<7;k++){
  const u=12+k*12
  const rib='M'+(u+9)+' 9 c 15 68 -28 69 -14 147 q 4 35 -7 68'
  line(rib,grad(0,18,0,199,'#62546600','#8984945a','#79728223','#736a7c00'),1.45)
  g.translate(2,0)
  line(rib,grad(0,21,0,172,'#fffaff00','#ffffff8a','#fff8ff66','#fffaff00'),1.2)
  g.translate(-2,0)
}
fill('M-1 62 Q14 87 65 69 Q38 82 17 82 Q30 92 58 86 Q23 98 -1 75Z',
     grad(3,78,54,90,'#7b70849d','#ab9fac69','#c9c0ce12'))
fill('M11 84 Q22 101 68 86 Q23 106 11 84Z','#fffaffdd')
line('M5 129 Q13 146 42 148','#786e834f',2.5)
fill('M-2 114 Q14 154 45 159 Q22 161 11 154 Q33 184 74 166 L115 173 L115 279 L-8 279Z',
     grad(35,138,21,211,'#6459708e','#d2cad5a1','#8a8192cb'))
fill('M3 143 Q30 187 69 174 Q27 194 3 143Z','#fff9faab')
line('M0 181 Q37 214 95 185','#776c7d85',2.1)
fill('M-8 208 Q25 224 54 215 Q25 236 -2 212Z','#7a7082b5')
g.restore()
line(sleeve,'#4e3639',3.4)
g.restore()
// Short return of the binding where the elbow lifts the outer edge.
g.save()
g.translate(588,2576)
const welt='M10 30 Q141 35 342 25 Q371 23 382 35 L370 56 C282 48 108 57 10 30Z'
fill(welt,grad(55,26,54,53,'#372122','#58312c','#875145','#ac7960'))
line('M10 30 Q141 35 342 25 Q371 23 382 35','#3e2321',5)
line('M161 37 Q326 29 363 36','#d9a27c70',2.8)
g.restore()

// The outermost fold on the viewer's left includes a row of yellow
// tassels. Separate it from the long front strips and the skirt. Keep
// the original, uncut portrait in the body slot for the resting pose.
const outerFold='M260 630 H423 V720 Q429 752 424 795 Q414 892 378 1068 L374 1104 L375 1148 '+
    'Q373 1155 361 1158 L357 1163 L349 1166 L346 1169 L338 1172 L330 1176 L316 1190 H260Z'
const binding='M289 1091 Q331 1063 385 1044'
const panel=createCanvas(200,570)
panel.getContext('2d').drawImage(atlas,260-186,630-472,200,570,0,0,200,570)
function foldLayer(slot,reverse,y,h,top,scale){
  g.save()
  g.translate(slot-260,top-y*scale)
  g.scale(1,scale)
  g.beginPath();g.rect(260,y,200,h);g.clip()
  // Give the returned edge a straight grain in the atlas. Its shape
  // in the pose comes from the hanging curve, including the fine trim.
  // Do not inherit the two sharp notches of the bunched standing pose.
  if(reverse){
    g.clip(new Path2D('M260 630 H460 V1200 H290 V765 L325 742.5 H260Z'))
    fill('M290 742.5 H337 L312 926 V1112 H290Z','#432322')
  }
  clip(outerFold,()=>g.drawImage(panel,260,630))
  // Both faces share a bound hem. On the back the weave is plain,
  // with a deep, warm occlusion under the arm and a softer lower fold.
  if(reverse){
    g.globalCompositeOperation='source-atop'
    clip(binding+' L438 1005 V630 H260 V1091Z',()=>{
      const field='M260 630 H445 V1100 H260Z'
      fill(field,grad(292,931,414,953,'#522e29','#805045','#9c6d5f','#b58370','#835449','#56302b'))
      fill(field,grad(342,748,336,1082,'#36191885','#46211e42','#864e4111','#ddb69b28'))
      fill('M300 788 Q326 870 310 915 Q300 949 311 974 Q307 951 321 918 Q337 872 300 788Z','#47252342')
      fill('M300 948 Q316 980 383 1019 Q329 1002 300 948Z','#532d275b')
      fill('M306 964 Q333 997 381 1023 Q346 1012 306 964Z','#e5b29454')
      fill('M287 1040 Q330 1001 308 964 Q346 997 287 1040Z','#66353161')
      fill('M292 1048 Q326 994 361 1012 Q330 1008 292 1048Z','#e3ad9140')
      const returnEdge='M368 644 Q341 704 325 742.5 L290 765 V1094'
      line(returnEdge,'#422222',8)
      g.save()
      g.translate(8,0)
      line(returnEdge,grad(0,760,0,1092,'#b5735166','#d29a7885','#c8886666'),2.15)
      g.restore()
      line(binding,'#542c27a1',3)
    })
    // The binding runs all the way down to the weighted fringe.
    line('M289 1093 Q331 1066 381 1047','#361d1ba1',3.2)
    line('M289 1096 Q331 1069 381 1050','#e1b38c9b',1.7)
    line('M290 1108 Q330 1084 380 1067','#311819b5',3.7)
  }else{
    // The check rolls away above the shared lower binding. The
    // fringe itself is drawn once and receives no pattern on its tips.
    g.globalCompositeOperation='destination-in'
    g.fillStyle=grad(0,989,0,1042,'#000','#000a','#0000')
    g.fillRect(260,y,200,h)
  }
  g.restore()
}
for(const [slot,reverse] of [[1200,false],[518,true]]){
  // Compact the upper part under the arm. The binding and tassels
  // stay at the one-to-one texel pitch of the portrait.
  foldLayer(slot,reverse,630,270,2056,2/3)
  foldLayer(slot,reverse,900,300,2236,1)
}

// A length of turned selvage. The same strip follows the diagonal
// from the back of the hand to the junction with the fringed hem.
// Along the roll, x is distance along the edge and y runs across it.
g.save()
g.translate(532,2712)
g.scale(2,2)
g.beginPath()
g.rect(0,-18,300,48)
g.clip()
g.fillStyle=grad(0,0,0,23,'#301919','#522b23','#744436','#784332','#69392f','#502823')
g.fillRect(0,0,300,23)
g.fillStyle=grad(0,22,0,30,'#3c1b17a0','#64341e00')
g.fillRect(0,22,300,8)
line('M0 1H300','#321917',2.6)
line('M0 5H300','#a66a5160',1.4)
line('M0 17H300','#552f25',3.5)
line('M0 17H300',grad(4,16,295,16,'#ae6c504a','#d49c70ce','#dea7809e','#c9856576','#e4ac838a','#c5916811'),2.3)
line('M0 22H300','#45231f',2.4)
g.globalCompositeOperation='destination-in'
g.fillStyle=grad(273,0,299,0,'#000','#000d','#0000')
g.fillRect(0,-18,300,48)
g.restore()

// Four small bunches, each with an inked silhouette, a warm shadow
// below the binding and a split, softly lit tip. They hang separately
// so widening the checked fold cannot stretch the yarn.
for(let i=0;i<4;i++){
  g.save()
  g.translate(1832+56*i,2596)
  g.scale(i%2?-2.5:2.5,2.5)
  g.lineJoin=g.lineCap='round'
  // Dark wool at the knot closes the little gaps between roots. The
  // lower fibres are free to separate when the pendants swing.
  fill('M-7.7 -5 H7.7 Q6.8 18 5.7 40 H-5.7 Q-7 17 -7.7 -5Z',
       grad(0,0,0,40,'#2f1c18','#311e1b','#3b251c94'))
  const tips=['Q5 73 1 71 L0 69 L-1 71 Q-5 72 -6 69',
              'Q5 71 2 71 L1 70 L0 71 Q-4 73 -6 71',
              'Q5 73 2 72 L1 69 L0 72 Q-5 73 -6 71',
              'Q6 71 1 70 L0 66 L-1 70 Q-4 72 -6 69'][i]
  const yarn='M-5.7 -5 H5.7 Q4.2 32 6 69 '+tips+' Q-4.2 35 -5.7 -5Z'
  fill(yarn,grad(-6,32,6,32,'#b4904c','#f2df91','#fae79c','#ecd988','#be974e'))
  clip(yarn,()=>{
    fill(yarn,grad(0,1,-1,33,'#38211ade','#8963336e','#ce9e4800'))
    line('M-2 9 Q0 41 -4 65','#fff9d0a2',1.1)
    line('M1 15 Q0 44 2 68','#b681357d',1.2)
    line('M2 22 Q2 48 4 69','#fff5bda4',1.1)
    line('M-1 25 Q1 41 0 69','#86632c77',.95)
  })
  line(yarn,'#251817',2.45)
  g.restore()
}

// Continue the skirt under the lifted fringe. Its side seam remains
// attached to the waist, independently of the moving plaid.
g.save()
g.translate(1664-316,2574-987)
const skirt='M381 993 Q369 1067 344 1217 H430 V993Z'
fill(skirt,grad(350,1140,404,1154,'#291819','#4f3733','#4b3433','#382526'))
clip(skirt,()=>{
  fill(skirt,grad(368,1019,365,1198,'#2a171b9c','#29151958','#2b1a1e00'))
  line('M386 994 Q374 1068 349 1219','#28181999',3)
  line('M389 994 Q377 1068 352 1219','#97635658',2)
})
line('M381 993 Q369 1067 344 1217','#211515',4.5)
g.restore()
writeFileSync(output,atlas.toBuffer('image/png'))

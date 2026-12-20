// Precompose the two supplied portraits once, at print resolution. The
// in-game rocket and the loose print share the same crop and lettering.
// node keepsake.mjs path/to/NightmareLilith-2.png path/to/Nailv.png
import {createCanvas, loadImage, Path2D} from '@napi-rs/canvas'
import fs from 'node:fs'
const [left,right]=process.argv.slice(2)
if(!left||!right) throw Error('Expected Lilith and Nailv portraits')
const [lilith,nailv]=await Promise.all([left,right].map(src=>loadImage(src)))
const res=5, print=createCanvas(184*res,224*res), c=print.getContext('2d')
c.scale(res,res)
c.translate(92,112)
c.lineJoin=c.lineCap='round'
c.imageSmoothingEnabled=true
c.imageSmoothingQuality='high'
function shape(path,fill,stroke,w=1) {
 if(typeof path==='string')path=new Path2D(path)
 if(fill){c.fillStyle=fill;c.fill(path)}
 if(stroke){c.lineWidth=w;c.strokeStyle=stroke;c.stroke(path)}
}
function fade(...colors) {
 const g=c.createLinearGradient(-35,-93,14,88)
 colors.forEach((col,i)=>g.addColorStop(i/(colors.length-1),col))
 return g
}
const paper=new Path2D()
paper.roundRect(-91,-111,182,222,4)
shape(paper,fade('#fffef7','#fff9ef','#fff2e1'),'#4d3442',1.9)
const film=new Path2D()
film.rect(-81,-100,162,162)
shape(film,fade('#334665','#598582','#ffd695','#ffd6a8'))
c.save()
c.clip(film)
c.translate(0,-19)
for(let i=0;i<38;i++){
 const x=-85+171*(i*37%53)/53,y=-84+166*(i*29%41)/41
 const spot=new Path2D()
 spot.arc(x,y,1+(i*13%11)*.46,0,Math.PI*2)
 shape(spot,i%3?'#fff9d752':'#ffd99796')
}
function place(sprite,x,y,a,k,cx,cy) {
 c.save()
 c.translate(x,y)
 c.rotate(a)
 c.scale(k,k)
 c.drawImage(sprite,-cx,-cy)
 c.restore()
}
place(lilith,-36.5,12,.223,.208,745,388)
place(nailv,39,11,-.165,.196,527,411)
function spark(x,y,r) {
 c.save()
 c.translate(x,y)
 c.scale(r,r)
 shape('M0 -1 Q.08 -.08 .78 0 Q.08 .08 0 1 Q-.08 .08 -.78 0 Q-.08 -.08 0 -1Z','#fffad9')
 c.restore()
}
for (const dot of [[-74,-18,4.3],[-68,-23,2.2],[1,-69,3.8],[6,-64,1.9],[72,44,4.7],[-70,55,3.5]]) spark(...dot)
c.restore()
shape(film,null,'#675054',1.25)
c.save()
c.translate(-4,86)
c.rotate(-.027)
c.fillStyle='#744234'
c.textAlign='center'
c.textBaseline='middle'
c.font='bold 23px "Snell Roundhand", "Georgia"'
c.fillText('Lilith',-39,0,55)
c.fillText('Nailv',44,0,59)
shape('M2 6 C-1 3 -8 -2 -6 -6 C-4 -10 1 -7 2 -4 C5 -11 13 -9 11 -3 C10 0 5 4 2 6Z','#f28b85','#9e4951',1.15)
shape('M4 -4 Q6 -7 8 -6',null,'#ffe2b5',1.3)
shape('M-63 12 Q-40 8 -16 11 M16 11 Q42 8 69 13',null,'#d49453',1.1)
c.restore()
fs.writeFileSync('Keepsake.png',print.toBuffer('image/png'))

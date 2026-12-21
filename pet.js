(() => {
  'use strict';
  // Each movie contains two synchronized views of one native render. The left
  // side stores premultiplied colour, the right stores its opacity as luma.
  const pet=document.getElementById('mascot'), line=document.getElementById('line');
  const canvas=pet.querySelector('canvas'), speech=pet.querySelector('.speech');
  const waveTime=73/60, w=canvas.width,h=canvas.height;
  const bell=document.querySelector('#bell');
  const reduced=matchMedia('(prefers-reduced-motion: reduce)');
  const script=[
    ['sway','一起摇摆～'], ['tea','喝口奶茶！'], ['glasses','看清啦～'], ['wink','今天也加油']
  ];
  function renderer(){
    const gl=canvas.getContext('webgl',{alpha:true,premultipliedAlpha:true,preserveDrawingBuffer:true,antialias:false,depth:false});
    if(!gl) {
      const aux=document.createElement('canvas');
      aux.width=w*2;aux.height=h;
      const input=aux.getContext('2d',{willReadFrequently:true});
      const output=canvas.getContext('2d');
      return v=>{
        input.drawImage(v,0,0);
        const data=input.getImageData(0,0,w,h), a=input.getImageData(w,0,w,h).data;
        const d=data.data;
        for(let i=0;i<d.length;i+=4){
          const opacity=a[i];
          d[i+3]=opacity<9?0:opacity;
          if(opacity>8&&opacity<255) {
            const expand=255/opacity;
            d[i]*=expand;d[i+1]*=expand;d[i+2]*=expand;
          }
        }
        output.putImageData(data,0,0);
      };
    }
    const prog=gl.createProgram();
    function shader(type,code) {
      const sh=gl.createShader(type);
      gl.shaderSource(sh,code);gl.compileShader(sh);
      if(!gl.getShaderParameter(sh,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(sh));
      gl.attachShader(prog,sh);
    }
    shader(gl.VERTEX_SHADER,'attribute vec2 pos; varying vec2 uv; void main(){uv=vec2((pos.x+1.)*.25,(1.-pos.y)*.5);gl_Position=vec4(pos,0.,1.);}');
    shader(gl.FRAGMENT_SHADER,'precision highp float; varying vec2 uv; uniform sampler2D movie; void main(){vec3 c=texture2D(movie,uv).rgb;float a=texture2D(movie,uv+vec2(.5,0.)).r; a=clamp((a-.024)/.956,0.,1.); gl_FragColor=vec4(min(c,vec3(a)),a);}');
    gl.linkProgram(prog);
    if(!gl.getProgramParameter(prog,gl.LINK_STATUS))throw Error('WebGL link');
    gl.useProgram(prog);
    gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,1,-1,-1,1,1,1]),gl.STATIC_DRAW);
    const p=gl.getAttribLocation(prog,'pos');
    gl.enableVertexAttribArray(p);gl.vertexAttribPointer(p,2,gl.FLOAT,false,0,0);
    gl.bindTexture(gl.TEXTURE_2D,gl.createTexture());
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
    return video=>{
      if(gl.isContextLost())throw Error('WebGL unavailable');
      gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,video);
      gl.drawArrays(gl.TRIANGLE_STRIP,0,4);
    };
  }

  let paint, rotation=0, busy=false, reset, cancelled=false;
  const clips=new Map();
  function movie(name){
    if(!clips.has(name)) {
      const v=document.createElement('video');
      v.muted=true; v.playsInline=true; v.preload='auto';
      v.src='assets/'+name+'.mp4';
      clips.set(name,v);
    }
    return clips.get(name);
  }
  function play(v,from=0,to=Infinity){
    return new Promise((resolve,reject)=>{
      let done=false, raf, last=-1;
      const timeout=setTimeout(()=>finish(true),12500);
      function finish(failed=false){
        if(done)return;
        done=true; v.pause();clearTimeout(timeout);cancelAnimationFrame(raf);
        v.onended=v.onerror=v.onloadedmetadata=null;
        if(failed)reject(Error('播放中断'));else resolve();
      }
      function sample(){
        if(done)return;
        if(cancelled||document.hidden)return finish(true);
        if(!v.seeking && v.readyState>=2 && v.currentTime>=from-.025 && v.currentTime!==last){
          last=v.currentTime;
          try{paint(v);}catch{finish(true);return;}
          pet.classList.add('acting');
          if(last>=to) {finish();return;}
        }
        raf=requestAnimationFrame(sample);
      }
      function start(){
        v.currentTime=from;
        v.play().then(sample).catch(()=>finish(true));
      }
      v.onended=()=>finish();
      v.onerror=()=>finish(true);
      if(v.error)finish(true);
      else if(v.readyState>=1)start();
      else v.onloadedmetadata=start;
    });
  }
  function greet(text){
    line.textContent=text;
    speech.classList.remove('pop');
    void speech.offsetWidth;
    speech.classList.add('pop');
  }
  document.addEventListener('visibilitychange',()=>{if(document.hidden)cancelled=true;});
  pet.addEventListener('click',async()=>{
    if(busy)return;
    busy=true;cancelled=false;
    const [name,phrase]=script[rotation++%script.length];
    clearTimeout(reset);greet(phrase);
    if(document.getElementById('music').paused){
      bell.currentTime=0;bell.volume=.2;bell.play().catch(()=>{});
    }
    try {
      if(!reduced.matches){
        if(!paint)paint=renderer();
        const wave=movie('wave'), action=movie(name);
        await play(wave,waveTime);
        await play(action);
        await play(wave,0,waveTime);
      }
    } catch { /* Keep the full resolution waving illustration on restricted devices. */ }
    finally {
      pet.classList.remove('acting');busy=false;
      reset=setTimeout(()=>greet('欢迎光临～'),reduced.matches?2300:580);
    }
  });
})();

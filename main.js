(() => {
  'use strict';
  const $ = q => document.querySelector(q);
  const all = q => Array.from(document.querySelectorAll(q));
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const nav = $('#main-nav'), menu = $('.menu'), head = $('#masthead');
  const links = all('#main-nav a');
  const sections = links.map(a => $(a.hash));
  const toast = $('.toast');
  let toastTimer;
  function notice(message){
    clearTimeout(toastTimer);
    toast.textContent = message;
    toast.hidden = false;
    toastTimer = setTimeout(() => toast.hidden = true, 2600);
  }
  function expand(open) {
    nav.classList.toggle('open',open);
    menu.setAttribute('aria-expanded',String(open));
    menu.setAttribute('aria-label',open?'关闭导航':'打开导航');
    menu.querySelector('use').setAttribute('href',open?'#close':'#bars');
  }
  menu.onclick = () => expand(!nav.classList.contains('open'));
  document.addEventListener('click',e => {
    if(nav.classList.contains('open') && !menu.contains(e.target)) expand(false);
  });
  document.addEventListener('keydown',e=>{
    if(e.key === 'Escape' && nav.classList.contains('open')) { expand(false); menu.focus(); }
  });
  head.addEventListener('focusout',e=>{ if(!head.contains(e.relatedTarget)) expand(false); });
  matchMedia('(max-width: 960px)').addEventListener('change',()=>expand(false));
  let tick = false, active = -1;
  function scrollMark() {
    tick = false;
    let index = 0;
    for(let i=1;i<sections.length;i++) if(sections[i].getBoundingClientRect().top <= head.offsetHeight + 90) index=i;
    if(scrollY + innerHeight > document.documentElement.scrollHeight - 4) index=sections.length-1;
    if(active === index) return;
    links.forEach((a,i)=>i === index ? a.setAttribute('aria-current','location') : a.removeAttribute('aria-current'));
    active = index;
  }
  addEventListener('scroll',()=>{ if(!tick){ tick=true; requestAnimationFrame(scrollMark); } },{passive:true});
  addEventListener('resize',scrollMark);
  scrollMark();

  const music = $('#music'), musicButton = $('.music');
  music.volume = .32;
  function stateMusic(){
    const on = !music.paused;
    musicButton.setAttribute('aria-pressed',String(on));
    musicButton.title = on ? '暂停花店主题曲' : '播放花店主题曲';
    musicButton.setAttribute('aria-label',musicButton.title);
  }
  music.onplay = music.onpause = stateMusic;
  function playTheme(){
    return music.play().catch(()=>notice('音乐没能播放，请再试一次。'));
  }
  musicButton.onclick=()=>{
    if(music.paused){ playTheme(); notice('正在播放《一起收工》· 花店铃音版'); }
    else music.pause();
  };

  // Each shelf scrolls independently. Both use the same video player.
  function setupReel(section) {
    const rail=section.querySelector('.rail'), dots=section.querySelector('.pagination');
    const cards=Array.from(rail.querySelectorAll('.scene'));
    const group={cards,folder:section.id,daily:section.id==='daily'};
    const label=section.querySelector('h3').textContent.trim();
    let distance, pages, shown, per;
    function go(i, instant = false) {
      const pos = Math.max(0,Math.min(i,pages-1));
      rail.scrollTo({left: pos * distance, behavior: instant || reduced.matches ? 'instant':'smooth'});
    }
    function setDot() {
      const index = Math.max(0,Math.min(pages-1,Math.round(rail.scrollLeft/distance)));
      if(index === shown) return;
      [...dots.children].forEach((dot,i)=>i===index?dot.setAttribute('aria-current','true'):dot.removeAttribute('aria-current'));
      shown=index;
    }
    function measure() {
      distance = cards[1].getBoundingClientRect().x - cards[0].getBoundingClientRect().x;
      per = parseInt(getComputedStyle(rail).getPropertyValue('--per'),10);
      const steps = cards.length - per + 1;
      if(steps !== pages) {
        pages = steps;
        dots.replaceChildren();
        for(let i=0;i<pages;i++) {
          const dot=document.createElement('button');
          dot.type='button';
          dot.setAttribute('aria-label',label+'，显示第 '+(i+1)+' 至 '+(i+per)+' 个');
          dot.title = cards[i].querySelector('.caption-title').textContent.trim() + ' · ' + cards[i+per-1].querySelector('.caption-title').textContent.trim();
          dot.onclick=()=>go(i);
          dots.append(dot);
        }
      }
      shown = -1;
      setDot();
    }
    rail.addEventListener('scroll',setDot,{passive:true});
    new ResizeObserver(measure).observe(rail);
    measure();
    rail.addEventListener('keydown', e=>{
      if(e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
      const i=cards.indexOf(e.target.closest('.scene')) + (e.key==='ArrowRight'?1:-1);
      if(!cards[i]) return;
      e.preventDefault();
      cards[i].focus({preventScroll:true});
      if(i<shown) go(i);
      else if(i>=shown+per) go(i-per+1);
    });
    let drag=null, suppress=false;
    rail.classList.add('draggable');
    rail.addEventListener('pointerdown', e=>{
      if(e.pointerType==='mouse' && e.button===0) drag={x:e.clientX,left:rail.scrollLeft};
    });
    rail.addEventListener('pointermove',e=>{
      if(!drag) return;
      const dx=e.clientX-drag.x;
      if(!suppress && Math.abs(dx)>5) {
        suppress=true;
        rail.setPointerCapture(e.pointerId);
        rail.classList.add('dragging');
      }
      if(suppress)rail.scrollLeft=drag.left-dx;
    });
    function endDrag(){
      if(!drag)return;
      drag=null;
      const i=Math.round(rail.scrollLeft/distance);
      rail.classList.remove('dragging');
      if(suppress) { go(i); setTimeout(()=>suppress=false,0); }
    }
    for(const ev of ['pointerup','pointercancel','lostpointercapture']) window.addEventListener(ev,endDrag);
    cards.forEach((card,i)=>card.onclick=()=>{if(!suppress) start(group,i,false);});
    section.querySelector('.play-set').onclick=()=>start(group,0,true);
  }

  const viewer=$('#viewer'), title=$('#media-title'), desc=$('#media-desc');
  const player=$('#player'), still=$('#lightbox'), stepper=$('#scene-controls');
  const prev=$('#prev'), next=$('#next'), counter=$('#counter');
  let scene=0, resume=false, playlist=null, continuous=false;
  function present(mode,caption,text='') {
    if (!viewer.open){
      resume = mode==='tour' && !music.paused;
      if(resume) music.pause();
      viewer.showModal();
    }
    viewer.dataset.mode=mode;
    title.textContent=caption;
    desc.textContent=text;
    player.hidden=mode==='image';
    still.hidden=mode!=='image';
    stepper.hidden=mode!=='scene';
    viewer.scrollTop=0;
  }
  function play(src,silent,loop=false) {
    player.pause();
    player.muted = silent;
    player.loop = loop;
    player.src=src;
    player.play().catch(e=>{
      if(e.name!=='AbortError' && !player.error && viewer.open)desc.textContent='请点播放键开始观看。';
    });
  }
  player.onerror=()=>{if(viewer.open)desc.textContent='视频暂时无法播放，请检查网络后重新打开。';};
  function start(group,i,sequence){
    playlist=group;
    continuous=sequence;
    prev.textContent=group.daily?'上一个':'上一幕';
    next.textContent=group.daily?'下一个':'下一幕';
    showScene(i);
  }
  function showScene(i) {
    const {cards,folder}=playlist;
    scene=(i+cards.length)%cards.length;
    const card=cards[scene];
    present('scene',card.querySelector('.caption-title').textContent,card.dataset.story);
    counter.textContent=(continuous?'连播 · ':'')+(scene+1)+' / '+cards.length;
    play('assets/'+folder+'/'+card.dataset.index+'.mp4',true,!continuous);
  }
  player.onended=()=>{
    if(!viewer.open||!continuous||!playlist||viewer.dataset.mode!=='scene')return;
    if(scene+1<playlist.cards.length) showScene(scene+1);
    else counter.textContent='连播结束';
  };
  prev.onclick=()=>showScene(scene-1);
  next.onclick=()=>showScene(scene+1);
  all('.reel').forEach(setupReel);
  $('#watch').onclick=()=>{
    present('tour','奶绿小管家 · 9 秒上手','把鼠标移到奶绿帽子的右上角。点气泡记待办、设提醒，点日历查看或修改安排。');
    play('assets/preview.mp4',true);
  };
  viewer.addEventListener('keydown',e=>{
    if(viewer.dataset.mode!=='scene'||e.target===player)return;
    if(e.key==='ArrowLeft'||e.key==='ArrowRight'){
      e.preventDefault(); showScene(scene+(e.key==='ArrowLeft'?-1:1));
    }
  });
  $('.close').onclick=()=>viewer.close();
  viewer.onclick=e=>{if(e.target===viewer)viewer.close();};
  viewer.onclose=()=>{
    playlist=null;
    continuous=false;
    player.pause();
    player.removeAttribute('src');player.load();
    still.removeAttribute('src');
    if(resume)playTheme();
    resume=false;
  };
  function zoom(img,caption){
    still.src=img.src;
    still.alt=img.alt;
    present('image',caption,img.alt);
  }
  const features=all('.feature h3 button'), visual=$('.visual'), shot=$('.shot');
  const previews={
    butler:['奶绿小管家','奶绿把取花从 09:00 改到 09:30，并设为 09:20 提醒，等待确认'],
    'brief-morning':['花店早报','早报里的今日安排、直播与待办示例'],
    'brief-evening':['花店晚报','晚报里的今日回顾、待办顺延与明日安排示例'],
    'chat-bridge':['花店弹幕机','花店弹幕机中的示例任务和两张置顶完成卡'],
    calendar:['花店日历','花店日历中的日程与直播排期示例'],
    settings:['花店设置','花店设置中的登录启动和更新选项']
  };
  const editions=all('.editions button');
  function showPreview(key) {
    const [name,description]=previews[key];
    visual.dataset.state=key;
    visual.setAttribute('aria-label','放大'+name+'示例');
    shot.src='assets/'+key+'.png';
    shot.alt=description;
    if(!reduced.matches) shot.animate([{opacity:.35,translate:'0 5px'},{opacity:1,translate:'0 0'}],{duration:280});
  }
  features.forEach(button=>button.onclick=()=>{
    if(button.getAttribute('aria-expanded')==='true') {visual.click();return;}
    for (const item of features){
      item.setAttribute('aria-expanded',String(item===button));
      document.getElementById(item.getAttribute('aria-controls')).hidden=item!==button;
    }
    showPreview(button.dataset.shot==='brief-morning' ? editions.find(b=>b.getAttribute('aria-pressed')==='true').dataset.edition : button.dataset.shot);
  });
  editions.forEach(button=>button.onclick=()=>{
    editions.forEach(b=>b.setAttribute('aria-pressed',String(b===button)));
    showPreview(button.dataset.edition);
  });
  visual.onclick=()=>zoom(shot,previews[visual.dataset.state][0]);
  $('.screenshot-btn').onclick=()=>zoom($('.screenshot-btn img'),'欢迎来到花店');
  const copy=$('#copy');
  copy.onclick=async()=>{
    try {
      await navigator.clipboard.writeText(copy.dataset.hash);
      notice('已复制 DMG 的 SHA-256 校验值');
    } catch {
      const code=$('#hash');code.textContent=copy.dataset.hash;code.hidden=false;
      const range=document.createRange();range.selectNodeContents(code);
      const sel=getSelection();sel.removeAllRanges();sel.addRange(range);
      notice('已选中校验值，请手动复制。');
    }
  };
})();

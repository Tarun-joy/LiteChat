// Timing and radii fitted to the clip, not an astronomical ephemeris.
// Check the source at 0, 6, 12, 18, 24, 26, 28 and 52 seconds.
(() => {
  const tau = 2 * Math.PI, size = 540
  const clamp = x => Math.max(0,Math.min(1,x))
  const smooth = x => clamp(x)**2 * (3-2*clamp(x))
  const polar = (r,a) => [r*Math.cos(a),r*Math.sin(a)]
  const add = (a,b) => [a[0]+b[0],a[1]+b[1]]
  const mix = (a,b,k) => a.map((x,i) => x+(b[i]-x)*k)
  const zero = [0,0]
  const colour = name => getComputedStyle(document.documentElement).getPropertyValue('--taste-'+name).trim()
  const gold=colour('hot'), blue=colour('aqua'), lilac=colour('lunar')
  const reduced = matchMedia('(prefers-reduced-motion: reduce)')
  const surface = (w,h=w) => {
    const el=document.createElement('canvas')
    el.width=w; el.height=h
    return el.getContext('2d')
  }
  function glow(ctx,p,r,stops) {
    const g=ctx.createRadialGradient(...p,0,...p,r)
    for(const [offset,ink] of stops) g.addColorStop(offset,ink)
    ctx.fillStyle=g
    ctx.fillRect(p[0]-r,p[1]-r,2*r,2*r)
  }
  function circle(ctx,p,r,ink,width) {
    ctx.strokeStyle=ink;ctx.lineWidth=width
    ctx.beginPath();ctx.arc(...p,r,0,tau);ctx.stroke()
  }
  function line(ctx,a,b,inks,width) {
    const grad=ctx.createLinearGradient(...a,...b)
    inks.forEach((c,i)=>grad.addColorStop(i/(inks.length-1),c))
    ctx.strokeStyle=grad;ctx.lineWidth=width
    ctx.beginPath();ctx.moveTo(...a);ctx.lineTo(...b);ctx.stroke()
  }

  // The stars are fixed; the camera can change centre without dragging the sky.
  let seed=371
  const random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)
  function sky() {
    const ctx=surface(1080)
    ctx.scale(2,2)
    ctx.fillStyle=colour('ground');ctx.fillRect(0,0,size,size)
    for(let i=0;i<450;i++){
      const x=random()*size
      glow(ctx,[x,510-x*.85+(random()+random()-1)*195],5+random()*67,[[0,'#33458909'],[1,'#1c347500']])
    }
    for(let i=0;i<2600;i++){
      const x=random()*size,y=random()*size,r=.18+random()**5*.88
      ctx.globalAlpha=.08+random()**3*.36
      glow(ctx,[x,y],r*1.8,[[0,'#abcaff'],[1,'#618cdb00']])
    }
    return ctx.canvas
  }
  const stars=sky()
  // Analytic, layered, original materials. No video pixels are sampled.
  function disc(kind) {
    const ctx=surface(320),r=142
    ctx.translate(160,160)
    const sun=kind==='sun',earth=kind==='earth',venus=kind==='venus'
    const inks=sun?['#ffed87','#ff9e08','#e04200']:earth?['#70dbff','#1051aa','#061931']:
      venus?['#fff3c1','#cc7f4c','#784035']:['#f6fbff','#99aaca','#404661']
    ctx.beginPath();ctx.arc(0,0,r,0,tau);ctx.save();ctx.clip()
    glow(ctx,[-55,-75],270,[[0,inks[0]],[.68,inks[1]],[1,inks[2]]])
    // Broken coastlines and cloud banks, kept small enough to read through the halo.
    if(earth) {
      const lands=[[-89,-42,66,40,.34],[-5,63,28,65,.32],[97,-60,62,38,-.52],[97,22,29,56,.18],[-16,-112,23,19,0]]
      for(const [x,y,w,h,a] of lands) {
        ctx.fillStyle='#639775';ctx.beginPath()
        for(let i=0;i<=80;i++) {
          const u=tau*i/80,d=.8+random()*.35+.17*Math.sin(u*3.7)
          const dx=w*d*Math.cos(u),dy=h*d*Math.sin(u)
          ctx.lineTo(x+dx*Math.cos(a)-dy*Math.sin(a),y+dy*Math.cos(a)+dx*Math.sin(a))
        }
        ctx.closePath();ctx.fill()
      }
    }
    for(let i=0;i<10500;i++) {
      const x=random()*300-150,y=random()*300-150
      const swirls=Math.sin(x*.036+2*Math.sin(y*.046))+Math.cos(.052*y+.048*x)+Math.sin(.027*y-.051*x)
      const spot=sun?swirls*.5+random()*2.7:swirls
      ctx.globalAlpha=earth ? .05+random()*.32:.13+random()*.39
      ctx.fillStyle=sun?(spot>1.7?'#fffa8c':'#ff8205'):
        earth?(Math.sin(y*.088+.81*Math.sin(.072*x)+x*.014+random())+random()>1.18?'#dcf9ff':'#2c63b740'):
        spot>0?inks[0]:inks[2]
      ctx.beginPath();ctx.ellipse(x,y,random()*11+2,random()*6+.6,swirls*.23,0,tau);ctx.fill()
    }
    ctx.globalAlpha=1
    if(!sun)glow(ctx,[-77,-80],245,[[0,'#ffffff30'],[.48,'#090f1b00'],[1,'#020617ba']])
    glow(ctx,zero,r,[[0,'#ffffff00'],[.88,'#ffffff00'],[1,sun?'#fff854':'#8bcfff']])
    ctx.restore()
    return ctx.canvas
  }
  const textures=Object.fromEntries(['sun','earth','moon','venus'].map(k=>[k,disc(k)]))
  function body(ctx,p,r,kind,t) {
    const sun=kind==='sun'
    const ink=sun?'#ff7209':kind==='earth'?'#1684ff':kind==='venus'?'#ffa560':'#92bcff'
    glow(ctx,p,r*3.7,[[0,ink+'ab'],[.26,ink+'5c'],[.45,ink+'1a'],[1,ink+'00']])
    glow(ctx,p,r*1.8,[[0,ink+'ef'],[.54,ink+'c4'],[.73,ink+'3a'],[1,ink+'00']])
    ctx.save();ctx.translate(...p)
    if(sun) {
      for(let i=0;i<94;i++) {
        const a=tau*i/94
        const u=r*(1+.07*Math.sin(14*a+t*2)+.05*Math.cos(25*a-3*t))
        glow(ctx,polar(u,a),r*.19,[[0,'#ffdf548f'],[1,'#ff550000']])
      }
    }
    ctx.rotate(t*(sun?.075:.028))
    const d=r*160/142
    ctx.drawImage(textures[kind],-d,-d,2*d,2*d)
    circle(ctx,zero,r,sun?'#ffe474':'#cef5ff',r*.045)
    ctx.restore()
  }

  // Integrate a short linear velocity ramp at each end. A 24 s smoothstep
  // over the entire pass would be too slow at the start and rush the middle.
  function phase(t) {
    const ramp=1.5, span=24
    const x=span*clamp(t/span), edge=Math.min(x,span-x)
    const f=(edge<ramp ? edge*edge/(2*ramp) : edge-ramp/2)/(span-ramp)
    return x>span/2?1-f:f
  }
  function points(u,view) {
    if(view==='rose')return [zero,polar(212,-8*tau*u-.4),polar(153,-13*tau*u-.4)]
    const a=52.5*Math.PI/180-tau*u
    const earth=polar(164,a),moon=polar(79,13*a)
    if(view==='earth')return [polar(-221,a),zero,polar(106,13*a)]
    return [zero,earth,add(earth,moon)]
  }
  function deposit(ctx,view,u,tip) {
    const [s,e,m]=points(u,view)
    if(view==='sun') {
      line(ctx,s,m,tip?[gold,'#ffde92','#f5f8ff']:[gold+'79','#fe7d2530','#bb6ede12'],tip?1.24:.53)
      line(ctx,e,m,tip?[blue,'#eeffff']:[blue+'e0','#8ebaffca',lilac+'d4'],tip?1.5:.82)
    } else {
      const inks=view==='earth'?[gold,'#d2bdde',blue]:['#73d5ff','#c0a3ff','#ffbb6a']
      line(ctx,view==='earth'?s:e,m,inks.map(v=>v+(tip?'ff':'b4')),tip?1.65:.70)
    }
  }
  // A history buffer is only extended, never rotated. Rebuild deterministically
  // after a reverse scrub. The live line can move between samples.
  function history() {
    let count=0,previous='',layer
    return (ctx,view,u,alpha)=>{
      const density=view==='sun'?528:view==='earth'?384:500
      const end=Math.floor(density*u)
      if(!layer||previous!==view||end<count) {
        layer=surface(1080);layer.scale(2,2);layer.translate(270,270)
        previous=view;count=0
      }
      while(count<end) {
        const u=count++/density
        deposit(layer,view,u,false)
        if(view==='sun') {
          const a=points(u,view)[2],b=points(count/density,view)[2]
          line(layer,a,b,[lilac+'bb',lilac+'bb'],1.08)
        }
      }
      ctx.save();ctx.globalAlpha=clamp(alpha)
      ctx.drawImage(layer.canvas,-270,-270,540,540)
      if(alpha>1) {
        ctx.globalCompositeOperation='lighter';ctx.globalAlpha=alpha-1
        ctx.drawImage(layer.canvas,-270,-270,540,540)
      }
      ctx.restore()
    }
  }
  function scene(ctx,t,kind,full,layer) {
    const local=t%28, view=kind==='rose'?'rose':t>=28 && t<56?'earth':'sun'
    const u=phase(local),back=view==='earth'?'sun':'earth'
    const move=kind==='rose'?0:smooth((local-26)/2)
    const [sun,earth,moon]=points(u,view).map((p,i)=>mix(p,points(0,back)[i],move))
    const textureTime=kind==='rose'?local:t%56
    const zoom=view==='earth'?1-move:move
    const fade=(1+.37*smooth((local-24.4)/.65))*(1-smooth((local-25.18)/.92))
    ctx.drawImage(stars,0,0,540,540)
    ctx.translate(270,270)
    if(view==='rose') {
      circle(ctx,zero,212,'#437bbd88',.8);circle(ctx,zero,153,'#d9936370',.8)
    } else {
      circle(ctx,mix(sun,earth,zoom),164+57*zoom,zoom>.5?'#9c5e4272':'#4678af8c',.82)
      circle(ctx,earth,79+27*zoom,'#6595cb77',.69)
    }
    ctx.save()
    if(full)ctx.rotate(.15*t)
    layer(ctx,view,full?1:u,full?1:fade)
    ctx.restore()
    if(!move)deposit(ctx,view,u,true)
    else {
      line(ctx,sun,moon,[gold,'#fff3cd'],1.24)
      if(zoom<.98)line(ctx,earth,moon,[blue,'#eeffff'],1.4)
    }
    body(ctx,sun,30,'sun',textureTime)
    body(ctx,earth,19+7*zoom,'earth',textureTime)
    body(ctx,moon,view==='rose'?15:8+2*zoom,view==='rose'?'venus':'moon',textureTime)
  }
  function setup(root,kind) {
    const canvas=root.querySelector('canvas'),ctx=canvas.getContext('2d')
    const [toggle,replay]=root.querySelectorAll('button')
    const control=root.querySelector('input'),out=root.querySelector('output')
    const layers=[history(),history()]
    let time=reduced.matches?24:0,paused=reduced.matches,last=0,frame=0
    function paint() {
      const scale=canvas.width/540
      ctx.setTransform(scale,0,0,scale,0,0)
      if(kind==='light') {
        ctx.drawImage(stars,0,0,540,540)
        const moon=[435+24*Math.sin(time*.4),134-48*Math.sin(time*.7)]
        line(ctx,[90,135],moon,[gold,'#edc3ab','#f9faff'],1.5)
        line(ctx,[326,170],moon,[blue,'#e3faff'],1.8)
        body(ctx,[90,135],49,'sun',time);body(ctx,[326,170],32,'earth',time);body(ctx,moon,12,'moon',time)
      } else {
        const split=kind==='compare'
        for(let i=0;i<(split?2:1);i++) {
          ctx.save()
          if(split){ctx.translate(i*270,0);ctx.scale(.5,.5)}
          ctx.beginPath();ctx.rect(0,0,540,540);ctx.clip()
          scene(ctx,time,kind,split&&i===0,layers[i])
          ctx.restore()
        }
      }
      control.value=time;out.value=time.toFixed(1)+' s'
      toggle.textContent=paused?'Play':'Pause'
    }
    function tick(now) {
      if(last)time=(time+Math.min(100,now-last)/1000)%Number(control.max)
      last=now;paint();frame=requestAnimationFrame(tick)
    }
    function run() {
      cancelAnimationFrame(frame);last=0;paint()
      if(!paused&&!document.hidden)frame=requestAnimationFrame(tick)
    }
    const resize=new ResizeObserver(()=>{
      canvas.width=Math.round(canvas.clientWidth*2)
      canvas.height=Math.round(canvas.clientHeight*2)
      paint()
    })
    resize.observe(canvas)
    toggle.onclick=()=>{paused=!paused;run()}
    replay.onclick=()=>{time=0;paused=false;run()}
    control.oninput=()=>{time=Number(control.value);paused=true;run()}
    document.addEventListener('visibilitychange',run)
    run()
    return ()=>{cancelAnimationFrame(frame);resize.disconnect();document.removeEventListener('visibilitychange',run)}
  }
  for(const id of ['trace','compare','light','rose'])taste.setup(id,root=>setup(root,id))
})()

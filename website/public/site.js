const lang = document.querySelector('#lang');
const labels = document.querySelectorAll('[data-ko]');
for (const label of labels) label.dataset.en = label.textContent;
function language(ko) {
  const code = ko ? 'ko' : 'en';
  document.documentElement.lang = code;
  document.title = ko ? 'Rocket — Mac용 앱 런처' : 'Rocket — App launcher for Mac';
  lang.textContent = ko ? 'English' : '한국어';
  lang.setAttribute('aria-label',lang.textContent);
  for (const label of labels) label.textContent = label.dataset[code];
  document.querySelectorAll('video').forEach((video,i) => video.setAttribute('aria-label',modes[i].textContent));
}
const modes = document.querySelectorAll('.modes button');
const demos = document.querySelectorAll('article');
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
let choice = navigator.language.startsWith('ko');
try { choice = (localStorage.getItem('rocket-lang') ?? navigator.language).startsWith('ko'); } catch {}
language(choice);
lang.onclick = () => {
  language(document.documentElement.lang !== 'ko');
  try { localStorage.setItem('rocket-lang',document.documentElement.lang); } catch {}
};
function select(index) {
  demos.forEach((demo,i) => {
    demo.hidden = i !== index;
    modes[i].setAttribute('aria-pressed',String(!demo.hidden));
    const video = demo.querySelector('video');
    if (demo.hidden) video.pause();
    else if (!reduced.matches) video.play().catch(()=>{});
  });
}
modes.forEach((button,i) => button.onclick = () => select(i));
document.querySelectorAll('a[href="#demo"]').forEach(a => a.onclick = () => select(0));
const visibility = new IntersectionObserver(entries => {
  for (const {target,isIntersecting} of entries) {
    if (!isIntersecting) target.pause();
  }
});
document.querySelectorAll('video').forEach(video => visibility.observe(video));

// Paint a deterministic twilight landscape once per viewport size.
const canvas = document.querySelector('canvas');
function draw() {
  const w = canvas.clientWidth, h = canvas.clientHeight;
  const scale = Math.min(devicePixelRatio,2,3200/w);
  canvas.width = Math.round(w*scale);
  canvas.height = Math.round(h*scale);
  const c = canvas.getContext('2d');
  c.scale(scale,scale);
  let seed = 81;
  const rand = () => (seed = seed*16807 % 2147483647)/2147483647;
  const sky = c.createLinearGradient(0,0,0,h);
  for (const [at,color] of [[0,'#030b1d'],[.3,'#0d2452'],[.56,'#214788'],[.7,'#506dc4'],[.79,'#cb93b6'],[.86,'#ffb678'],[1,'#ffded1']]) sky.addColorStop(at,color);
  c.fillStyle=sky; c.fillRect(0,0,w,h);
  function light(x,y,r,color) {
    const g = c.createRadialGradient(x,y,0,x,y,r);
    g.addColorStop(0,color);g.addColorStop(1,'transparent');
    c.fillStyle=g;c.fillRect(x-r,y-r,2*r,2*r);
  }
  light(w*.8,h*.45,w*.47,'#1a81fa44');
  light(w*.23,h*.84,w*.37,'#ff986b60');
  for(let i=0;i<w*h/1250;i++){
    const x=rand()*w,y=rand()*h*.78,r=rand()**5*1.16+.22;
    c.globalAlpha=(.32+rand()*.67)*(1-y/h);
    if(r>1.2) light(x,y,7,'#bedcffa0');
    c.fillStyle='#fff';c.beginPath();c.arc(x,y,r,0,7);c.fill();
  }
  c.globalAlpha=1;
  const ridges=[
    ['#846995','#d48f9f',[.65,.7,.75,.78,.81,.8,.77,.75,.72,.7,.68]],
    ['#524c87','#996c9a',[.66,.71,.74,.79,.8,.825,.8,.78,.74,.695,.66]],
    ['#313768','#65558b',[.68,.735,.78,.82,.84,.83,.806,.795,.75,.72,.69]],
    ['#182553','#423769',[.73,.75,.813,.84,.855,.85,.825,.81,.785,.75,.745]],
    ['#101b3d','#232450',[.77,.816,.84,.86,.87,.86,.85,.828,.81,.795,.77]],
    ['#090f28','#101935',[.805,.84,.864,.88,.884,.88,.87,.85,.84,.817,.79]],
    ['#060b17','#060b17',[.84,.868,.895,.907,.925,.916,.89,.88,.865,.855,.829]]
  ];
  ridges.forEach(([top,bottom,points],layer) => {
    const g=c.createLinearGradient(0,h*.69,0,h*.915);
    g.addColorStop(0,top);g.addColorStop(1,bottom);
    c.fillStyle=g;c.beginPath();c.moveTo(0,h);
    const waves=Array.from({length:10},(_,i)=>[rand()*6,2**i*19+rand()*10,.012*.61**i]);
    for(let x=0;x<=w;x++){
      const u=x/w*10,k=Math.min(9,Math.floor(u)),t=u-k;
      const noise=waves.reduce((v,[phase,f,a])=>v+Math.sin(f*x/w+phase)*a,0);
      const y=points[k]*(1-t)+points[k+1]*t+noise*(1-layer*.06);
      c.lineTo(x,h*y);
    }
    c.lineTo(w,h);c.fill();
  });
}
new ResizeObserver(draw).observe(canvas);

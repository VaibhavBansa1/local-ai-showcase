```html
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Floating Chinatown Island</title>
<style>
  html,body{margin:0;padding:0;overflow:hidden;background:#000;font-family:Arial,Helvetica,sans-serif;}
  #ui{position:fixed;top:16px;left:16px;z-index:10;display:flex;gap:8px;align-items:center;}
  #toggle{
    background:rgba(20,20,30,0.75);color:#ffd27a;border:1px solid #a86e2f;
    padding:10px 18px;font-size:16px;border-radius:8px;cursor:pointer;
    backdrop-filter:blur(4px);transition:background .2s;
  }
  #toggle:hover{background:rgba(60,40,20,0.85);}
  #hint{position:fixed;bottom:12px;left:16px;color:rgba(255,255,255,0.65);font-size:12px;z-index:10;
    background:rgba(0,0,0,0.3);padding:6px 10px;border-radius:6px;}
</style>
<script type="importmap">
{
  "imports": {
    "three": "https://unpkg.com/three@0.160.0/build/three.module.js",
    "three/addons/": "https://unpkg.com/three@0.160.0/examples/jsm/"
  }
}
</script>
</head>
<body>
<div id="ui"><button id="toggle">🌙 Night</button></div>
<div id="hint">Drag to rotate · Scroll to zoom · Right-drag to pan</div>
<script type="module">
import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';

/* ---------------- renderer / scene / camera ---------------- */
const renderer = new THREE.WebGLRenderer({antialias:true});
renderer.setSize(innerWidth, innerHeight);
renderer.setPixelRatio(Math.min(devicePixelRatio,2));
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.appendChild(renderer.domElement);

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x87ceeb);
scene.fog = new THREE.Fog(0x9fd8f0, 70, 260);

const camera = new THREE.PerspectiveCamera(55, innerWidth/innerHeight, 0.1, 600);
camera.position.set(34, 20, 40);

const controls = new OrbitControls(camera, renderer.domElement);
controls.target.set(0, 3, 0);
controls.enableDamping = true;
controls.dampingFactor = 0.06;
controls.minDistance = 14;
controls.maxDistance = 140;
controls.maxPolarAngle = Math.PI * 0.95;

/* ---------------- lights ---------------- */
const hemi = new THREE.HemisphereLight(0xbfe8ff, 0x6b5334, 0.9);
scene.add(hemi);
const amb = new THREE.AmbientLight(0xffffff, 0.3);
scene.add(amb);
const sun = new THREE.DirectionalLight(0xfff2d0, 1.6);
sun.position.set(40, 55, 25);
sun.castShadow = true;
sun.shadow.mapSize.set(2048,2048);
sun.shadow.camera.left=-35; sun.shadow.camera.right=35;
sun.shadow.camera.top=35; sun.shadow.camera.bottom=-35;
sun.shadow.camera.far=160;
scene.add(sun);
const gateLight = new THREE.PointLight(0xffaa44, 0, 30); gateLight.position.set(2,5,8); scene.add(gateLight);
const pagodaLight = new THREE.PointLight(0xff7733, 0, 35); pagodaLight.position.set(0.5,8,-5); scene.add(pagodaLight);

/* ---------------- helpers / materials ---------------- */
function hash(x,y,z){ const s=Math.sin(x*127.1+y*311.7+z*74.7)*43758.5453; return s-Math.floor(s); }
const std = (c,o={}) => new THREE.MeshStandardMaterial(Object.assign({color:c,roughness:0.85},o));

const grassMat  = std(0x59a54a);
const dirtMat   = std(0x7d6752,{flatShading:true});
const roadMat   = std(0x3c3c40,{roughness:1});
const redWood   = std(0x9e2b25,{roughness:0.6});
const goldMat   = std(0xd9a62e,{metalness:0.5,roughness:0.35});
const roofMat   = std(0x37465a,{flatShading:true,roughness:0.7});
const waterMat  = std(0x3fa9e0,{transparent:true,opacity:0.85,roughness:0.15,metalness:0.1});
const windowMat = new THREE.MeshStandardMaterial({color:0x1c2430,emissive:0xffcf7a,emissiveIntensity:0.08,roughness:0.4});
const lanternMat= new THREE.MeshStandardMaterial({color:0xd42a1e,emissive:0xff4400,emissiveIntensity:0.35,roughness:0.5});
const winGeo = new THREE.BoxGeometry(0.45,0.6,0.08);

/* ---------------- floating island ---------------- */
const island = new THREE.Group(); scene.add(island);

const top = new THREE.Mesh(new THREE.CylinderGeometry(14.5,14.2,3,48), grassMat);
top.receiveShadow = true; top.castShadow = true;
island.add(top);

// jagged rocky underside
const underGeo = new THREE.ConeGeometry(14.5,15,30,6);
underGeo.rotateX(Math.PI);
{
  const p = underGeo.attributes.position;
  for(let i=0;i<p.count;i++){
    let x=p.getX(i), y=p.getY(i), z=p.getZ(i);
    const f = THREE.MathUtils.clamp((7.5-y)/15,0,1);
    if(f>0.001){
      const h1=hash(x,y,z), h2=hash(z,y+7,x), h3=hash(x+3,y,z+5);
      const r=1+(h1-0.5)*0.55*f;
      p.setX(i, x*r + (h2-0.5)*1.2*f);
      p.setZ(i, z*r + (h3-0.5)*1.2*f);
      p.setY(i, y + (h2-0.5)*1.6*f);
    }
  }
  underGeo.computeVertexNormals();
}
const underside = new THREE.Mesh(underGeo, dirtMat);
underside.position.y = -8.9;
underside.castShadow = true; underside.receiveShadow = true;
island.add(underside);

// pond
const pond = new THREE.Mesh(new THREE.CircleGeometry(2.2,24), waterMat);
pond.rotation.x = -Math.PI/2; pond.position.set(-9.5,1.56,-6.5);
island.add(pond);

// street ring
const road = new THREE.Mesh(new THREE.RingGeometry(7,9,72), roadMat);
road.rotation.x = -Math.PI/2; road.position.y = 1.53; road.receiveShadow = true;
island.add(road);
const spur = new THREE.Mesh(new THREE.PlaneGeometry(2.6,5), roadMat);
spur.rotation.x=-Math.PI/2; spur.position.set(2,1.535,11.4); spur.receiveShadow=true;
island.add(spur);

/* ---------------- chinese roofs / buildings ---------------- */
function makeRoof(w,d,h,color=0x37465a){
  const g = new THREE.Group();
  const geo = new THREE.ConeGeometry(1,h,4,1);
  geo.rotateY(Math.PI/4);
  geo.scale(w*0.82,1,d*0.82);
  const m = new THREE.Mesh(geo, std(color,{flatShading:true,roughness:0.7}));
  m.castShadow = true; m.receiveShadow = true;
  g.add(m);
  const tipGeo = new THREE.ConeGeometry(Math.max(w,d)*0.05,h*0.55,6);
  const tipMat = std(color,{flatShading:true});
  [[1,1],[1,-1],[-1,1],[-1,-1]].forEach(([sx,sz])=>{
    const t=new THREE.Mesh(tipGeo,tipMat);
    t.position.set(sx*w*0.53, h*0.1, sz*d*0.53);
    t.rotation.z=-sx*0.7; t.rotation.x=sz*0.7;
    g.add(t);
  });
  const fin = new THREE.Mesh(new THREE.SphereGeometry(h*0.13,10,8), goldMat);
  fin.position.y = h*1.02; g.add(fin);
  return g;
}

const colGeo = new THREE.CylinderGeometry(0.13,0.13,1.8,10);
function makeBuilding(w,d,floors,wallColor){
  const g = new THREE.Group();
  let y = 0;
  for(let f=0; f<floors; f++){
    const fh=1.8, bw=w*(1-f*0.1), bd=d*(1-f*0.1);
    const base = new THREE.Mesh(new THREE.BoxGeometry(bw,fh,bd), std(wallColor));
    base.position.y = y+fh/2; base.castShadow=true; base.receiveShadow=true;
    g.add(base);
    for(let i=-1;i<=1;i++){
      const win = new THREE.Mesh(winGeo, windowMat);
      win.position.set(i*bw*0.28, y+fh*0.55, bd/2+0.05);
      g.add(win);
    }
    [[1,1],[1,-1],[-1,1],[-1,-1]].forEach(([sx,sz])=>{
      const c=new THREE.Mesh(colGeo,redWood);
      c.position.set(sx*bw/2,y+fh/2,sz*bd/2); c.castShadow=true;
      g.add(c);
    });
    const roof = makeRoof(bw*1.35, bd*1.35, 0.9);
    roof.position.y = y+fh;
    g.add(roof);
    y += fh + 0.45;
  }
  return g;
}

const bDefs = [
  [-5.0, 3.0, 0.6, 2, 3.2, 2.6, 0xd8cbb0],
  [-2.2, 5.9, -0.3, 2, 2.8, 2.4, 0xc9b8a0],
  [ 3.2, 5.6, 0.3, 2, 3.0, 2.5, 0xe0d2b8],
  [ 6.2, 1.2, 1.4, 1, 3.4, 2.6, 0xbfa08a],
  [-6.6,-3.2, 2.1, 2, 2.6, 2.2, 0xd0a890],
  [ 5.8,-3.8,-0.9, 1, 2.6, 2.2, 0xc8b8b8],
];
bDefs.forEach(([x,z,ry,w,d,floors,c])=>{
  const b = makeBuilding(w,d,floors,c);
  b.position.set(x,1.5,z);
  b.rotation.y = Math.atan2(-x,-z); // face the center
  island.add(b);
});

/* pagoda */
function makePagoda(){
  const g = new THREE.Group();
  const base = new THREE.Mesh(new THREE.CylinderGeometry(3.1,3.4,0.6,8), std(0x8a8a8a));
  base.position.y=0.3; base.castShadow=true; base.receiveShadow=true; g.add(base);
  let y=0.6;
  for(let i=0;i<5;i++){
    const w=4.0-i*0.55, bh=1.5;
    const body=new THREE.Mesh(new THREE.BoxGeometry(w,bh,w), redWood);
    body.position.y=y+bh/2; body.castShadow=true; body.receiveShadow=true; g.add(body);
    for(let s=0;s<4;s++){
      const win=new THREE.Mesh(winGeo,windowMat);
      const a=s*Math.PI/2;
      win.position.set(Math.sin(a)*(w/2+0.05), y+bh*0.55, Math.cos(a)*(w/2+0.05));
      win.rotation.y=a; g.add(win);
    }
    const roof=makeRoof(w*1.7,w*1.7,1.0,i%2?0x2f3e50:0x37465a);
    roof.position.y=y+bh; g.add(roof);
    // lanterns on eaves
    [[1,0.6],[-1,-0.6]].forEach(([sx,sz])=>{
      const l=makeLantern(0.8);
      l.position.set(sx*w*0.72, y+bh-0.15, sz*w*0.35);
      g.add(l);
    });
    y += bh+0.9;
  }
  const spireBase=new THREE.Mesh(new THREE.CylinderGeometry(0.28,0.34,0.8,8),goldMat);
  spireBase.position.y=y+0.4; g.add(spireBase);
  for(let i=0;i<3;i++){
    const s=new THREE.Mesh(new THREE.SphereGeometry(0.3-i*0.07,10,8),goldMat);
    s.position.y=y+1.0+i*0.45; g.add(s);
  }
  const tip=new THREE.Mesh(new THREE.ConeGeometry(0.12,0.7,8),goldMat);
  tip.position.y=y+2.1; g.add(tip);
  return g;
}

/* lanterns */
const lanterns=[];
function makeLantern(s=1){
  const g=new THREE.Group();
  const body=new THREE.Mesh(new THREE.SphereGeometry(0.34*s,12,10),lanternMat);
  body.scale.y=0.8; g.add(body);
  const capT=new THREE.Mesh(new THREE.CylinderGeometry(0.14*s,0.14*s,0.1*s,8),goldMat);
  capT.position.y=0.3*s; g.add(capT);
  const capB=capT.clone(); capB.position.y=-0.3*s; g.add(capB);
  const tassel=new THREE.Mesh(new THREE.BoxGeometry(0.05*s,0.3*s,0.05*s),goldMat);
  tassel.position.y=-0.48*s; g.add(tassel);
  g.userData.phase=Math.random()*Math.PI*2;
  lanterns.push(g);
  return g;
}

const pagoda = makePagoda();
pagoda.position.set(0.5,1.5,-5);
pagoda.rotation.y=0.3;
island.add(pagoda);

/* paifang gate */
function makePaifang(){
  const g=new THREE.Group();
  [-1.8,1.8].forEach(x=>{
    const p=new THREE.Mesh(new THREE.CylinderGeometry(0.3,0.34,4.6,12),redWood);
    p.position.set(x,2.3,0); p.castShadow=true; g.add(p);
    const foot=new THREE.Mesh(new THREE.CylinderGeometry(0.45,0.5,0.5,12),std(0x909090));
    foot.position.set(x,0.25,0); g.add(foot);
  });
  const beam1=new THREE.Mesh(new THREE.BoxGeometry(5.0,0.55,0.5),redWood);
  beam1.position.y=4.0; beam1.castShadow=true; g.add(beam1);
  const beam2=new THREE.Mesh(new THREE.BoxGeometry(4.4,0.38,0.44),redWood);
  beam2.position.y=3.35; g.add(beam2);
  const plaque=new THREE.Mesh(new THREE.BoxGeometry(1.4,0.75,0.14),goldMat);
  plaque.position.set(0,3.7,0.26); g.add(plaque);
  [-1.8,1.8].forEach(x=>{
    const r=makeRoof(1.9,1.0,0.6); r.position.set(x,4.32,0); g.add(r);
  });
  const topBlock=new THREE.Mesh(new THREE.BoxGeometry(1.8,0.9,0.5),redWood);
  topBlock.position.y=4.85; g.add(topBlock);
  const topRoof=makeRoof(2.6,1.4,0.85); topRoof.position.y=5.3; g.add(topRoof);
  [-2.15,2.15].forEach(x=>{
    const str=new THREE.Mesh(new THREE.CylinderGeometry(0.02,0.02,0.35,4),goldMat);
    str.position.set(x,3.7,0.2); g.add(str);
    const l=makeLantern(1.1); l.position.set(x,3.35,0.2); g.add(l);
  });
  return g;
}
const gate = makePaifang();
gate.position.set(2,1.5,8.4);
island.add(gate);

/* lantern posts along street */
[0.8, 2.3, 3.9, 5.4].forEach(a=>{
  const post=new THREE.Group();
  const pole=new THREE.Mesh(new THREE.CylinderGeometry(0.07,0.09,2.4,8),std(0x444448));
  pole.position.y=1.2; post.add(pole);
  const arm=new THREE.Mesh(new THREE.BoxGeometry(0.7,0.06,0.06),std(0x444448));
  arm.position.set(0.3,2.4,0); post.add(arm);
  const l=makeLantern(1); l.position.set(0.62,2.15,0); post.add(l);
  post.position.set(Math.cos(a)*6.7,1.5,Math.sin(a)*6.7);
  post.rotation.y=-a;
  island.add(post);
});

/* trees */
function makeTree(s=1){
  const g=new THREE.Group();
  const trunk=new THREE.Mesh(new THREE.CylinderGeometry(0.12*s,0.18*s,1*s,8),std(0x6b4a2f));
  trunk.position.y=0.5*s; trunk.castShadow=true; g.add(trunk);
  const leafMat=std(0x3f7d3a,{flatShading:true});
  [[0,1.3,0,0.8],[0.4,1.0,0.2,0.55],[-0.35,1.1,-0.15,0.6]].forEach(([x,y,z,r])=>{
    const s1=new THREE.Mesh(new THREE.IcosahedronGeometry(r*s,1),leafMat);
    s1.position.set(x*s,y*s,z*s); s1.castShadow=true; g.add(s1);
  });
  return g;
}
[[-11,2,1.3],[-9,-9,1.1],[8,-8,1.2],[11,-3,1.0],[-3,11,1.1],[10,5,0.9],[-12,-2,1.2],[4,-10,1.0]]
.forEach(([x,z,s])=>{ const t=makeTree(s); t.position.set(x,1.5,z); island.add(t); });

/* ---------------- waterfalls ---------------- */
const waterfalls=[];
function makeWaterfall(angle){
  const g=new THREE.Group();
  g.position.set(Math.cos(angle)*13.3,0,Math.sin(angle)*13.3);
  g.rotation.y=Math.PI/2-angle;
  const lip=new THREE.Mesh(new THREE.BoxGeometry(2.6,0.28,1.4),waterMat);
  lip.position.set(0,1.5,0.1); g.add(lip);
  const sheetMat=new THREE.MeshStandardMaterial({color:0x7ec8f2,transparent:true,opacity:0.55,roughness:0.2});
  const sheet=new THREE.Mesh(new THREE.BoxGeometry(2.2,15,0.35),sheetMat);
  sheet.position.set(0,-5.7,0.55); g.add(sheet);
  // spray particles
  const N=50;
  const pos=new Float32Array(N*3);
  const vel=new Float32Array(N);
  for(let i=0;i<N;i++){
    pos[i*3]=(Math.random()-0.5)*2.0;
    pos[i*3+1]=1.5-Math.random()*14.5;
    pos[i*3+2]=0.6+Math.random()*0.5;
    vel[i]=6+Math.random()*6;
  }
  const pGeo=new THREE.BufferGeometry();
  pGeo.setAttribute('position',new THREE.BufferAttribute(pos,3));
  const pMat=new THREE.PointsMaterial({color:0xbfe6ff,size:0.28,transparent:true,opacity:0.85,depthWrite:false});
  const pts=new THREE.Points(pGeo,pMat);
  g.add(pts);
  island.add(g);
  waterfalls.push({pos,vel,attr:pGeo.attributes.position,sheetMat,sheet});
}
[0.9, 2.6, 4.4].forEach(makeWaterfall);

/* ---------------- metro track & train ---------------- */
const trackGroup=new THREE.Group(); scene.add(trackGroup);
const deck=new THREE.Mesh(new THREE.BoxGeometry(30,0.4,2.2),std(0x707078));
deck.position.set(0,5.6,10); deck.castShadow=true; deck.receiveShadow=true; trackGroup.add(deck);
[-0.65,0.65].forEach(z=>{
  const rail=new THREE.Mesh(new THREE.BoxGeometry(30,0.14,0.14),std(0x333338,{metalness:0.6,roughness:0.3}));
  rail.position.set(0,5.9,10+z); trackGroup.add(rail);
});
for(let x=-12;x<=12;x+=4){
  const pylon=new THREE.Mesh(new THREE.CylinderGeometry(0.45,0.55,3.9,10),std(0x8a8a90));
  pylon.position.set(x,3.45,10); pylon.castShadow=true; trackGroup.add(pylon);
  const cross=new THREE.Mesh(new THREE.BoxGeometry(0.5,0.3,2.0),std(0x8a8a90));
  cross.position.set(x,5.35,10); trackGroup.add(cross);
}
const train=new THREE.Group(); scene.add(train);
function makeCar(isHead){
  const car=new THREE.Group();
  const body=new THREE.Mesh(new THREE.BoxGeometry(3.0,1.4,1.6),std(isHead?0xd42a1e:0xb8321a,{roughness:0.4}));
  body.castShadow=true; car.add(body);
  const stripe=new THREE.Mesh(new THREE.BoxGeometry(3.02,0.35,1.62),std(0xf5f0e0));
  stripe.position.y=0.25; car.add(stripe);
  const wins=new THREE.Mesh(new THREE.BoxGeometry(2.4,0.5,1.7),new THREE.MeshStandardMaterial({color:0x16202c,emissive:0x9fd4ff,emissiveIntensity:0.25,roughness:0.2}));
  wins.position.y=0.45; car.add(wins);
  const roof=new THREE.Mesh(new THREE.BoxGeometry(2.6,0.2,1.3),std(0x555558));
  roof.position.y=0.8; car.add(roof);
  if(isHead){
    [[-1.52,0.35],[1.52,0.35]].forEach(()=>{});
    const l1=new THREE.Mesh(new THREE.SphereGeometry(0.1,8,8),new THREE.MeshStandardMaterial({color:0xffffcc,emissive:0xffffaa,emissiveIntensity:1.2}));
    l1.position.set(1.55,-0.2,0.45); car.add(l1);
    const l2=l1.clone(); l2.position.z=-0.45; car.add(l2);
  }
  return car;
}
const cars3=[makeCar(true),makeCar(false),makeCar(true)];
cars3[0].position.x=3.1; cars3[1].position.x=0; cars3[2].position.x=-3.1;
cars3.forEach(c=>train.add(c));
train.position.set(0,6.75,10);

/* ---------------- street cars ---------------- */
const carPivots=[];
function makeStreetCar(color){
  const g=new THREE.Group();
  const body=new THREE.Mesh(new THREE.BoxGeometry(0.9,0.4,1.7),std(color,{roughness:0.35,metalness:0.15}));
  body.position.y=0.42; body.castShadow=true; g.add(body);
  const cab=new THREE.Mesh(new THREE.BoxGeometry(0.78,0.35,0.85),std(0x223040,{roughness:0.2}));
  cab.position.set(0,0.75,-0.1); g.add(cab);
  const wheelGeo=new THREE.CylinderGeometry(0.16,0.16,0.12,10);
  const wheelMat=std(0x1a1a1a);
  [[0.48,0.55],[0.48,-0.55],[-0.48,0.55],[-0.48,-0.55]].forEach(([x,z])=>{
    const w=new THREE.Mesh(wheelGeo,wheelMat);
    w.rotation.z=Math.PI/2; w.position.set(x,0.17,z); g.add(w);
  });
  return g;
}
const carColors=[0xd43c2a,0x2a6bd4,0xd4a52a,0x35a058,0xcacac2,0x7a4bd4];
for(let i=0;i<6;i++){
  const pivot=new THREE.Group();
  const c=makeStreetCar(carColors[i]);
  c.position.set(8+(i%2?0.9:-0.9),0,0);
  if(i%2) c.rotation.y=Math.PI;
  pivot.add(c);
  pivot.rotation.y=Math.random()*Math.PI*2;
  island.add(pivot);
  carPivots.push({pivot, speed:(i%2? 0.22:0.3)*(i%3?1:-1)*0.6, r:8+(i%2?0.9:-0.9)});
}

/* ---------------- floating rocks ---------------- */
const rocks=[];
function makeRock(s){
  const geo=new THREE.IcosahedronGeometry(s,1);
  const p=geo.attributes.position;
  for(let i=0;i<p.count;i++){
    const x=p.getX(i),y=p.getY(i),z=p.getZ(i);
    const h1=hash(x,y,z),h2=hash(z,x,y);
    const f=0.75+h1*0.5;
    p.setXYZ(i,x*f,y*f*0.8+(h2-0.5)*s*0.2,z*f);
  }
  geo.computeVertexNormals();
  const m=new THREE.Mesh(geo,dirtMat);
  m.castShadow=true;
  const g=new THREE.Group(); g.add(m);
  const cap=new THREE.Mesh(new THREE.CylinderGeometry(s*0.55,s*0.7,0.25,10),grassMat);
  cap.position.y=s*0.55; g.add(cap);
  return g;
}
for(let i=0;i<9;i++){
  const s=0.7+Math.random()*1.6;
  const r=makeRock(s);
  const a=Math.random()*Math.PI*2;
  const rad=19+Math.random()*11;
  const y=-3+Math.random()*10;
  r.position.set(Math.cos(a)*rad,y,Math.sin(a)*rad);
  scene.add(r);
  rocks.push({g:r, baseY:y, phase:Math.random()*Math.PI*2, amp:0.5+Math.random()*0.8, rot:(Math.random()-0.5)*0.2});
}

/* ---------------- clouds ---------------- */
const clouds=[];
const cloudMat=std(0xffffff,{roughness:1,flatShading:true});
for(let i=0;i<6;i++){
  const c=new THREE.Group();
  const n=3+Math.floor(Math.random()*3);
  for(let j=0;j<n;j++){
    const s=1+Math.random()*1.6;
    const m=new THREE.Mesh(new THREE.IcosahedronGeometry(s,1),cloudMat);
    m.position.set(j*1.6-n*0.7+Math.random(),Math.random()*0.5,Math.random()*1.2);
    m.scale.y=0.55;
    c.add(m);
  }
  const a=Math.random()*Math.PI*2, rad=22+Math.random()*20, y=12+Math.random()*14;
  c.position.set(Math.cos(a)*rad,y,Math.sin(a)*rad);
  scene.add(c);
  clouds.push({g:c,speed:0.02+Math.random()*0.03});
}

/* ---------------- stars (night) ---------------- */
{
  const N=900;
  const pos=new Float32Array(N*3);
  for(let i=0;i<N;i++){
    const v=new THREE.Vector3().randomDirection().multiplyScalar(180+Math.random()*60);
    if(v.y<10) v.y=Math.abs(v.y);
    pos[i*3]=v.x; pos[i*3+1]=v.y; pos[i*3+2]=v.z;
  }
  const g=new THREE.BufferGeometry();
  g.setAttribute('position',new THREE.BufferAttribute(pos,3));
  const stars=new THREE.Points(g,new THREE.PointsMaterial({color:0xffffff,size:1.4,sizeAttenuation:false,transparent:true,opacity:0.9}));
  stars.visible=false;
  scene.add(stars);
  window._stars=stars;
}

/* ---------------- day / night toggle ---------------- */
let night=false;
const btn=document.getElementById('toggle');
function applyMode(){
  if(night){
    scene.background.set(0x0b1030);
    scene.fog.color.set(0x0b1030);
    sun.intensity=0.18; sun.color.set(0x8899ff);
    hemi.intensity=0.18; amb.intensity=0.12;
    lanternMat.emissiveIntensity=2.4;
    windowMat.emissiveIntensity=1.6;
    gateLight.intensity=2.2; pagodaLight.intensity=2.5;
    _stars.visible=true;
    btn.textContent='☀️ Day';
  } else {
    scene.background.set(0x87ceeb);
    scene.fog.color.set(0x9fd8f0);
    sun.intensity=1.6; sun.color.set(0xfff2d0);
    hemi.intensity=0.9; amb.intensity=0.3;
    lanternMat.emissiveIntensity=0.35;
    windowMat.emissiveIntensity=0.08;
    gateLight.intensity=0; pagodaLight.intensity=0;
    _stars.visible=false;
    btn.textContent='🌙 Night';
  }
}
btn.addEventListener('click',()=>{ night=!night; applyMode(); });
applyMode();

/* ---------------- animation ---------------- */
const clock=new THREE.Clock();
let t=0;
function animate(){
  requestAnimationFrame(animate);
  const dt=Math.min(clock.getDelta(),0.05);
  t+=dt;

  // island gentle bob
  island.position.y=Math.sin(t*0.4)*0.25;

  // train
  train.position.x=12*Math.sin(t*0.22);

  // street cars
  carPivots.forEach(c=>{
    c.pivot.rotation.y+=c.speed*dt;
  });

  // floating rocks
  rocks.forEach(r=>{
    r.g.position.y=r.baseY+Math.sin(t*0.7+r.phase)*r.amp;
    r.g.rotation.y+=r.rot*dt;
  });

  // clouds
  clouds.forEach(c=>{
    const a=0;
    c.g.position.x+=Math.cos(t*0.05)*0.002;
    c.g.position.z+=Math.sin(t*0.05)*0.002;
  });

  // lanterns sway
  lanterns.forEach(l=>{
    l.rotation.z=Math.sin(t*1.6+l.userData.phase)*0.12;
  });

  // waterfalls
  waterfalls.forEach(w=>{
    const p=w.pos, v=w.vel;
    for(let i=0;i<v.length;i++){
      p[i*3+1]-=v[i]*dt*2.2;
      if(p[i*3+1]<-14){ p[i*3+1]=1.5; }
    }
    w.attr.needsUpdate=true;
    w.sheetMat.opacity=0.5+0.12*Math.sin(t*3+w.pos[0]);
  });

  controls.update();
  renderer.render(scene,camera);
}
animate();

addEventListener('resize',()=>{
  camera.aspect=innerWidth/innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(innerWidth,innerHeight);
});
</script>
</body>
</html>
```
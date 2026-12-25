```html
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>Floating Chinatown Island</title>
<style>
  html,body{margin:0;padding:0;overflow:hidden;background:#000}
  #ui{position:fixed;top:14px;left:14px;z-index:10;font-family:sans-serif}
  #toggle{padding:10px 16px;font-size:15px;border:none;border-radius:8px;cursor:pointer;
    background:#ffb347;color:#3a2200;box-shadow:0 2px 8px rgba(0,0,0,.4);font-weight:bold}
  #hint{margin-top:8px;color:#fff;font-size:12px;opacity:.85;text-shadow:0 1px 3px #000}
</style>
</head>
<body>
<div id="ui">
  <button id="toggle">🌙 Night</button>
  <div id="hint">drag to rotate &nbsp;•&nbsp; scroll to zoom</div>
</div>

<script src="https://unpkg.com/three@0.128.0/build/three.min.js"></script>
<script src="https://unpkg.com/three@0.128.0/examples/js/controls/OrbitControls.js"></script>
<script>
(function(){
"use strict";

// ---------- seeded random ----------
function mulberry32(a){return function(){a|=0;a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296}}
const rnd = mulberry32(20240613);

// ---------- renderer / scene / camera ----------
const renderer = new THREE.WebGLRenderer({antialias:true});
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.setPixelRatio(Math.min(window.devicePixelRatio,2));
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.appendChild(renderer.domElement);

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(55, innerWidth/innerHeight, 0.1, 500);
camera.position.set(30, 15, 30);

const controls = new THREE.OrbitControls(camera, renderer.domElement);
controls.target.set(0, 2, 0);
controls.enableDamping = true;
controls.dampingFactor = 0.06;
controls.minDistance = 12;
controls.maxDistance = 120;
controls.maxPolarAngle = Math.PI * 0.95;

// ---------- lights ----------
const hemi = new THREE.HemisphereLight(0xbfe3ff, 0x5a4632, 0.55);
scene.add(hemi);
const sun = new THREE.DirectionalLight(0xfff1d6, 1.1);
sun.position.set(35, 45, 20);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
sun.shadow.camera.left = -35; sun.shadow.camera.right = 35;
sun.shadow.camera.top = 35; sun.shadow.camera.bottom = -35;
sun.shadow.camera.far = 150;
scene.add(sun);
scene.fog = new THREE.Fog(0x87ceeb, 70, 260);

// ---------- shared materials ----------
const rockMat  = new THREE.MeshStandardMaterial({color:0x6e5844, flatShading:true, roughness:1});
const rockMat2 = new THREE.MeshStandardMaterial({color:0x7d6a55, flatShading:true, roughness:1});
const grassMat = new THREE.MeshStandardMaterial({color:0x6aa84f, roughness:1});
const roadMat  = new THREE.MeshStandardMaterial({color:0x3d3d44, roughness:1});
const wallMat  = new THREE.MeshStandardMaterial({color:0xe8d8b0, roughness:0.9});
const redMat   = new THREE.MeshStandardMaterial({color:0xb0272e, roughness:0.7});
const darkRed  = new THREE.MeshStandardMaterial({color:0x7a1f24, roughness:0.7});
const roofMat  = new THREE.MeshStandardMaterial({color:0x2e6e6a, roughness:0.6}); // teal tiles
const goldMat  = new THREE.MeshStandardMaterial({color:0xd4af37, metalness:0.6, roughness:0.35});
const lanternMat = new THREE.MeshStandardMaterial({color:0xff3b2f, emissive:0xff2200, emissiveIntensity:0.35, roughness:0.5});
const windowMat  = new THREE.MeshStandardMaterial({color:0x88aacc, emissive:0xffcc55, emissiveIntensity:0.0, roughness:0.4});
const trunkMat = new THREE.MeshStandardMaterial({color:0x5c4028, roughness:1});
const leafMat  = new THREE.MeshStandardMaterial({color:0x2f6b33, flatShading:true, roughness:1});
const metalMat = new THREE.MeshStandardMaterial({color:0x9aa0a8, metalness:0.7, roughness:0.4});

// ---------- floating island ----------
const island = new THREE.Group();
scene.add(island);

// grassy top
const topGeo = new THREE.CylinderGeometry(13.6, 13.2, 1.4, 28);
const top = new THREE.Mesh(topGeo, grassMat);
top.position.y = -0.7;
top.receiveShadow = true;
island.add(top);

// jagged rocky underside
(function(){
  const g = new THREE.ConeGeometry(13.3, 15, 26, 7);
  g.rotateX(Math.PI);            // tip pointing down
  g.translate(0, -7.5, 0);       // rim at y=0, tip at y=-15
  const pos = g.attributes.position;
  for(let i=0;i<pos.count;i++){
    const x=pos.getX(i), y=pos.getY(i), z=pos.getZ(i);
    if(y > -0.2) continue;                     // keep rim clean
    const ang = Math.atan2(z,x);
    const depth = Math.min(1, -y/15);
    const n = Math.sin(ang*5 + y*0.8)*0.6 + Math.sin(ang*11 - y*1.6)*0.4;
    const s = 1 + 0.16*n*depth;
    pos.setX(i, x*s);
    pos.setZ(i, z*s);
    pos.setY(i, y + Math.sin(ang*7)*0.4*depth);
  }
  g.computeVertexNormals();
  const rock = new THREE.Mesh(g, rockMat);
  rock.castShadow = rock.receiveShadow = true;
  island.add(rock);
  // a few dangling spikes
  for(let k=0;k<7;k++){
    const a = rnd()*Math.PI*2, r = 4+rnd()*7;
    const spike = new THREE.Mesh(new THREE.ConeGeometry(0.7+rnd()*0.9, 3+rnd()*4, 6), rockMat2);
    spike.rotation.x = Math.PI;
    spike.position.set(Math.cos(a)*r, -14+rnd()*4, Math.sin(a)*r);
    island.add(spike);
  }
})();

// ---------- street ----------
const road = new THREE.Mesh(new THREE.BoxGeometry(25, 0.12, 3.2), roadMat);
road.position.y = 0.06;
road.receiveShadow = true;
island.add(road);
for(let x=-11; x<=11; x+=2.4){
  const dash = new THREE.Mesh(new THREE.BoxGeometry(1, 0.13, 0.14),
    new THREE.MeshStandardMaterial({color:0xd8d8b0}));
  dash.position.set(x, 0.07, 0);
  island.add(dash);
}

// ---------- curved tiered roofs (primitive cone with vertex shaping) ----------
function makeRoof(w, d, h, mat){
  const g = new THREE.ConeGeometry(1, h, 4, 2);
  g.rotateY(Math.PI/4);
  const pos = g.attributes.position;
  for(let i=0;i<pos.count;i++){
    const y = pos.getY(i);
    if(Math.abs(y - h*0.5) < 1e-4){        // apex
      continue;
    } else if(Math.abs(y) < 1e-4){         // middle ring -> pull down for concave slope
      pos.setY(i, -0.16*h);
    } else {                               // base ring -> lift eaves
      pos.setY(i, -0.5*h + 0.26*h);
    }
  }
  g.scale((w/2)/Math.SQRT1_2, 1, (d/2)/Math.SQRT1_2);
  g.computeVertexNormals();
  const m = new THREE.Mesh(g, mat || roofMat);
  m.castShadow = true;
  return m;
}

// ---------- buildings ----------
function makeBuilding(w, d, h, tiers){
  const g = new THREE.Group();
  const wall = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), wallMat);
  wall.position.y = h/2;
  wall.castShadow = wall.receiveShadow = true;
  g.add(wall);
  // base trim
  const trim = new THREE.Mesh(new THREE.BoxGeometry(w+0.3, 0.4, d+0.3), darkRed);
  trim.position.y = 0.2;
  g.add(trim);
  // windows
  const cols = Math.max(2, Math.round(w/1.4));
  for(let c=0;c<cols;c++){
    const win = new THREE.Mesh(new THREE.BoxGeometry(0.55, 0.7, 0.06), windowMat);
    win.position.set(-w/2 + (c+0.5)*w/cols, h*0.55, d/2 + 0.03);
    g.add(win);
    const win2 = win.clone();
    win2.position.z = -d/2 - 0.03;
    g.add(win2);
  }
  // tiered roofs
  let ry = h;
  let rw = w + 1.4, rd = d + 1.4;
  for(let t=0;t<tiers;t++){
    const rh = 1.1;
    const roof = makeRoof(rw, rd, rh);
    roof.position.y = ry + rh*0.3;
    g.add(roof);
    if(t < tiers-1){
      const up = new THREE.Mesh(new THREE.BoxGeometry(rw*0.55, rh*0.9, rd*0.55), wallMat);
      up.position.y = ry + rh*0.75;
      up.castShadow = true;
      g.add(up);
      ry += rh*0.9;
      rw *= 0.62; rd *= 0.62;
    }
  }
  // gold finial
  const fin = new THREE.Mesh(new THREE.SphereGeometry(0.22, 8, 8), goldMat);
  fin.position.y = ry + 0.6;
  g.add(fin);
  return g;
}

const b1 = makeBuilding(4.5, 3.5, 3.2, 1); b1.position.set(3, 0, -6); b1.rotation.y = 0.25; island.add(b1);
const b2 = makeBuilding(3.6, 3.2, 2.6, 2); b2.position.set(7.5, 0, 5); b2.rotation.y = -0.5; island.add(b2);
const b3 = makeBuilding(4.0, 3.0, 2.9, 1); b3.position.set(-1.5, 0, 6.2); b3.rotation.y = 0.1; island.add(b3);
const b4 = makeBuilding(3.2, 3.2, 2.3, 1); b4.position.set(-9, 0, 5.5); b4.rotation.y = 0.7; island.add(b4);

// ---------- tall pagoda ----------
(function(){
  const p = new THREE.Group();
  p.position.set(-5.5, 0, -6.5);
  const base = new THREE.Mesh(new THREE.CylinderGeometry(2.4, 2.8, 0.6, 8), rockMat2);
  base.position.y = 0.3;
  p.add(base);
  let y = 0.6;
  for(let i=0;i<5;i++){
    const s = 1 - i*0.13;
    const body = new THREE.Mesh(new THREE.CylinderGeometry(1.5*s, 1.6*s, 1.7, 8), redMat);
    body.position.y = y + 0.85;
    body.castShadow = true;
    p.add(body);
    const balcony = new THREE.Mesh(new THREE.CylinderGeometry(1.9*s, 1.9*s, 0.15, 8), darkRed);
    balcony.position.y = y + 0.25;
    p.add(balcony);
    const roof = makeRoof(4.6*s, 4.6*s, 0.95, darkRed);
    roof.position.y = y + 1.7 + 0.28;
    p.add(roof);
    y += 2.15;
  }
  const spire = new THREE.Mesh(new THREE.ConeGeometry(0.16, 1.4, 6), goldMat);
  spire.position.y = y + 0.6;
  p.add(spire);
  const orb = new THREE.Mesh(new THREE.SphereGeometry(0.3, 10, 10), goldMat);
  orb.position.y = y - 0.1;
  p.add(orb);
  island.add(p);
})();

// ---------- paifang gate ----------
(function(){
  const g = new THREE.Group();
  g.position.set(9.5, 0, 0);
  for(const z of [-2.5, 2.5]){
    const pillar = new THREE.Mesh(new THREE.CylinderGeometry(0.28, 0.34, 5.6, 10), redMat);
    pillar.position.set(0, 2.8, z);
    pillar.castShadow = true;
    g.add(pillar);
    const foot = new THREE.Mesh(new THREE.CylinderGeometry(0.55, 0.65, 0.5, 10), rockMat2);
    foot.position.set(0, 0.25, z);
    g.add(foot);
  }
  const beam1 = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.45, 6.6), redMat);
  beam1.position.y = 4.9; beam1.castShadow = true; g.add(beam1);
  const beam2 = new THREE.Mesh(new THREE.BoxGeometry(0.35, 0.35, 5.9), darkRed);
  beam2.position.y = 4.15; g.add(beam2);
  const plaque = new THREE.Mesh(new THREE.BoxGeometry(0.22, 0.85, 2.1), goldMat);
  plaque.position.y = 4.55; g.add(plaque);
  const roofMain = makeRoof(7.2, 1.7, 0.85, darkRed);
  roofMain.position.y = 5.45; g.add(roofMain);
  // center upper roof
  const cap = new THREE.Mesh(new THREE.BoxGeometry(0.4, 0.9, 1.4), redMat);
  cap.position.y = 6.1; g.add(cap);
  const roofTop = makeRoof(2.9, 2.1, 0.8, darkRed);
  roofTop.position.y = 6.75; g.add(roofTop);
  island.add(g);
})();

// ---------- lanterns ----------
function makeLantern(){
  const g = new THREE.Group();
  const str = new THREE.Mesh(new THREE.CylinderGeometry(0.02, 0.02, 0.5, 4), darkRed);
  str.position.y = 0.45; g.add(str);
  const body = new THREE.Mesh(new THREE.SphereGeometry(0.34, 12, 10), lanternMat);
  body.scale.y = 0.8; g.add(body);
  const capT = new THREE.Mesh(new THREE.CylinderGeometry(0.13, 0.17, 0.1, 8), goldMat);
  capT.position.y = 0.28; g.add(capT);
  const capB = new THREE.Mesh(new THREE.CylinderGeometry(0.17, 0.13, 0.1, 8), goldMat);
  capB.position.y = -0.28; g.add(capB);
  const tassel = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, 0.28, 4),
    new THREE.MeshStandardMaterial({color:0xffcf4d}));
  tassel.position.y = -0.47; g.add(tassel);
  return g;
}
const nightLights = [];
// lantern poles along the street
for(const x of [-11.5, -5, 2, 8.5]){
  for(const z of [-2.3, 2.3]){
    const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.12, 3.4, 8), darkRed);
    pole.position.set(x, 1.7, z);
    pole.castShadow = true;
    island.add(pole);
    const arm = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.08, 0.9), darkRed);
    arm.position.set(x, 3.3, z + (z>0?-0.45:0.45));
    island.add(arm);
    const l = makeLantern();
    l.position.set(x, 2.95, z + (z>0?-0.85:0.85));
    island.add(l);
  }
}
// lanterns hanging from the gate
for(const z of [-1.2, 1.2]){
  const l = makeLantern();
  l.position.set(9.5, 3.7, z);
  island.add(l);
}
// lanterns on pagoda tiers
for(let i=0;i<3;i++){
  const a = i*Math.PI*2/3 + 0.5;
  const l = makeLantern();
  l.scale.setScalar(0.7);
  l.position.set(-5.5 + Math.cos(a)*2.1, 2.3 + i*2.1, -6.5 + Math.sin(a)*2.1);
  island.add(l);
}
// a few point lights that turn on at night
for(const pos of [[-11.5,3,0],[2,3,0],[9.5,4,0],[-5.5,6,-6.5]]){
  const pl = new THREE.PointLight(0xff6633, 0, 13);
  pl.position.set(pos[0], pos[1], pos[2]);
  scene.add(pl); // world coords ~ island coords (island at origin)
  nightLights.push(pl);
}

// ---------- trees ----------
for(const t of [[-12,-3],[12,-4],[1,-9],[10,7],[-7,9],[6,-10]]){
  const g = new THREE.Group();
  const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.24, 1.1, 6), trunkMat);
  trunk.position.y = 0.55; trunk.castShadow = true; g.add(trunk);
  const c1 = new THREE.Mesh(new THREE.ConeGeometry(0.9, 1.3, 7), leafMat);
  c1.position.y = 1.6; c1.castShadow = true; g.add(c1);
  const c2 = new THREE.Mesh(new THREE.ConeGeometry(0.65, 1.0, 7), leafMat);
  c2.position.y = 2.3; c2.castShadow = true; g.add(c2);
  g.position.set(t[0], 0, t[1]);
  island.add(g);
}

// ---------- waterfalls ----------
const falls = [];
(function(){
  const fallAngles = [0.7, 2.6, 4.5];
  const COUNT = 140;
  for(const a of fallAngles){
    const x0 = Math.cos(a)*12.9, z0 = Math.sin(a)*12.9;
    // little pool on the rim
    const pool = new THREE.Mesh(new THREE.CylinderGeometry(1.1, 1.2, 0.2, 12),
      new THREE.MeshStandardMaterial({color:0x3aa7d9, roughness:0.2, metalness:0.1}));
    pool.position.set(x0*0.97, 0.02, z0*0.97);
    island.add(pool);

    const positions = new Float32Array(COUNT*3);
    const data = [];
    for(let i=0;i<COUNT;i++){
      const d = {
        ox:(rnd()-0.5)*1.4,
        oz:(rnd()-0.5)*1.4,
        y: -rnd()*18,
        speed: 6 + rnd()*6,
        drift: 0.6 + rnd()*0.8
      };
      data.push(d);
      positions[i*3]   = x0 + d.ox;
      positions[i*3+1] = d.y;
      positions[i*3+2] = z0 + d.oz;
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    const mat = new THREE.PointsMaterial({color:0x8fdcff, size:0.38, transparent:true, opacity:0.85, depthWrite:false});
    const pts = new THREE.Points(geo, mat);
    scene.add(pts);
    falls.push({data, geo, x0, z0, a});
  }
})();

// ---------- elevated metro ----------
const TRACK_Y = 7.2, TRACK_R = 11;
(function(){
  // deck
  const deck = new THREE.Mesh(new THREE.RingGeometry(TRACK_R-1.1, TRACK_R+1.1, 64),
    new THREE.MeshStandardMaterial({color:0x8a8f96, side:THREE.DoubleSide, roughness:0.8}));
  deck.rotation.x = -Math.PI/2;
  deck.position.y = TRACK_Y;
  deck.receiveShadow = true;
  island.add(deck);
  // rails
  for(const r of [TRACK_R-0.55, TRACK_R+0.55]){
    const rail = new THREE.Mesh(new THREE.TorusGeometry(r, 0.07, 6, 72), metalMat);
    rail.rotation.x = Math.PI/2;
    rail.position.y = TRACK_Y + 0.12;
    island.add(rail);
  }
  // pillars
  for(let k=0;k<10;k++){
    const a = k*Math.PI*2/10;
    const p = new THREE.Mesh(new THREE.CylinderGeometry(0.32, 0.42, TRACK_Y, 8),
      new THREE.MeshStandardMaterial({color:0x9aa3ad, roughness:0.7}));
    p.position.set(Math.cos(a)*TRACK_R, TRACK_Y/2, Math.sin(a)*TRACK_R);
    p.castShadow = true;
    island.add(p);
    const cap = new THREE.Mesh(new THREE.BoxGeometry(2.6, 0.25, 0.8), metalMat);
    cap.position.set(Math.cos(a)*TRACK_R, TRACK_Y-0.15, Math.sin(a)*TRACK_R);
    cap.rotation.y = -a;
    island.add(cap);
  }
})();
// train
const trainCars = [];
(function(){
  const carMat = new THREE.MeshStandardMaterial({color:0xe23b3b, metalness:0.3, roughness:0.4});
  for(let i=0;i<3;i++){
    const g = new THREE.Group();
    const body = new THREE.Mesh(new THREE.BoxGeometry(1.3, 1.15, 2.5), carMat);
    body.position.y = 0.75;
    body.castShadow = true;
    g.add(body);
    const roof = new THREE.Mesh(new THREE.BoxGeometry(1.0, 0.25, 2.3),
      new THREE.MeshStandardMaterial({color:0xdadde0, roughness:0.5}));
    roof.position.y = 1.42;
    g.add(roof);
    const stripe = new THREE.Mesh(new THREE.BoxGeometry(1.34, 0.18, 2.5), goldMat);
    stripe.position.y = 1.1;
    g.add(stripe);
    // windows
    for(const s of [-1,1]){
      const win = new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.4, 1.9), windowMat);
      win.position.set(s*0.67, 0.95, 0);
      g.add(win);
    }
    if(i===0){ // headlight
      const hl = new THREE.Mesh(new THREE.SphereGeometry(0.12, 8, 8),
        new THREE.MeshStandardMaterial({color:0xffffcc, emissive:0xffffaa, emissiveIntensity:0.6}));
      hl.position.set(0, 0.55, 1.3);
      g.add(hl);
    }
    island.add(g);
    trainCars.push(g);
  }
})();
let trainTheta = 0;

// ---------- cars on the street ----------
const cars = [];
(function(){
  const colors = [0x3b6fe2, 0xe2b53b, 0x35c46a, 0xd6dbe0];
  for(let i=0;i<4;i++){
    const g = new THREE.Group();
    const dir = i%2===0 ? 1 : -1;
    const body = new THREE.Mesh(new THREE.BoxGeometry(1.5, 0.4, 0.8),
      new THREE.MeshStandardMaterial({color:colors[i], metalness:0.4, roughness:0.4}));
    body.position.y = 0.32; body.castShadow = true; g.add(body);
    const cabin = new THREE.Mesh(new THREE.BoxGeometry(0.85, 0.35, 0.72),
      new THREE.MeshStandardMaterial({color:0x223344, roughness:0.2}));
    cabin.position.set(-0.1*dir, 0.62, 0); g.add(cabin);
    for(const wx of [-0.5, 0.5]) for(const wz of [-0.42, 0.42]){
      const wheel = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.16, 0.1, 8),
        new THREE.MeshStandardMaterial({color:0x111111}));
      wheel.rotation.x = Math.PI/2;
      wheel.position.set(wx, 0.16, wz);
      g.add(wheel);
    }
    g.position.set(-12 + i*7, 0.12, dir>0 ? 0.8 : -0.8);
    g.rotation.y = dir>0 ? 0 : Math.PI;
    island.add(g);
    cars.push({g, dir, speed: 2.2 + rnd()*1.6});
  }
})();

// ---------- floating rocks ----------
const floatRocks = [];
(function(){
  for(let i=0;i<10;i++){
    const r = 0.5 + rnd()*1.4;
    const g = new THREE.DodecahedronGeometry(r, 0);
    const pos = g.attributes.position;
    for(let v=0;v<pos.count;v++){
      pos.setX(v, pos.getX(v)*(0.85+rnd()*0.3));
      pos.setY(v, pos.getY(v)*(0.8+rnd()*0.4));
      pos.setZ(v, pos.getZ(v)*(0.85+rnd()*0.3));
    }
    g.computeVertexNormals();
    const m = new THREE.Mesh(g, rnd()>0.5?rockMat:rockMat2);
    m.castShadow = true;
    const rock = {
      mesh:m,
      baseA: rnd()*Math.PI*2,
      radius: 17 + rnd()*9,
      baseY: -6 + rnd()*12,
      bobSpd: 0.4 + rnd()*0.7,
      bobAmp: 0.5 + rnd()*0.9,
      orbitSpd: 0.02 + rnd()*0.05,
      spin: (rnd()-0.5)*0.6
    };
    scene.add(m);
    floatRocks.push(rock);
  }
})();

// ---------- stars (night only) ----------
const stars = (function(){
  const n = 500, p = new Float32Array(n*3);
  for(let i=0;i<n;i++){
    const a = rnd()*Math.PI*2, b = Math.acos(rnd()*2-1), R = 160;
    p[i*3]   = R*Math.sin(b)*Math.cos(a);
    p[i*3+1] = Math.abs(R*Math.cos(b))*0.9 - 20;
    p[i*3+2] = R*Math.sin(b)*Math.sin(a);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(p, 3));
  const pts = new THREE.Points(g, new THREE.PointsMaterial({color:0xffffff, size:0.9, sizeAttenuation:false}));
  pts.visible = false;
  scene.add(pts);
  return pts;
})();

// ---------- day / night ----------
let isNight = false;
const dayBg = new THREE.Color(0x87ceeb), nightBg = new THREE.Color(0x080c22);
function applyDayNight(){
  const bg = isNight ? nightBg : dayBg;
  scene.background = bg;
  scene.fog.color.copy(bg);
  sun.intensity = isNight ? 0.18 : 1.1;
  sun.color.set(isNight ? 0x8899ff : 0xfff1d6);
  hemi.intensity = isNight ? 0.14 : 0.55;
  hemi.color.set(isNight ? 0x223355 : 0xbfe3ff);
  lanternMat.emissiveIntensity = isNight ? 1.8 : 0.35;
  windowMat.emissiveIntensity = isNight ? 1.1 : 0.0;
  nightLights.forEach(l => l.intensity = isNight ? 1.4 : 0);
  stars.visible = isNight;
  document.getElementById('toggle').textContent = isNight ? '☀️ Day' : '🌙 Night';
}
document.getElementById('toggle').addEventListener('click', () => {
  isNight = !isNight;
  applyDayNight();
});
applyDayNight();

// ---------- animation ----------
const clock = new THREE.Clock();
function animate(){
  requestAnimationFrame(animate);
  const dt = Math.min(clock.getDelta(), 0.05);
  const t = clock.elapsedTime;

  // island gentle bob
  island.position.y = Math.sin(t*0.4)*0.25;
  island.rotation.z = Math.sin(t*0.23)*0.004;

  // waterfalls
  for(const f of falls){
    const pos = f.geo.attributes.position;
    for(let i=0;i<f.data.length;i++){
      const d = f.data[i];
      d.y -= d.speed*dt;
      if(d.y < -19){ d.y = -0.2 - rnd()*0.8; }
      const spread = 1 + (-d.y)*0.03*d.drift;
      pos.setXYZ(i,
        f.x0 + d.ox*spread + Math.sin(t*2+i)*0.05,
        d.y + island.position.y,
        f.z0 + d.oz*spread + Math.cos(t*2+i)*0.05);
    }
    pos.needsUpdate = true;
  }

  // train
  trainTheta += dt*0.28;
  for(let i=0;i<trainCars.length;i++){
    const a = trainTheta - i*0.155;
    trainCars[i].position.set(Math.cos(a)*TRACK_R, TRACK_Y + 0.15, Math.sin(a)*TRACK_R);
    trainCars[i].rotation.y = -a;
  }

  // cars
  for(const c of cars){
    c.g.position.x += c.dir * c.speed * dt;
    if(c.g.position.x > 12.5) c.g.position.x = -12.5;
    if(c.g.position.x < -12.5) c.g.position.x = 12.5;
  }

  // floating rocks
  for(const r of floatRocks){
    r.baseA += r.orbitSpd*dt;
    r.mesh.position.set(
      Math.cos(r.baseA)*r.radius,
      r.baseY + Math.sin(t*r.bobSpd)*r.bobAmp,
      Math.sin(r.baseA)*r.radius);
    r.mesh.rotation.y += r.spin*dt;
    r.mesh.rotation.x += r.spin*0.6*dt;
  }

  controls.update();
  renderer.render(scene, camera);
}
animate();

window.addEventListener('resize', () => {
  camera.aspect = innerWidth/innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(innerWidth, innerHeight);
});
})();
</script>
</body>
</html>
```

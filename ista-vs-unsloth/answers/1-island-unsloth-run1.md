```html
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>Floating Chinatown Island</title>
<style>
  body { margin:0; overflow:hidden; background:#000; }
  #toggle {
    position:absolute; top:16px; left:16px; z-index:10;
    padding:10px 18px; font-size:16px; cursor:pointer;
    border:2px solid #d4af37; border-radius:10px;
    background:rgba(20,20,40,0.75); color:#ffe9b0;
    font-family:sans-serif;
  }
  #toggle:hover { background:rgba(60,40,20,0.85); }
</style>
</head>
<body>
<button id="toggle">🌙 Night</button>
<script src="https://cdn.jsdelivr.net/npm/three@0.128.0/build/three.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/three@0.128.0/examples/js/controls/OrbitControls.js"></script>
<script>
// ---------- basics ----------
const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(55, innerWidth/innerHeight, 0.1, 600);
camera.position.set(46, 26, 46);

const renderer = new THREE.WebGLRenderer({ antialias:true });
renderer.setSize(innerWidth, innerHeight);
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.appendChild(renderer.domElement);

const controls = new THREE.OrbitControls(camera, renderer.domElement);
controls.enableDamping = true;
controls.dampingFactor = 0.06;
controls.target.set(0, 4, 0);
controls.minDistance = 15;
controls.maxDistance = 160;
controls.maxPolarAngle = Math.PI * 0.92;

// ---------- lights ----------
const hemi = new THREE.HemisphereLight(0xbfe3ff, 0x8a7a5a, 0.8);
scene.add(hemi);
const sun = new THREE.DirectionalLight(0xfff2dd, 1.1);
sun.position.set(55, 85, 35);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
sun.shadow.camera.left = -45; sun.shadow.camera.right = 45;
sun.shadow.camera.top = 45; sun.shadow.camera.bottom = -45;
sun.shadow.camera.near = 1; sun.shadow.camera.far = 220;
scene.add(sun);

// ---------- shared materials ----------
const lanternMat = new THREE.MeshPhongMaterial({ color:0xdd2211, emissive:0xff3311, emissiveIntensity:0.25 });
const windowMat  = new THREE.MeshPhongMaterial({ color:0x2b2b33, emissive:0xffcc66, emissiveIntensity:0.05 });
const waterMat   = new THREE.MeshPhongMaterial({ color:0x66c7ff, emissive:0x1a6f9e, emissiveIntensity:0.25, transparent:true, opacity:0.5, side:THREE.DoubleSide });

// ---------- stars ----------
const starGeo = new THREE.BufferGeometry();
const starPos = [];
for (let i=0;i<800;i++){
  const v = new THREE.Vector3().randomDirection().multiplyScalar(180 + Math.random()*80);
  starPos.push(v.x, Math.abs(v.y)*0.9 + 5, v.z);
}
starGeo.setAttribute('position', new THREE.Float32BufferAttribute(starPos, 3));
const stars = new THREE.Points(starGeo, new THREE.PointsMaterial({ color:0xffffff, size:0.9, transparent:true, opacity:0.9 }));
stars.visible = false;
scene.add(stars);

// ---------- island ----------
const island = new THREE.Group();
scene.add(island);

const grassMat = new THREE.MeshPhongMaterial({ color:0x6aa84f, flatShading:true });
const rockMat  = new THREE.MeshPhongMaterial({ color:0x7a6a58, flatShading:true });
const darkRockMat = new THREE.MeshPhongMaterial({ color:0x5d5346, flatShading:true });

const top = new THREE.Mesh(new THREE.CylinderGeometry(20, 19, 3, 40), grassMat);
top.position.y = -1.5;
top.receiveShadow = true;
island.add(top);

// jagged rocky underside
const coneGeo = new THREE.ConeGeometry(19, 17, 26, 7);
const p = coneGeo.attributes.position;
for (let i=0;i<p.count;i++){
  const x=p.getX(i), y=p.getY(i), z=p.getZ(i);
  const d = Math.hypot(x,z);
  if (d > 0.6){
    p.setX(i, x*(1+(Math.random()-0.5)*0.38));
    p.setZ(i, z*(1+(Math.random()-0.5)*0.38));
    p.setY(i, y+(Math.random()-0.5)*1.4);
  }
}
coneGeo.computeVertexNormals();
const under = new THREE.Mesh(coneGeo, darkRockMat);
under.rotation.x = Math.PI;
under.position.y = -11.3;
island.add(under);

// side boulders on the underside
for (let i=0;i<10;i++){
  const a = Math.random()*Math.PI*2;
  const r = 14 + Math.random()*5;
  const b = new THREE.Mesh(new THREE.DodecahedronGeometry(1.4 + Math.random()*1.8, 0), rockMat);
  b.position.set(Math.cos(a)*r, -3 - Math.random()*8, Math.sin(a)*r);
  b.rotation.set(Math.random()*3, Math.random()*3, Math.random()*3);
  island.add(b);
}

// ring road
const road = new THREE.Mesh(new THREE.RingGeometry(13, 17, 60),
  new THREE.MeshPhongMaterial({ color:0x3a3a40 }));
road.rotation.x = -Math.PI/2;
road.position.y = 0.03;
road.receiveShadow = true;
island.add(road);

// path from gate
const path = new THREE.Mesh(new THREE.PlaneGeometry(3, 6),
  new THREE.MeshPhongMaterial({ color:0x4a4a52 }));
path.rotation.x = -Math.PI/2;
path.position.set(0, 0.04, 11.5);
island.add(path);

// ---------- helpers ----------
function curvedRoof(baseR, h, color, square){
  const pts = [];
  const N = 10;
  for (let i=0;i<=N;i++){
    const tt = i/N;
    const r = Math.max(baseR*tt, 0.001);
    let y = h*Math.pow(1-tt, 2);
    if (tt > 0.75) y += (tt-0.75)*h*0.55; // upturned eave
    pts.push(new THREE.Vector2(r, y));
  }
  const g = new THREE.LatheGeometry(pts, square ? 4 : 16);
  if (square) g.rotateY(Math.PI/4);
  const m = new THREE.Mesh(g, new THREE.MeshPhongMaterial({ color, flatShading:!!square, side:THREE.DoubleSide }));
  m.castShadow = true;
  return m;
}

function lantern(x,y,z,r){
  r = r || 0.38;
  const g = new THREE.Group();
  const s = new THREE.Mesh(new THREE.SphereGeometry(r, 12, 10), lanternMat);
  s.scale.y = 1.15;
  const cap = new THREE.Mesh(new THREE.CylinderGeometry(r*0.5, r*0.5, 0.12, 8),
    new THREE.MeshPhongMaterial({ color:0xd4af37 }));
  cap.position.y = r*1.15;
  const tas = new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.04, 0.3, 6),
    new THREE.MeshPhongMaterial({ color:0xd4af37 }));
  tas.position.y = -r*1.4;
  g.add(s, cap, tas);
  g.position.set(x,y,z);
  return g;
}

// ---------- buildings ----------
const buildingSpecs = [
  {a:130, r:10,   w:4,   d:3.5, h:4,   wall:0xe8d8b0},
  {a:160, r:11,   w:5,   d:4,   h:5.5, wall:0xd9c49a},
  {a:190, r:9.5,  w:4,   d:4,   h:4.5, wall:0xe8d8b0},
  {a:225, r:10.5, w:4.5, d:3.5, h:6,   wall:0xcdb48c},
  {a:255, r:9.5,  w:4,   d:3.5, h:4,   wall:0xe8d8b0},
  {a:300, r:10.5, w:5,   d:4,   h:5,   wall:0xd9c49a},
  {a:335, r:10,   w:3.5, d:3.5, h:3.5, wall:0xe0cba0},
];
buildingSpecs.forEach((sp, idx) => {
  const a = sp.a * Math.PI/180;
  const g = new THREE.Group();
  g.position.set(Math.cos(a)*sp.r, 0, Math.sin(a)*sp.r);

  const wall = new THREE.Mesh(new THREE.BoxGeometry(sp.w, sp.h, sp.d),
    new THREE.MeshPhongMaterial({ color:sp.wall }));
  wall.position.y = sp.h/2;
  wall.castShadow = true; wall.receiveShadow = true;
  g.add(wall);

  const roofColor = idx % 2 === 0 ? 0x9a2626 : 0x2f5d8a;
  const maxDim = Math.max(sp.w, sp.d);
  const roof = curvedRoof(maxDim*0.78, 1.6 + maxDim*0.12, roofColor, true);
  roof.position.y = sp.h;
  roof.scale.set(sp.w*0.78/maxDim, 1, sp.d*0.78/maxDim);
  g.add(roof);

  // small second tier roof on taller buildings
  if (sp.h > 4.8){
    const roof2 = curvedRoof(sp.w*0.45, 1.0, roofColor, true);
    roof2.position.y = sp.h + 1.4 + maxDim*0.06;
    g.add(roof2);
  }

  // windows (face island center)
  for (let sgn of [-1, 1]){
    const win = new THREE.Mesh(new THREE.BoxGeometry(0.55, 0.65, 0.12), windowMat);
    win.position.set(sgn*sp.w*0.22, sp.h*0.6, sp.d/2 + 0.05);
    g.add(win);
  }
  // door
  const door = new THREE.Mesh(new THREE.BoxGeometry(0.9, 1.4, 0.12),
    new THREE.MeshPhongMaterial({ color:0x6b3020 }));
  door.position.set(0, 0.7, -sp.d/2 - 0.05);
  g.add(door);
  // lanterns hanging at eave corners facing center
  g.add(lantern(-sp.w*0.55, sp.h - 0.3, -sp.d*0.55, 0.3));
  g.add(lantern( sp.w*0.55, sp.h - 0.3, -sp.d*0.55, 0.3));

  g.lookAt(0, 0, 0);
  island.add(g);
});

// ---------- pagoda ----------
const pagoda = new THREE.Group();
pagoda.position.set(-7, 0, -6);
let py = 0;
const tierColors = [0xc0392b, 0xb03224, 0xa52d20, 0x992a1e, 0x8e261b];
for (let i=0;i<5;i++){
  const size = 6 - i*1.0;
  const fh = 2.2;
  const floor = new THREE.Mesh(new THREE.BoxGeometry(size, fh, size),
    new THREE.MeshPhongMaterial({ color:tierColors[i] }));
  floor.position.y = py + fh/2;
  floor.castShadow = true;
  pagoda.add(floor);

  // windows on each tier
  for (let s of [-1, 1]){
    const w1 = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.7, 0.12), windowMat);
    w1.position.set(s*size*0.22, py + fh*0.55, size/2 + 0.05);
    pagoda.add(w1);
  }

  const roof = curvedRoof(size*0.92, 1.25, 0xd4a017, true);
  roof.position.y = py + fh;
  pagoda.add(roof);

  if (i < 3) pagoda.add(lantern(size*0.75, py + fh - 0.1, 0, 0.28));
  if (i < 3) pagoda.add(lantern(-size*0.75, py + fh - 0.1, 0, 0.28));

  py += fh + 0.9;
}
// spire
const spire = new THREE.Mesh(new THREE.ConeGeometry(0.35, 1.8, 8),
  new THREE.MeshPhongMaterial({ color:0xffd24d, emissive:0x8a6a10, emissiveIntensity:0.3 }));
spire.position.y = py + 0.9;
pagoda.add(spire);
const orb = new THREE.Mesh(new THREE.SphereGeometry(0.3, 10, 8),
  new THREE.MeshPhongMaterial({ color:0xffd24d, emissive:0xaa7a10, emissiveIntensity:0.4 }));
orb.position.y = py + 2.0;
pagoda.add(orb);
island.add(pagoda);

// ---------- paifang gate ----------
const gate = new THREE.Group();
gate.position.set(0, 0, 15);
const pillarMat = new THREE.MeshPhongMaterial({ color:0xb03030 });
[-3, -1, 1, 3].forEach(x => {
  const pil = new THREE.Mesh(new THREE.CylinderGeometry(0.26, 0.3, 5.2, 10), pillarMat);
  pil.position.set(x, 2.6, 0);
  pil.castShadow = true;
  gate.add(pil);
  const base = new THREE.Mesh(new THREE.CylinderGeometry(0.45, 0.5, 0.4, 10), rockMat);
  base.position.set(x, 0.2, 0);
  gate.add(base);
});
// beams
const beamMat = new THREE.MeshPhongMaterial({ color:0x2e6b4f });
const beam1 = new THREE.Mesh(new THREE.BoxGeometry(7.2, 0.45, 0.6), beamMat);
beam1.position.y = 3.7;
gate.add(beam1);
const beam2 = new THREE.Mesh(new THREE.BoxGeometry(2.6, 0.4, 0.55), beamMat);
beam2.position.y = 4.6;
gate.add(beam2);
// plaque
const plaque = new THREE.Mesh(new THREE.BoxGeometry(1.5, 0.7, 0.2),
  new THREE.MeshPhongMaterial({ color:0x1a1a2e, emissive:0xd4af37, emissiveIntensity:0.15 }));
plaque.position.y = 4.15;
gate.add(plaque);
// roofs
const gateRoofC = curvedRoof(1.5, 0.85, 0x2f5d8a, true);
gateRoofC.position.y = 5.0;
gateRoofC.scale.set(2.1, 1, 1);
gate.add(gateRoofC);
[-2.1, 2.1].forEach(x => {
  const gr = curvedRoof(1.1, 0.65, 0x2f5d8a, true);
  gr.position.set(x, 4.15, 0);
  gr.scale.set(1.5, 1, 1);
  gate.add(gr);
});
// lanterns on gate
gate.add(lantern(-1, 3.3, 0.35, 0.34));
gate.add(lantern( 1, 3.3, 0.35, 0.34));
gate.add(lantern(-3, 3.3, 0.35, 0.28));
gate.add(lantern( 3, 3.3, 0.35, 0.28));
island.add(gate);

// ---------- street lantern poles ----------
for (let i=0;i<8;i++){
  const a = i/8 * Math.PI*2 + 0.2;
  const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.12, 2.6, 8),
    new THREE.MeshPhongMaterial({ color:0x333338 }));
  pole.position.set(Math.cos(a)*17.6, 1.3, Math.sin(a)*17.6);
  island.add(pole);
  const arm = new THREE.Mesh(new THREE.BoxGeometry(0.7, 0.08, 0.08),
    new THREE.MeshPhongMaterial({ color:0x333338 }));
  arm.position.set(Math.cos(a)*17.25, 2.5, Math.sin(a)*17.25);
  arm.lookAt(0, 2.5, 0);
  island.add(arm);
  island.add(lantern(Math.cos(a)*17.0, 2.2, Math.sin(a)*17.0, 0.3));
}

// ---------- trees ----------
for (let i=0;i<14;i++){
  const a = Math.random()*Math.PI*2;
  const r = 5 + Math.random()*7;
  const tree = new THREE.Group();
  const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.15, 0.22, 1.2, 6),
    new THREE.MeshPhongMaterial({ color:0x6b4a2b }));
  trunk.position.y = 0.6;
  const c1 = new THREE.Mesh(new THREE.ConeGeometry(0.9, 1.6, 7),
    new THREE.MeshPhongMaterial({ color:0x3e7a3a, flatShading:true }));
  c1.position.y = 1.8;
  const c2 = new THREE.Mesh(new THREE.ConeGeometry(0.65, 1.2, 7),
    new THREE.MeshPhongMaterial({ color:0x4c8a44, flatShading:true }));
  c2.position.y = 2.6;
  trunk.castShadow = c1.castShadow = true;
  tree.add(trunk, c1, c2);
  tree.position.set(Math.cos(a)*r, 0, Math.sin(a)*r);
  island.add(tree);
}

// ---------- waterfalls ----------
const waterfalls = [];
[ {a:-0.6}, {a:3.6} ].forEach(cfg => {
  const wx = Math.cos(cfg.a)*18.8, wz = Math.sin(cfg.a)*18.8;
  const col = new THREE.Mesh(new THREE.BoxGeometry(3.2, 24, 1.3), waterMat);
  col.position.set(wx, -11.5, wz);
  col.lookAt(0, -11.5, 0);
  island.add(col);

  // lip of water spilling over the edge
  const lip = new THREE.Mesh(new THREE.BoxGeometry(3.4, 0.25, 2.2), waterMat);
  lip.position.set(Math.cos(cfg.a)*18.5, 0.12, Math.sin(cfg.a)*18.5);
  lip.lookAt(0, 0.12, 0);
  island.add(lip);

  // spray particles
  const N = 70;
  const pos = new Float32Array(N*3);
  const vel = [];
  for (let i=0;i<N;i++){
    pos[i*3]   = (Math.random()-0.5)*3.0;
    pos[i*3+1] = -Math.random()*24;
    pos[i*3+2] = (Math.random()-0.5)*1.2;
    vel.push(4 + Math.random()*5);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  const pts = new THREE.Points(g, new THREE.PointsMaterial({
    color:0xd8f2ff, size:0.4, transparent:true, opacity:0.85 }));
  const grp = new THREE.Group();
  grp.position.set(wx, 0, wz);
  grp.add(pts);
  island.add(grp);
  waterfalls.push({ pts, vel });
});

// ---------- floating rocks ----------
const floatRocks = [];
for (let i=0;i<10;i++){
  const size = 0.7 + Math.random()*1.7;
  const rock = new THREE.Mesh(new THREE.DodecahedronGeometry(size, 0),
    Math.random() < 0.5 ? rockMat : darkRockMat);
  const a = Math.random()*Math.PI*2;
  const r = 26 + Math.random()*20;
  const baseY = -6 + Math.random()*16;
  rock.position.set(Math.cos(a)*r, baseY, Math.sin(a)*r);
  rock.rotation.set(Math.random()*3, Math.random()*3, Math.random()*3);
  rock.castShadow = true;
  island.add(rock);
  floatRocks.push({ mesh:rock, baseY, phase:Math.random()*Math.PI*2, spin:(Math.random()-0.5)*0.4 });
}
// a couple of mini grass-topped rocks
for (let i=0;i<3;i++){
  const a = Math.random()*Math.PI*2, r = 30 + Math.random()*10;
  const grp = new THREE.Group();
  const rock = new THREE.Mesh(new THREE.DodecahedronGeometry(1.3, 0), darkRockMat);
  const cap = new THREE.Mesh(new THREE.CylinderGeometry(1.0, 1.2, 0.5, 7), grassMat);
  cap.position.y = 0.9;
  grp.add(rock, cap);
  grp.position.set(Math.cos(a)*r, 2 + Math.random()*6, Math.sin(a)*r);
  island.add(grp);
  floatRocks.push({ mesh:grp, baseY:grp.position.y, phase:Math.random()*Math.PI*2, spin:0.1 });
}

// ---------- elevated metro track + train ----------
const trackY = 10, trackR = 26;
const railMat = new THREE.MeshPhongMaterial({ color:0x8a8f9a, metalness:0.6 });
[trackR-0.8, trackR+0.8].forEach(r => {
  const rail = new THREE.Mesh(new THREE.TorusGeometry(r, 0.12, 6, 80), railMat);
  rail.rotation.x = Math.PI/2;
  rail.position.y = trackY;
  island.add(rail);
});
const deck = new THREE.Mesh(new THREE.TorusGeometry(trackR, 0.7, 4, 80),
  new THREE.MeshPhongMaterial({ color:0x555b66, flatShading:true }));
deck.rotation.x = Math.PI/2;
deck.position.y = trackY - 0.55;
island.add(deck);
// pylons with floating bases
for (let i=0;i<10;i++){
  const a = i/10 * Math.PI*2;
  const pil = new THREE.Mesh(new THREE.CylinderGeometry(0.35, 0.45, 7, 8), railMat);
  pil.position.set(Math.cos(a)*trackR, trackY - 4, Math.sin(a)*trackR);
  island.add(pil);
  const base = new THREE.Mesh(new THREE.CylinderGeometry(1.1, 0.4, 1.2, 8), darkRockMat);
  base.position.set(Math.cos(a)*trackR, trackY - 8, Math.sin(a)*trackR);
  island.add(base);
}
// train (3 cars)
const trainMat = new THREE.MeshPhongMaterial({ color:0x2a9d8f });
const trainStripe = new THREE.MeshPhongMaterial({ color:0xe9c46a });
const trainCars = [];
for (let i=0;i<3;i++){
  const car = new THREE.Group();
  const body = new THREE.Mesh(new THREE.BoxGeometry(1.3, 1.4, 2.6), trainMat);
  body.castShadow = true;
  const topR = new THREE.Mesh(new THREE.BoxGeometry(1.1, 0.3, 2.3), trainStripe);
  topR.position.y = 0.85;
  const stripe = new THREE.Mesh(new THREE.BoxGeometry(1.36, 0.25, 2.62), trainStripe);
  stripe.position.y = -0.2;
  const cab = new THREE.Mesh(new THREE.BoxGeometry(1.34, 0.5, 2.0), windowMat);
  cab.position.y = 0.35;
  // little curved roof cap
  const cap = curvedRoof(0.85, 0.35, 0x9a2626, true);
  cap.position.y = 1.0;
  car.add(body, topR, stripe, cab, cap);
  island.add(car);
  trainCars.push(car);
}
let trainAngle = 0;

// ---------- cars ----------
const carColors = [0xd62828, 0xf77f00, 0x3a86ff, 0xffbe0b, 0xffffff, 0x6a4c93];
const cars = [];
for (let i=0;i<6;i++){
  const car = new THREE.Group();
  const dir = i % 2 === 0 ? 1 : -1;
  const r = 14.0 + (i % 2) * 2.2;
  const body = new THREE.Mesh(new THREE.BoxGeometry(1.0, 0.5, 1.8),
    new THREE.MeshPhongMaterial({ color:carColors[i] }));
  body.position.y = 0.3;
  body.castShadow = true;
  const cab = new THREE.Mesh(new THREE.BoxGeometry(0.85, 0.42, 0.9),
    new THREE.MeshPhongMaterial({ color:0x24303c }));
  cab.position.set(0, 0.72, -0.1);
  car.add(body, cab);
  island.add(car);
  cars.push({ mesh:car, angle:Math.random()*Math.PI*2, r, dir, speed:0.22 + Math.random()*0.18 });
}

// ---------- day / night ----------
let night = false;
const btn = document.getElementById('toggle');
function applyTheme(){
  if (night){
    scene.background = new THREE.Color(0x0a1228);
    scene.fog.color.set(0x0a1228);
    hemi.intensity = 0.18;
    sun.intensity = 0.22;
    sun.color.set(0x8899ff);
    lanternMat.emissiveIntensity = 1.7;
    windowMat.emissiveIntensity = 1.5;
    waterMat.emissiveIntensity = 0.7;
    stars.visible = true;
    btn.textContent = '☀️ Day';
  } else {
    scene.background = new THREE.Color(0x87ceeb);
    scene.fog.color.set(0x87ceeb);
    hemi.intensity = 0.8;
    sun.intensity = 1.1;
    sun.color.set(0xfff2dd);
    lanternMat.emissiveIntensity = 0.25;
    windowMat.emissiveIntensity = 0.05;
    waterMat.emissiveIntensity = 0.25;
    stars.visible = false;
    btn.textContent = '🌙 Night';
  }
}
scene.fog = new THREE.Fog(0x87ceeb, 90, 260);
applyTheme();
btn.addEventListener('click', () => { night = !night; applyTheme(); });

// ---------- animation ----------
const clock = new THREE.Clock();
function animate(){
  requestAnimationFrame(animate);
  const dt = Math.min(clock.getDelta(), 0.05);
  const t = clock.elapsedTime;

  // cars
  cars.forEach(c => {
    c.angle += c.speed * c.dir * dt;
    const x = Math.cos(c.angle)*c.r, z = Math.sin(c.angle)*c.r;
    c.mesh.position.set(x, 0.05, z);
    const na = c.angle + c.dir * 0.05;
    c.mesh.lookAt(Math.cos(na)*c.r, 0.05, Math.sin(na)*c.r);
  });

  // train
  trainAngle += 0.18 * dt;
  trainCars.forEach((car, i) => {
    const a = trainAngle - i * 0.10;
    car.position.set(Math.cos(a)*trackR, trackY + 0.9, Math.sin(a)*trackR);
    const na = a + 0.05;
    car.lookAt(Math.cos(na)*trackR, trackY + 0.9, Math.sin(na)*trackR);
  });

  // floating rocks bob
  floatRocks.forEach(fr => {
    fr.mesh.position.y = fr.baseY + Math.sin(t*0.7 + fr.phase) * 0.9;
    fr.mesh.rotation.y += fr.spin * dt;
  });

  // whole island gently bobs
  island.position.y = Math.sin(t*0.35) * 0.25;

  // waterfalls
  waterMat.opacity = 0.42 + 0.12 * Math.sin(t*2.5);
  waterfalls.forEach(w => {
    const pos = w.pts.geometry.attributes.position;
    for (let i=0;i<pos.count;i++){
      let y = pos.getY(i) - w.vel[i]*dt;
      if (y < -24){
        y = -0.3;
        pos.setX(i, (Math.random()-0.5)*3.0);
        pos.setZ(i, (Math.random()-0.5)*1.2);
      }
      pos.setY(i, y);
    }
    pos.needsUpdate = true;
  });

  // lanterns flicker at night
  if (night){
    lanternMat.emissiveIntensity = 1.6 + Math.sin(t*7.3)*0.15 + Math.sin(t*13.1)*0.08;
  }

  controls.update();
  renderer.render(scene, camera);
}
animate();

addEventListener('resize', () => {
  camera.aspect = innerWidth/innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(innerWidth, innerHeight);
});
</script>
</body>
</html>
```
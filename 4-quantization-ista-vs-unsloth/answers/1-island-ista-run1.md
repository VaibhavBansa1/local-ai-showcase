```html
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Floating Chinatown Island</title>
<style>
  body { margin: 0; overflow: hidden; font-family: sans-serif; }
  #toggle {
    position: fixed; top: 16px; left: 16px; z-index: 10;
    padding: 10px 18px; font-size: 16px; cursor: pointer;
    background: #b3212a; color: #ffe9c0; border: 2px solid #ffd700;
    border-radius: 8px;
  }
</style>
</head>
<body>
<button id="toggle">🌙 Night</button>
<script type="importmap">
{
  "imports": {
    "three": "https://unpkg.com/three@0.160.0/build/three.module.js",
    "three/addons/": "https://unpkg.com/three@0.160.0/examples/jsm/"
  }
}
</script>
<script type="module">
import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';

// ---------- Scene / Camera / Renderer ----------
const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(60, innerWidth/innerHeight, 0.1, 1000);
camera.position.set(28, 18, 28);

const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setSize(innerWidth, innerHeight);
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
renderer.shadowMap.enabled = true;
document.body.appendChild(renderer.domElement);

const controls = new OrbitControls(camera, renderer.domElement);
controls.enableDamping = true;
controls.maxDistance = 120;
controls.minDistance = 8;
controls.target.set(0, 2, 0);

// ---------- Lights ----------
const hemi = new THREE.HemisphereLight(0xbfd8ff, 0x8a6a4a, 0.7);
scene.add(hemi);
const sun = new THREE.DirectionalLight(0xfff2cc, 1.4);
sun.position.set(30, 40, 20);
sun.castShadow = true;
sun.shadow.camera.left = -30; sun.shadow.camera.right = 30;
sun.shadow.camera.top = 30; sun.shadow.camera.bottom = -30;
scene.add(sun);

const sunBall = new THREE.Mesh(
  new THREE.SphereGeometry(4, 16, 16),
  new THREE.MeshBasicMaterial({ color: 0xffe08a })
);
sunBall.position.copy(sun.position);
scene.add(sunBall);

// Star field (only visible at night)
const starGeo = new THREE.BufferGeometry();
const starPos = [];
for (let i = 0; i < 600; i++) {
  const v = new THREE.Vector3().randomDirection().multiplyScalar(200 + Math.random()*100);
  starPos.push(v.x, v.y, v.z);
}
starGeo.setAttribute('position', new THREE.Float32BufferAttribute(starPos, 3));
const stars = new THREE.Points(starGeo,
  new THREE.PointsMaterial({ color: 0xffffff, size: 1.2, sizeAttenuation: false }));
stars.visible = false;
scene.add(stars);

// ---------- Materials ----------
const MAT = {
  grass:  new THREE.MeshStandardMaterial({ color: 0x4c9a3f, flatShading: true }),
  rock:   new THREE.MeshStandardMaterial({ color: 0x7a5b3a, flatShading: true }),
  darkRock: new THREE.MeshStandardMaterial({ color: 0x5c4327, flatShading: true }),
  wall:   new THREE.MeshStandardMaterial({ color: 0xf2e3c6, flatShading: true }),
  wall2:  new THREE.MeshStandardMaterial({ color: 0xd94f3a, flatShading: true }),
  roof:   new THREE.MeshStandardMaterial({ color: 0x1f6f5c, flatShading: true }),
  roofRed:new THREE.MeshStandardMaterial({ color: 0x9c2b2b, flatShading: true }),
  gold:   new THREE.MeshStandardMaterial({ color: 0xffc83d, metalness: 0.6, roughness: 0.4, flatShading: true }),
  wood:   new THREE.MeshStandardMaterial({ color: 0x6b3f22, flatShading: true }),
  red:    new THREE.MeshStandardMaterial({ color: 0xb3212a, flatShading: true }),
  road:   new THREE.MeshStandardMaterial({ color: 0x333338, flatShading: true }),
  window: new THREE.MeshStandardMaterial({ color: 0x2b2b33, emissive: 0xffb347, emissiveIntensity: 0 }),
  lantern:new THREE.MeshStandardMaterial({ color: 0xd42a2a, emissive: 0xff2200, emissiveIntensity: 0.15 }),
  water:  new THREE.PointsMaterial({ color: 0x9fd8ff, size: 0.35, transparent: true, opacity: 0.85 }),
  pool:   new THREE.MeshStandardMaterial({ color: 0x2f8fbf, flatShading: true, transparent: true, opacity: 0.8 }),
  trainBody: new THREE.MeshStandardMaterial({ color: 0xc9ccd4, metalness: 0.5, roughness: 0.35, flatShading: true }),
  track:  new THREE.MeshStandardMaterial({ color: 0x444a52, metalness: 0.4, roughness: 0.5 }),
};

// ---------- Floating island ----------
const island = new THREE.Group();
scene.add(island);

const top = new THREE.Mesh(new THREE.CylinderGeometry(12, 12.5, 2.2, 14), MAT.grass);
top.position.y = 1.1;
top.receiveShadow = true;
island.add(top);

const belly = new THREE.Mesh(new THREE.ConeGeometry(12.5, 10, 14), MAT.rock);
belly.rotation.x = Math.PI;
belly.position.y = -5;
island.add(belly);

// jagged rocky spikes
for (let i = 0; i < 22; i++) {
  const r = 0.8 + Math.random()*1.6;
  const spike = new THREE.Mesh(new THREE.ConeGeometry(r, 3 + Math.random()*4, 5),
    Math.random() > 0.5 ? MAT.darkRock : MAT.rock);
  const a = Math.random()*Math.PI*2;
  const rad = Math.random()*10;
  spike.rotation.x = Math.PI;
  spike.rotation.z = (Math.random()-0.5)*0.4;
  spike.position.set(Math.cos(a)*rad, -1 - Math.random()*6, Math.sin(a)*rad);
  island.add(spike);
}

// grass tufts on top
for (let i = 0; i < 12; i++) {
  const t = new THREE.Mesh(new THREE.ConeGeometry(0.5, 0.8, 6), MAT.grass);
  const a = Math.random()*Math.PI*2, rad = 9 + Math.random()*2.5;
  t.position.set(Math.cos(a)*rad, 2.5, Math.sin(a)*rad);
  island.add(t);
}

// ---------- Waterfalls ----------
const waterfalls = [];
function makeWaterfall(angle) {
  const count = 250;
  const pos = new Float32Array(count*3);
  const x = Math.cos(angle)*12.2, z = Math.sin(angle)*12.2;
  for (let i = 0; i < count; i++) {
    pos[i*3]   = x + (Math.random()-0.5)*1.2;
    pos[i*3+1] = Math.random()*-14;
    pos[i*3+2] = z + (Math.random()-0.5)*1.2;
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  const pts = new THREE.Points(geo, MAT.water);
  island.add(pts);
  // small pool splash at top edge
  const pool = new THREE.Mesh(new THREE.CylinderGeometry(1, 1.2, 0.3, 8), MAT.pool);
  pool.position.set(x*0.97, 2.25, z*0.97);
  island.add(pool);
  waterfalls.push({ pts, x, z });
}
makeWaterfall(Math.PI*0.25);
makeWaterfall(Math.PI*1.1);
makeWaterfall(Math.PI*1.7);

// ---------- Buildings ----------
const shadowed = m => { m.castShadow = true; m.receiveShadow = true; return m; };

function addRoof(group, y, radius, height, mat) {
  const roof = shadowed(new THREE.Mesh(new THREE.ConeGeometry(radius, height, 4), mat));
  roof.rotation.y = Math.PI/4;
  roof.position.y = y + height/2;
  group.add(roof);
  // curved eave flare (squashed cone)
  const eave = shadowed(new THREE.Mesh(new THREE.ConeGeometry(radius*1.05, height*0.35, 4), mat));
  eave.rotation.y = Math.PI/4;
  eave.scale.y = 0.5;
  eave.position.y = y + height*0.12;
  group.add(eave);
  // gold corner tips
  for (let i = 0; i < 4; i++) {
    const a = i*Math.PI/2 + Math.PI/4;
    const tip = new THREE.Mesh(new THREE.SphereGeometry(radius*0.06, 6, 6), MAT.gold);
    tip.position.set(Math.cos(a)*radius*0.95, y + height*0.05, Math.sin(a)*radius*0.95);
    group.add(tip);
  }
}

function addWindows(group, w, h, d) {
  for (let side = 0; side < 4; side++) {
    const n = 2;
    for (let i = 0; i < n; i++) {
      const win = new THREE.Mesh(new THREE.BoxGeometry(0.6, 0.8, 0.08), MAT.window);
      const off = (i - (n-1)/2) * w*0.45;
      if (side === 0) win.position.set(off, h*0.55, d/2 + 0.04);
      if (side === 1) { win.position.set(off, h*0.55, -d/2 - 0.04); }
      if (side === 2) { win.position.set(d/2 + 0.04, h*0.55, off); win.rotation.y = Math.PI/2; }
      if (side === 3) { win.position.set(-d/2 - 0.04, h*0.55, off); win.rotation.y = Math.PI/2; }
      group.add(win);
    }
  }
}

function addLantern(group, x, y, z) {
  const string = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, 0.5), MAT.wood);
  string.position.set(x, y + 0.25, z);
  group.add(string);
  const body = new THREE.Mesh(new THREE.SphereGeometry(0.35, 10, 8), MAT.lantern);
  body.scale.y = 0.8;
  body.position.set(x, y - 0.25, z);
  group.add(body);
  const capT = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.12, 0.08), MAT.gold);
  capT.position.set(x, y, z); group.add(capT);
  const capB = capT.clone(); capB.position.set(x, y - 0.55, z); group.add(capB);
  const tassel = new THREE.Mesh(new THREE.ConeGeometry(0.06, 0.25), MAT.gold);
  tassel.position.set(x, y - 0.72, z); tassel.rotation.x = Math.PI; group.add(tassel);
}

function makeHouse(w, h, d, roofMat, wallMat) {
  const g = new THREE.Group();
  const body = shadowed(new THREE.Mesh(new THREE.BoxGeometry(w, h, d), wallMat));
  body.position.y = h/2;
  g.add(body);
  addRoof(g, h, Math.max(w, d)*0.78, h*0.7, roofMat);
  addWindows(g, w, h, d);
  addLantern(g, w*0.45, h*0.95, d/2 + 0.2);
  addLantern(g, -w*0.45, h*0.95, d/2 + 0.2);
  return g;
}

// Place houses
const houseDefs = [
  [3, 2.4, 3, MAT.roof, MAT.wall, -6, 3, 0.3],
  [3.5, 3, 3, MAT.roofRed, MAT.wall, -6.5, -4, 1.2],
  [2.6, 2, 2.6, MAT.roof, MAT.wall2, -2, 6.5, -0.4],
  [3, 2.6, 3, MAT.roofRed, MAT.wall, 5.5, -5, 0.9],
  [2.8, 2.2, 2.8, MAT.roof, MAT.wall2, 6.5, 3.5, 2.1],
  [3.2, 2.8, 3.2, MAT.roof, MAT.wall, -0.5, -7, 0.1],
];
for (const [w,h,d,rm,wm,x,z,ry] of houseDefs) {
  const hse = makeHouse(w,h,d,rm,wm);
  hse.position.set(x, 2.2, z);
  hse.rotation.y = ry;
  island.add(hse);
}

// ---------- Tall pagoda ----------
const pagoda = new THREE.Group();
{
  let y = 0;
  const base = shadowed(new THREE.Mesh(new THREE.BoxGeometry(4, 0.6, 4), MAT.rock));
  base.position.y = 0.3; pagoda.add(base); y = 0.6;
  for (let i = 0; i < 5; i++) {
    const w = 3.4 - i*0.5;
    const h = 1.6;
    const body = shadowed(new THREE.Mesh(new THREE.BoxGeometry(w, h, w), i%2 ? MAT.wall : MAT.wall2));
    body.position.y = y + h/2;
    pagoda.add(body);
    // balcony
    const bal = shadowed(new THREE.Mesh(new THREE.BoxGeometry(w+0.8, 0.15, w+0.8), MAT.wood));
    bal.position.y = y + 0.1; pagoda.add(bal);
    addRoof(pagoda, y + h, w*0.95, 0.9, MAT.roofRed);
    addLantern(pagoda, w/2 + 0.5, y + h*0.6, w/2 + 0.5);
    addLantern(pagoda, -w/2 - 0.5, y + h*0.6, -w/2 - 0.5);
    y += h + 0.75;
  }
  const spire = new THREE.Mesh(new THREE.ConeGeometry(0.25, 1.6, 8), MAT.gold);
  spire.position.y = y + 0.6; pagoda.add(spire);
  const orb = new THREE.Mesh(new THREE.SphereGeometry(0.3, 10, 10), MAT.gold);
  orb.position.y = y + 1.5; pagoda.add(orb);
}
pagoda.position.set(1, 2.2, 0.5);
island.add(pagoda);

// ---------- Paifang gate ----------
const gate = new THREE.Group();
{
  const span = 8;
  for (const x of [-span/2, -span/6, span/6, span/2]) {
    const pillar = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.25, 0.3, 4.5, 8), MAT.red));
    pillar.position.set(x, 2.25, 0);
    gate.add(pillar);
  }
  const beam1 = shadowed(new THREE.Mesh(new THREE.BoxGeometry(span + 1.5, 0.4, 0.5), MAT.red));
  beam1.position.y = 4.2; gate.add(beam1);
  const beam2 = shadowed(new THREE.Mesh(new THREE.BoxGeometry(span + 0.5, 0.35, 0.45), MAT.gold));
  beam2.position.y = 3.4; gate.add(beam2);
  // central roof + side roofs
  addRoof(gate, 4.4, 2.2, 0.9, MAT.roofRed);
  const lr = new THREE.Group();
  addRoof(lr, 0, 1.1, 0.6, MAT.roofRed);
  lr.position.set(-span/2, 4.4, 0); gate.add(lr);
  const rr = lr.clone(); rr.position.set(span/2, 4.4, 0); gate.add(rr);
  addLantern(gate, -span/2 + 0.9, 3.2, 0);
  addLantern(gate, span/2 - 0.9, 3.2, 0);
  // plaque
  const plaque = shadowed(new THREE.Mesh(new THREE.BoxGeometry(2, 0.8, 0.15), MAT.wood));
  plaque.position.y = 3.8; gate.add(plaque);
  const plaqueGold = new THREE.Mesh(new THREE.BoxGeometry(1.6, 0.5, 0.2), MAT.gold);
  plaqueGold.position.y = 3.8; gate.add(plaqueGold);
}
gate.position.set(-8, 2.2, 6);
gate.rotation.y = 0.5;
island.add(gate);

// ---------- Streets ----------
const roadNS = shadowed(new THREE.Mesh(new THREE.BoxGeometry(2.2, 0.08, 23), MAT.road));
roadNS.position.set(-4, 2.25, 0);
island.add(roadNS);
const roadEW = shadowed(new THREE.Mesh(new THREE.BoxGeometry(23, 0.08, 2.2), MAT.road));
roadEW.position.set(0, 2.25, 4.5);
island.add(roadEW);
// road stripes
for (let i = -10; i <= 10; i += 2) {
  const s1 = new THREE.Mesh(new THREE.BoxGeometry(0.15, 0.02, 0.8), MAT.gold);
  s1.position.set(-4, 2.31, i); island.add(s1);
  const s2 = new THREE.Mesh(new THREE.BoxGeometry(0.8, 0.02, 0.15), MAT.gold);
  s2.position.set(i, 2.31, 4.5); island.add(s2);
}

// ---------- Cars ----------
const cars = [];
const carColors = [0xd9b52a, 0x2a6bd9, 0xd94a2a, 0x3fbf5a, 0xe8e8e8];
for (let i = 0; i < 6; i++) {
  const car = new THREE.Group();
  const color = carColors[i % carColors.length];
  const bodyMat = new THREE.MeshStandardMaterial({ color, flatShading: true });
  const body = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.8, 0.35, 1.5), bodyMat));
  body.position.y = 0.3; car.add(body);
  const top2 = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.7, 0.3, 0.8), bodyMat));
  top2.position.set(0, 0.6, -0.1); car.add(top2);
  for (const [wx, wz] of [[-0.4,0.5],[0.4,0.5],[-0.4,-0.5],[0.4,-0.5]]) {
    const wheel = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.16, 0.1, 8),
      new THREE.MeshStandardMaterial({ color: 0x111111 }));
    wheel.rotation.z = Math.PI/2;
    wheel.position.set(wx, 0.16, wz);
    car.add(wheel);
  }
  if (i % 2 === 0) {
    car.userData = { axis: 'z', lane: -4.5, dir: 1, speed: 2 + Math.random(), t: Math.random()*20 };
  } else {
    car.userData = { axis: 'x', lane: 4.0, dir: -1, speed: 2 + Math.random(), t: Math.random()*20 };
  }
  cars.push(car);
  island.add(car);
}

// ---------- Elevated metro + train ----------
const metro = new THREE.Group();
island.add(metro);
const trackR = 9.5;
const trackY = 5.5;
const track = new THREE.Mesh(new THREE.TorusGeometry(trackR, 0.12, 8, 48), MAT.track);
track.rotation.x = Math.PI/2;
track.position.y = trackY;
metro.add(track);
const track2 = track.clone(); track2.position.y = trackY - 0.01; track2.scale.set(0.96,0.96,1); metro.add(track2);
// support pillars
for (let i = 0; i < 8; i++) {
  const a = i/8 * Math.PI*2;
  const p = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.3, trackY - 2.2, 8), MAT.track));
  p.position.set(Math.cos(a)*trackR, 2.2 + (trackY-2.2)/2, Math.sin(a)*trackR);
  metro.add(p);
}
const trainCars = [];
for (let i = 0; i < 3; i++) {
  const c = new THREE.Group();
  const body = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.9, 0.8, 2.2), MAT.trainBody));
  c.add(body);
  const stripe = new THREE.Mesh(new THREE.BoxGeometry(0.95, 0.15, 2.25), MAT.red);
  stripe.position.y = 0.1; c.add(stripe);
  const winStrip = new THREE.Mesh(new THREE.BoxGeometry(0.95, 0.25, 1.8), MAT.window);
  winStrip.position.y = 0.25; c.add(winStrip);
  if (i === 0) {
    const nose = shadowed(new THREE.Mesh(new THREE.ConeGeometry(0.45, 0.6, 8), MAT.trainBody));
    nose.rotation.x = -Math.PI/2;
    nose.position.set(0, 0, 1.35); c.add(nose);
  }
  trainCars.push(c);
  metro.add(c);
}

// ---------- Floating rocks ----------
const floatRocks = [];
for (let i = 0; i < 10; i++) {
  const geo = new THREE.DodecahedronGeometry(0.6 + Math.random()*1.2, 0);
  const p = geo.attributes.position;
  for (let j = 0; j < p.count; j++) {
    p.setXYZ(j,
      p.getX(j) * (0.8 + Math.random()*0.4),
      p.getY(j) * (0.8 + Math.random()*0.4),
      p.getZ(j) * (0.8 + Math.random()*0.4));
  }
  geo.computeVertexNormals();
  const rock = new THREE.Mesh(geo, Math.random() > 0.5 ? MAT.rock : MAT.darkRock);
  const a = Math.random()*Math.PI*2;
  const rad = 15 + Math.random()*6;
  rock.position.set(Math.cos(a)*rad, -6 + Math.random()*12, Math.sin(a)*rad);
  rock.userData = { baseY: rock.position.y, phase: Math.random()*Math.PI*2, speed: 0.5 + Math.random() };
  floatRocks.push(rock);
  scene.add(rock);
}

// ---------- Day / Night toggle ----------
let isNight = false;
const btn = document.getElementById('toggle');
function applyMode() {
  if (isNight) {
    scene.background = new THREE.Color(0x0a1030);
    hemi.intensity = 0.15;
    hemi.color.set(0x223366);
    sun.intensity = 0.25;
    sun.color.set(0x8899ff);
    sunBall.material.color.set(0xd8dcff);
    stars.visible = true;
    MAT.lantern.emissiveIntensity = 1.6;
    MAT.window.emissiveIntensity = 1.2;
    btn.textContent = '☀️ Day';
  } else {
    scene.background = new THREE.Color(0x87c5eb);
    hemi.intensity = 0.7;
    hemi.color.set(0xbfd8ff);
    sun.intensity = 1.4;
    sun.color.set(0xfff2cc);
    sunBall.material.color.set(0xffe08a);
    stars.visible = false;
    MAT.lantern.emissiveIntensity = 0.15;
    MAT.window.emissiveIntensity = 0;
    btn.textContent = '🌙 Night';
  }
}
btn.addEventListener('click', () => { isNight = !isNight; applyMode(); });
applyMode();

// ---------- Animate ----------
const clock = new THREE.Clock();
let trainAngle = 0;

function animate() {
  requestAnimationFrame(animate);
  const dt = clock.getDelta();
  const t = clock.elapsedTime;

  // gentle island bob
  island.position.y = Math.sin(t*0.5) * 0.25;

  // waterfalls
  for (const wf of waterfalls) {
    const pos = wf.pts.geometry.attributes.position;
    for (let i = 0; i < pos.count; i++) {
      let y = pos.getY(i) - (6 + (i%5)) * dt;
      if (y < -16) y = 2;
      pos.setY(i, y);
    }
    pos.needsUpdate = true;
  }

  // cars
  for (const car of cars) {
    const u = car.userData;
    u.t += dt * u.speed;
    const span = 22;
    const p = ((u.t % span) - span/2) * u.dir;
    if (u.axis === 'z') {
      car.position.set(u.lane, 2.3, p);
      car.rotation.y = u.dir > 0 ? 0 : Math.PI;
    } else {
      car.position.set(p, 2.3, u.lane);
      car.rotation.y = u.dir > 0 ? Math.PI/2 : -Math.PI/2;
    }
  }

  // train
  trainAngle += dt * 0.4;
  for (let i = 0; i < trainCars.length; i++) {
    const a = trainAngle - i * 0.24;
    const c = trainCars[i];
    c.position.set(Math.cos(a)*trackR, trackY + 0.5, Math.sin(a)*trackR);
    c.rotation.y = -a; // orient along tangent (box length on Z)
    c.rotation.y = -(a + Math.PI/2) + Math.PI; // face direction of travel
  }

  // floating rocks bob & spin
  for (const r of floatRocks) {
    r.position.y = r.userData.baseY + Math.sin(t*r.userData.speed + r.userData.phase) * 0.6;
    r.rotation.y += dt * 0.15;
    r.rotation.x += dt * 0.05;
  }

  // lantern glow flicker at night
  if (isNight) {
    MAT.lantern.emissiveIntensity = 1.4 + Math.sin(t*4) * 0.25;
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
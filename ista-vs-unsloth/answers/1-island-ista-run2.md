```html
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>Floating Chinatown Island</title>
<style>
  body { margin: 0; overflow: hidden; font-family: sans-serif; }
  #ui {
    position: absolute; top: 14px; left: 14px; z-index: 10;
    background: rgba(0,0,0,0.55); color: #fff; border: 1px solid #c33;
    padding: 10px 16px; border-radius: 8px; font-size: 15px; cursor: pointer;
  }
  #ui:hover { background: rgba(120,20,20,0.7); }
  #hint {
    position: absolute; bottom: 10px; left: 14px; color: #fff;
    font-size: 12px; opacity: 0.7; z-index: 10; pointer-events: none;
  }
</style>
</head>
<body>
<button id="ui">🌙 Toggle Night</button>
<div id="hint">Drag to rotate &nbsp;•&nbsp; Scroll to zoom</div>

<script src="https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/three@0.128.0/examples/js/controls/OrbitControls.js"></script>
<script>
// ---------------- Basic setup ----------------
const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(60, innerWidth/innerHeight, 0.1, 2000);
camera.position.set(70, 45, 90);

const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setSize(innerWidth, innerHeight);
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.appendChild(renderer.domElement);

const controls = new THREE.OrbitControls(camera, renderer.domElement);
controls.enableDamping = true;
controls.target.set(0, 5, 0);
controls.maxDistance = 400;
controls.minDistance = 20;

// ---------------- Lights ----------------
const hemi = new THREE.HemisphereLight(0xbfd9ff, 0x8a7a5a, 0.9);
scene.add(hemi);
const sun = new THREE.DirectionalLight(0xffffff, 1.1);
sun.position.set(80, 120, 60);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
sun.shadow.camera.left = -90; sun.shadow.camera.right = 90;
sun.shadow.camera.top = 90; sun.shadow.camera.bottom = -90;
scene.add(sun);

scene.background = new THREE.Color(0x87ceeb);
scene.fog = new THREE.Fog(0x87ceeb, 150, 500);

// ---------------- Shared materials ----------------
const grassMat   = new THREE.MeshStandardMaterial({ color: 0x4e9b45, roughness: 0.9 });
const rockMat    = new THREE.MeshStandardMaterial({ color: 0x6e5a43, roughness: 1, flatShading: true });
const stoneMat   = new THREE.MeshStandardMaterial({ color: 0x9a9a9a, roughness: 0.8 });
const streetMat  = new THREE.MeshStandardMaterial({ color: 0x3a3a42, roughness: 0.9 });
const wallMats   = [
  new THREE.MeshStandardMaterial({ color: 0xe8d8b0, roughness: 0.8 }),
  new THREE.MeshStandardMaterial({ color: 0xc94f3f, roughness: 0.8 }),
  new THREE.MeshStandardMaterial({ color: 0xd9c07a, roughness: 0.8 })
];
const roofMat    = new THREE.MeshStandardMaterial({ color: 0x1f5c4d, roughness: 0.6 });
const roofMat2   = new THREE.MeshStandardMaterial({ color: 0x8a1f1f, roughness: 0.6 });
const goldMat    = new THREE.MeshStandardMaterial({ color: 0xd4af37, metalness: 0.7, roughness: 0.35 });
const pillarRed  = new THREE.MeshStandardMaterial({ color: 0xa52a2a, roughness: 0.5 });
const lanternMat = new THREE.MeshStandardMaterial({ color: 0xff2211, emissive: 0xff2200, emissiveIntensity: 0.3, roughness: 0.4 });
const windowMat  = new THREE.MeshStandardMaterial({ color: 0x223344, emissive: 0xffbb55, emissiveIntensity: 0.0, roughness: 0.3 });
const lanternLights = [];

const TOP_Y = 3; // island top surface height

// ---------------- Floating island ----------------
const island = new THREE.Group();
scene.add(island);

const topDisc = new THREE.Mesh(new THREE.CylinderGeometry(40, 36, 6, 24), grassMat);
topDisc.receiveShadow = true;
island.add(topDisc);

// jagged rocky underside
const underGeo = new THREE.ConeGeometry(36, 30, 16, 6);
underGeo.rotateX(Math.PI);
{
  const pos = underGeo.attributes.position;
  const v = new THREE.Vector3();
  for (let i = 0; i < pos.count; i++) {
    v.fromBufferAttribute(pos, i);
    if (v.y < 14) { // don't disturb the tip much
      const j = 0.28;
      pos.setXYZ(i,
        v.x + (Math.random()-0.5)*j*Math.abs(v.y+15)*0.9,
        v.y + (Math.random()-0.5)*2.5,
        v.z + (Math.random()-0.5)*j*Math.abs(v.y+15)*0.9);
    }
  }
  underGeo.computeVertexNormals();
}
const underside = new THREE.Mesh(underGeo, rockMat);
underside.position.y = -3 - 15;
island.add(underside);

// a few big rock spikes hanging below
for (let i = 0; i < 5; i++) {
  const s = new THREE.Mesh(new THREE.ConeGeometry(3 + Math.random()*3, 12 + Math.random()*10, 6), rockMat);
  s.rotation.x = Math.PI;
  const a = Math.random()*Math.PI*2, r = 8 + Math.random()*20;
  s.position.set(Math.cos(a)*r, -12 - Math.random()*8, Math.sin(a)*r);
  island.add(s);
}

// ---------------- Streets ----------------
const streetA = new THREE.Mesh(new THREE.BoxGeometry(72, 0.3, 5), streetMat);
streetA.position.y = TOP_Y + 0.05;
streetA.receiveShadow = true;
island.add(streetA);
const streetB = streetA.clone();
streetB.rotation.y = Math.PI/2;
island.add(streetB);
// crosswalk-ish center circle
const plaza = new THREE.Mesh(new THREE.CylinderGeometry(7, 7, 0.35, 20), stoneMat);
plaza.position.y = TOP_Y + 0.06;
island.add(plaza);

// ---------------- Roof helper (tiered, curved with upturned eaves) ----------------
function makeRoof(w, d, h, mat) {
  const g = new THREE.Group();
  const cone = new THREE.ConeGeometry(1, 1, 4, 1);
  const roof = new THREE.Mesh(cone, mat);
  roof.scale.set(w * 0.95, h, d * 0.95);
  roof.castShadow = true;
  g.add(roof);
  // ridge cap
  const cap = new THREE.Mesh(new THREE.BoxGeometry(Math.min(w,d)*0.28, h*0.45, Math.min(w,d)*0.28), goldMat);
  cap.position.y = h * 0.55;
  g.add(cap);
  // upturned eave tips at the 4 corners
  const tipGeo = new THREE.ConeGeometry(Math.min(w,d)*0.06, Math.min(w,d)*0.22, 6);
  const cx = w*0.62, cz = d*0.62;
  [[cx,cz],[ -cx,cz],[cx,-cz],[-cx,-cz]].forEach(p => {
    const t = new THREE.Mesh(tipGeo, mat);
    t.position.set(p[0], -h*0.35, p[1]);
    t.rotation.z = (p[0] > 0 ? -1 : 1) * 0.9;
    t.rotation.x = (p[1] > 0 ?  1 : -1) * 0.9;
    g.add(t);
  });
  return g;
}

// ---------------- Buildings ----------------
function makeBuilding(w, d, h, matIdx) {
  const g = new THREE.Group();
  const base = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), wallMats[matIdx % wallMats.length]);
  base.position.y = h/2;
  base.castShadow = true; base.receiveShadow = true;
  g.add(base);

  // two stacked tiered roofs for a pagoda-ish shop look
  const r1 = makeRoof(w + 2.5, d + 2.5, 2.2, matIdx % 2 ? roofMat : roofMat2);
  r1.position.y = h + 1.1;
  g.add(r1);
  if (Math.random() < 0.6) {
    const h2 = h * 0.55;
    const upper = new THREE.Mesh(new THREE.BoxGeometry(w*0.6, h2, d*0.6), wallMats[(matIdx+1)%wallMats.length]);
    upper.position.y = h + h2/2 + 1.5;
    upper.castShadow = true;
    g.add(upper);
    const r2 = makeRoof(w*0.6 + 2, d*0.6 + 2, 1.8, matIdx % 2 ? roofMat2 : roofMat);
    r2.position.y = h + h2 + 1.5 + 0.9;
    g.add(r2);
  }
  // glowing windows
  for (let i = 0; i < 3; i++) {
    const win = new THREE.Mesh(new THREE.BoxGeometry(0.9, 1.1, 0.1), windowMat);
    win.position.set((i - 1) * w * 0.28, h * 0.55, d/2 + 0.06);
    g.add(win);
    const win2 = win.clone();
    win2.position.z = -d/2 - 0.06;
    g.add(win2);
  }
  return g;
}

// place buildings around the plaza (avoiding streets)
const buildingSpecs = [
  [-16, 14, 6, 6, 7], [ 16, 14, 7, 6, 8], [-24, -8, 6, 5, 6],
  [ 24, -10, 6, 6, 7], [-12, -22, 7, 6, 6], [ 12, -22, 6, 7, 7],
  [-30, 4, 5, 5, 5], [ 30, 6, 5, 5, 6], [-6, 26, 5, 5, 5], [ 8, 28, 5, 6, 6]
];
buildingSpecs.forEach((s, i) => {
  const b = makeBuilding(s[2], s[3], s[4], i);
  b.position.set(s[0], TOP_Y, s[1]);
  b.rotation.y = (Math.random()-0.5)*0.4;
  island.add(b);
});

// ---------------- Tall pagoda ----------------
const pagoda = new THREE.Group();
{
  let y = 0;
  const basePlat = new THREE.Mesh(new THREE.CylinderGeometry(8, 9, 1.5, 8), stoneMat);
  basePlat.position.y = 0.75;
  basePlat.receiveShadow = true;
  pagoda.add(basePlat);
  y = 1.5;
  for (let i = 0; i < 5; i++) {
    const size = 6 - i * 0.7;
    const th = 3.4;
    const body = new THREE.Mesh(new THREE.BoxGeometry(size, th, size), wallMats[i % 2 === 0 ? 1 : 0]);
    body.position.y = y + th/2;
    body.castShadow = true;
    pagoda.add(body);
    // glowing windows on each tier
    for (let s = 0; s < 4; s++) {
      const win = new THREE.Mesh(new THREE.BoxGeometry(1, 1.4, 0.1), windowMat);
      const a = s * Math.PI/2;
      win.position.set(Math.sin(a)*(size/2+0.05), y + th*0.55, Math.cos(a)*(size/2+0.05));
      win.rotation.y = a;
      pagoda.add(win);
    }
    const roof = makeRoof(size + 3, size + 3, 1.7, i % 2 ? roofMat : roofMat2);
    roof.position.y = y + th + 0.85;
    pagoda.add(roof);
    y += th + 1.6;
  }
  const spire = new THREE.Mesh(new THREE.ConeGeometry(0.5, 5, 6), goldMat);
  spire.position.y = y + 2.5;
  pagoda.add(spire);
  const orb = new THREE.Mesh(new THREE.SphereGeometry(0.8, 8, 8), goldMat);
  orb.position.y = y + 5.2;
  pagoda.add(orb);
}
pagoda.position.set(0, TOP_Y, -14);
island.add(pagoda);

// ---------------- Paifang gate ----------------
function makePaifang() {
  const g = new THREE.Group();
  const spans = [ {x: -8, w: 4}, {x: -2.5, w: 3}, {x: 2.5, w: 3}, {x: 8, w: 4} ];
  spans.forEach(p => {
    const post = new THREE.Mesh(new THREE.CylinderGeometry(0.5, 0.6, 9, 8), pillarRed);
    post.position.set(p.x, 4.5, 0);
    post.castShadow = true;
    g.add(post);
  });
  // beams
  const beam1 = new THREE.Mesh(new THREE.BoxGeometry(20, 0.8, 1), pillarRed);
  beam1.position.y = 8.2; g.add(beam1);
  const beam2 = new THREE.Mesh(new THREE.BoxGeometry(7.5, 0.7, 0.9), pillarRed);
  beam2.position.y = 6.8; g.add(beam2);
  const beamMid = new THREE.Mesh(new THREE.BoxGeometry(7.5, 0.7, 0.9), pillarRed);
  beamMid.position.y = 8.2; beamMid.position.x = 0; g.add(beamMid);
  // sign plaque
  const plaque = new THREE.Mesh(new THREE.BoxGeometry(4, 1.4, 0.3), goldMat);
  plaque.position.y = 7.5; g.add(plaque);
  // roofs: one big top, two smaller side caps
  const topRoof = makeRoof(9, 2.2, 1.6, roofMat2);
  topRoof.position.y = 9.6; g.add(topRoof);
  const leftRoof = makeRoof(6, 2, 1.2, roofMat);
  leftRoof.position.set(-8, 9.2, 0); g.add(leftRoof);
  const rightRoof = makeRoof(6, 2, 1.2, roofMat);
  rightRoof.position.set(8, 9.2, 0); g.add(rightRoof);
  return g;
}
const gate = makePaifang();
gate.position.set(0, TOP_Y, 30);
island.add(gate);

// ---------------- Red lanterns ----------------
function makeLantern(scale, withLight) {
  const g = new THREE.Group();
  const body = new THREE.Mesh(new THREE.SphereGeometry(0.6 * scale, 10, 8), lanternMat);
  body.scale.y = 0.8;
  g.add(body);
  const capTop = new THREE.Mesh(new THREE.CylinderGeometry(0.25*scale, 0.3*scale, 0.15, 8), goldMat);
  capTop.position.y = 0.55 * scale; g.add(capTop);
  const capBot = capTop.clone(); capBot.position.y = -0.55 * scale; g.add(capBot);
  const tassel = new THREE.Mesh(new THREE.ConeGeometry(0.1*scale, 0.5*scale, 6), goldMat);
  tassel.position.y = -0.85 * scale; tassel.rotation.x = Math.PI; g.add(tassel);
  if (withLight) {
    const l = new THREE.PointLight(0xff5533, 0, 22);
    g.add(l);
    lanternLights.push(l);
  }
  return g;
}
// lantern string across the main street
for (let i = -4; i <= 4; i++) {
  const lan = makeLantern(0.9, i % 4 === 0);
  lan.position.set(i * 6, TOP_Y + 6.2, 18);
  island.add(lan);
}
// lanterns on the gate
[-8, -2.5, 2.5, 8].forEach((x, i) => {
  const lan = makeLantern(0.7, i === 1 || i === 2);
  lan.position.set(x, TOP_Y + 7.4, 30);
  island.add(lan);
});
// lanterns around pagoda base
for (let i = 0; i < 6; i++) {
  const a = i / 6 * Math.PI * 2;
  const lan = makeLantern(0.8, i === 0);
  lan.position.set(Math.cos(a) * 9, TOP_Y + 4, -14 + Math.sin(a) * 9);
  island.add(lan);
}

// ---------------- Trees ----------------
function makeTree(x, z) {
  const g = new THREE.Group();
  const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.35, 0.5, 2.5, 6), rockMat);
  trunk.position.y = 1.25; g.add(trunk);
  const leaves = new THREE.Mesh(new THREE.ConeGeometry(1.8, 3.5, 7),
    new THREE.MeshStandardMaterial({ color: 0x2f7a35, roughness: 0.9, flatShading: true }));
  leaves.position.y = 4; leaves.castShadow = true; g.add(leaves);
  g.position.set(x, TOP_Y, z);
  return g;
}
[[-33,-18],[33,-18],[-33,18],[28,22],[-20,30],[22,-28],[-28,10]].forEach(p => island.add(makeTree(p[0], p[1])));

// ---------------- Elevated metro track + train ----------------
const trackR = 52, trackY = 15;
const track = new THREE.Mesh(new THREE.TorusGeometry(trackR, 0.6, 8, 64), stoneMat);
track.rotation.x = Math.PI/2;
track.position.y = trackY;
scene.add(track);
const trackDeck = new THREE.Mesh(new THREE.TorusGeometry(trackR, 1.6, 4, 64), streetMat);
trackDeck.rotation.x = Math.PI/2;
trackDeck.position.y = trackY - 0.9;
trackDeck.scale.z = 0.35;
scene.add(trackDeck);
// support pylons hanging beneath
for (let i = 0; i < 16; i++) {
  const a = i / 16 * Math.PI * 2;
  const len = 6 + Math.random() * 10;
  const pylon = new THREE.Mesh(new THREE.CylinderGeometry(0.5, 0.9, len, 6), stoneMat);
  pylon.position.set(Math.cos(a)*trackR, trackY - 1.5 - len/2, Math.sin(a)*trackR);
  scene.add(pylon);
}
// train
const trainCars = [];
for (let i = 0; i < 3; i++) {
  const car = new THREE.Group();
  const body = new THREE.Mesh(new THREE.BoxGeometry(6.5, 2.4, 2.4),
    new THREE.MeshStandardMaterial({ color: 0xd9dde3, metalness: 0.4, roughness: 0.4 }));
  body.castShadow = true;
  car.add(body);
  const stripe = new THREE.Mesh(new THREE.BoxGeometry(6.6, 0.5, 2.45),
    new THREE.MeshStandardMaterial({ color: 0xcc2222 }));
  stripe.position.y = -0.4;
  car.add(stripe);
  const win = new THREE.Mesh(new THREE.BoxGeometry(5.8, 0.8, 2.5), windowMat);
  win.position.y = 0.5;
  car.add(win);
  const nose = new THREE.Mesh(new THREE.BoxGeometry(1, 1.6, 2),
    new THREE.MeshStandardMaterial({ color: 0x888888 }));
  nose.position.x = 3.5;
  if (i === 0) car.add(nose);
  scene.add(car);
  trainCars.push(car);
}
let trainAngle = 0;

// ---------------- Cars on streets ----------------
const cars = [];
const carColors = [0xcc3333, 0x3366cc, 0xddaa22, 0x33aa55, 0x9933cc, 0xeeeeee];
for (let i = 0; i < 6; i++) {
  const car = new THREE.Group();
  const body = new THREE.Mesh(new THREE.BoxGeometry(2.6, 0.9, 1.3),
    new THREE.MeshStandardMaterial({ color: carColors[i], roughness: 0.4, metalness: 0.3 }));
  body.position.y = 0.45; body.castShadow = true;
  car.add(body);
  const roof = new THREE.Mesh(new THREE.BoxGeometry(1.4, 0.7, 1.1),
    new THREE.MeshStandardMaterial({ color: 0x222233 }));
  roof.position.y = 1.15;
  car.add(roof);
  const alongX = i < 3;
  car.position.y = TOP_Y + 0.2;
  scene.add(car);
  cars.push({
    mesh: car, alongX,
    lane: alongX ? (i % 2 ? 1.2 : -1.2) : (i % 2 ? 1.2 : -1.2),
    dir: i % 2 ? 1 : -1,
    speed: 6 + Math.random() * 5,
    pos: Math.random() * 60 - 30
  });
}

// ---------------- Small floating rocks ----------------
const floatRocks = [];
for (let i = 0; i < 14; i++) {
  const rock = new THREE.Mesh(new THREE.IcosahedronGeometry(1 + Math.random()*2.5, 0), rockMat);
  const a = Math.random() * Math.PI * 2;
  const r = 48 + Math.random() * 35;
  rock.position.set(Math.cos(a)*r, -20 + Math.random()*40, Math.sin(a)*r);
  rock.rotation.set(Math.random()*3, Math.random()*3, Math.random()*3);
  rock.castShadow = true;
  scene.add(rock);
  floatRocks.push({ mesh: rock, baseY: rock.position.y, phase: Math.random()*6.28, speed: 0.4 + Math.random()*0.6 });
}

// ---------------- Waterfalls ----------------
const waterfalls = [];
const dropMat = new THREE.PointsMaterial({ color: 0x9fd8ff, size: 0.55, transparent: true, opacity: 0.8 });
function addWaterfall(angle) {
  const N = 260;
  const positions = new Float32Array(N * 3);
  const speeds = new Float32Array(N);
  const ox = Math.cos(angle) * 37, oz = Math.sin(angle) * 37;
  for (let i = 0; i < N; i++) {
    positions[i*3]   = ox + (Math.random()-0.5) * 4;
    positions[i*3+1] = TOP_Y - Math.random() * 40;
    positions[i*3+2] = oz + (Math.random()-0.5) * 4;
    speeds[i] = 12 + Math.random() * 10;
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  const pts = new THREE.Points(geo, dropMat);
  scene.add(pts);
  waterfalls.push({ pts, speeds, ox, oz });
}
[0.6, 2.4, 4.3].forEach(addWaterfall);
// little pool rims at waterfall lips
[0.6, 2.4, 4.3].forEach(a => {
  const pool = new THREE.Mesh(new THREE.CylinderGeometry(3.5, 3.5, 0.4, 10),
    new THREE.MeshStandardMaterial({ color: 0x4fa8d8, roughness: 0.2 }));
  pool.position.set(Math.cos(a)*36, TOP_Y + 0.1, Math.sin(a)*36);
  scene.add(pool);
});

// ---------------- Stars (night only) ----------------
const starGeo = new THREE.BufferGeometry();
const starPos = new Float32Array(900 * 3);
for (let i = 0; i < 900; i++) {
  const a = Math.random()*Math.PI*2, b = Math.acos(Math.random()*2-1), r = 450;
  starPos[i*3]   = r*Math.sin(b)*Math.cos(a);
  starPos[i*3+1] = Math.abs(r*Math.cos(b));
  starPos[i*3+2] = r*Math.sin(b)*Math.sin(a);
}
starGeo.setAttribute('position', new THREE.BufferAttribute(starPos, 3));
const stars = new THREE.Points(starGeo, new THREE.PointsMaterial({ color: 0xffffff, size: 1.4 }));
stars.visible = false;
scene.add(stars);

// ---------------- Day / night toggle ----------------
let isNight = false;
const btn = document.getElementById('ui');
function applyMode() {
  if (isNight) {
    scene.background.set(0x070b1e);
    scene.fog.color.set(0x070b1e);
    hemi.intensity = 0.15;
    sun.intensity = 0.18;
    sun.color.set(0x8899ff);
    lanternMat.emissiveIntensity = 2.6;
    windowMat.emissiveIntensity = 1.3;
    lanternLights.forEach(l => l.intensity = 1.6);
    stars.visible = true;
    btn.textContent = '☀️ Toggle Day';
  } else {
    scene.background.set(0x87ceeb);
    scene.fog.color.set(0x87ceeb);
    hemi.intensity = 0.9;
    sun.intensity = 1.1;
    sun.color.set(0xffffff);
    lanternMat.emissiveIntensity = 0.3;
    windowMat.emissiveIntensity = 0.0;
    lanternLights.forEach(l => l.intensity = 0);
    stars.visible = false;
    btn.textContent = '🌙 Toggle Night';
  }
}
btn.addEventListener('click', () => { isNight = !isNight; applyMode(); });
applyMode();

// ---------------- Animation loop ----------------
const clock = new THREE.Clock();
function animate() {
  requestAnimationFrame(animate);
  const dt = Math.min(clock.getDelta(), 0.05);
  const t = clock.elapsedTime;

  // island gentle float
  island.position.y = Math.sin(t * 0.5) * 0.8;

  // waterfall particles
  waterfalls.forEach(wf => {
    const pos = wf.pts.geometry.attributes.position;
    for (let i = 0; i < wf.speeds.length; i++) {
      let y = pos.getY(i) - wf.speeds[i] * dt;
      if (y < -45) {
        y = TOP_Y;
        pos.setX(i, wf.ox + (Math.random()-0.5)*4);
        pos.setZ(i, wf.oz + (Math.random()-0.5)*4);
      }
      pos.setY(i, y);
    }
    pos.needsUpdate = true;
  });

  // train
  trainAngle += dt * 0.25;
  trainCars.forEach((car, i) => {
    const a = trainAngle - i * 0.13;
    car.position.set(Math.cos(a)*trackR, trackY + 1.6 + island.position.y*0, Math.sin(a)*trackR);
    car.rotation.y = a + Math.PI/2;
  });

  // cars
  cars.forEach(c => {
    c.pos += c.dir * c.speed * dt;
    if (c.pos > 34) c.pos = -34;
    if (c.pos < -34) c.pos = 34;
    if (c.alongX) {
      c.mesh.position.set(c.pos, TOP_Y + 0.2, c.lane);
      c.mesh.rotation.y = c.dir > 0 ? 0 : Math.PI;
    } else {
      c.mesh.position.set(-c.lane, TOP_Y + 0.2, c.pos);
      c.mesh.rotation.y = c.dir > 0 ? -Math.PI/2 : Math.PI/2;
    }
  });

  // floating rocks bob & spin
  floatRocks.forEach(r => {
    r.mesh.position.y = r.baseY + Math.sin(t * r.speed + r.phase) * 2;
    r.mesh.rotation.y += dt * 0.15;
  });

  controls.update();
  renderer.render(scene, camera);
}
animate();

window.addEventListener('resize', () => {
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(innerWidth, innerHeight);
});
</script>
</body>
</html>
```
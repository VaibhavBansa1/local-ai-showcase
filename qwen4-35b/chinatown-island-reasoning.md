The user wants a single HTML file using Three.js from a CDN. OrbitControls is also needed. Can use unpkg's three@0.128.0 and examples/js/controls/OrbitControls.js (non-module script tag). That's the easiest.

Construction: floating island (cylinder/cone with jagged bottom — use cone geometry with vertices randomly displaced), waterfall (animated particle planes, or scrolling material — but textures not allowed; use moving transparent blue boxes or particles), buildings with layered curved roofs (use boxes for walls, roofs from cone or custom curves — "curved" roofs can be approximated with 4-segment cone geometry or slightly curved box; easiest: ConeGeometry with 4 radial segments for pyramid roof, plus upturned corners — can use lathe? Keep it simple: 4-segment cone + slight eave curve with a 2-tier cone). Pagoda: stack of tiers. Paifang gate: pillars + beam + roof caps. Lanterns: red spheres with emissive, hung. Metro train on elevated track: elevated track (torus or ring of pillars + rail), train moves along a circular path. Cars on streets: small boxes moving along street lines. Floating rocks: small displaced dodecahedra bobbing up and down. Day/night toggle: button that switches background, lights, lantern emissive intensity.

Let me write it carefully and compact.

Plan for code structure:
- Scene, camera, renderer, OrbitControls.
- Lights: ambient/hemisphere, directional sun.
- Island: top disc (cylinder, green) + rocky bottom: cone with vertices displaced. Use ConeGeometry(14, 12, 32, 8), rotate to point down, displace vertices with pseudo-random noise based on position. Flat-shaded rock material (MeshStandardMaterial flatShading).
- Grass top: CylinderGeometry(14,14,1.2).
- Street: gray box crossing the top.
- Buildings: function makeBuilding(w,d,floors) — box walls (warm color), roof: use ConeGeometry with 4 segments rotated 45°, scale for wide pyramid, plus 2nd smaller tier for curved look. To fake upturned eaves, add small boxes at corners? Keep it simple: use "curved" roof made from 2 stacked cones with different scales, plus a small ridge. Good enough.
- Pagoda: 5 tiers, each with roof cone, red pillars.
- Paifang: 2 red cylinders, horizontal beams, 3 roof caps.
- Lanterns: sphere geometry, red, emissive; hung from building eaves and along street.
- Waterfall: at edge of island, particle system: Points falling with reset. Also water plane on top? Add small pool. Points with PointsMaterial blue, transparent. Multiple columns.
- Elevated metro: circular track at height about 8, radius about 11: torus for rails + pillars from island. Train: group of 3 boxes moving along the circle, oriented in tangent direction.
- Cars: boxes moving along street (along z-axis at x=0 on top? Streets along x-axis). 2 lanes, different speeds, wrap around.
- Floating rocks: several dodecahedra displaced, orbiting/bobbing.
- Day/night: toggle button; adjust scene.background/fog color, sun light intensity, ambient, lantern emissive, add stars for night (Points).

Stars: create Points with random spherical positions, visible at night.

Animation loop with clock.

Waterfall particles: for each of 3 waterfalls at edge positions, N particles with random offsets; each frame y -= speed; if below threshold reset to top. Store positions in BufferGeometry attributes, update.

Roof curve: to give curved roof, use custom geometry: LatheGeometry can't make 4-sided. Alternative: build roof with BoxGeometry with vertex displacement to lift corners: take BoxGeometry(w, h, d, 4,1,4), displace vertices: corner lift — for each vertex, y += (|x|/hw * |z|/hd)^p * lift. Actually simpler: use a cone with 4 radial segments and scale y, rotate 45° — pyramid roof. Add slight "curve" by pushing edge vertices down? Use a function makeRoof(w, d, h, color): create ConeGeometry(radius, h, 4, 1), radius = Math.sqrt(w*w+d*d)/2... cone is circular base with 4 segments; to make rectangular, scale x/z: set geometry.scale(w/(r*sqrt2)... hmm. ConeGeometry(radius, h, 4): base square with vertices at distance r along axes (vertices at angles 0, 90, 180, 270). Rotating 45° gives corners along diagonals. Instead, create ConeGeometry(1,h,4) then scale x and z independently: vertex at angle 0 is (r,0,0). After 45° rotation, corners at (±r/√2, ±r/√2). So to get width w: r = w/√2... then scale both equally. For rectangle w×d: rotate 45°, then scale x by w/d ratio? After rotation corners at (±r/√2, ±r/√2); want (±w/2, ±d/2): scale x = w/r*√2/... just geometry.scale( (w/√2)/r, 1, (d/√2)/r ) with r=1: scale x = w/√2, z = d/√2. Then add upturned eaves: take segments=1, base vertices are just 4 corners + apex... need edge subdivision to curve. Simpler look: pyramid + smaller cone stack on top = tiered roof, visually good enough. Add ridge with thin box. Acceptable.

Better curved roof trick: create ConeGeometry(r, h, 4, 3) and displace middle ring vertices down slightly to get concave curve. With heightSegments=3 there are intermediate rings; scale middle ring radius outward and drop y? Concave curve: for a vertex at parameter t (y from apex down), want radius larger than linear and y lower? Chinese roof: edge curves up at corners. With cone, corners are already at 4 base vertices; add "upturn" by lifting corners: for vertices with base y, move up proportional to being a corner. With segments=1 the base ring vertices are corners themselves... ConeGeometry(radius, height, radialSegments=4): vertices of base ring are exactly 4 corners (no midpoints between edges). So can lift each corner up: displace base vertices with y += lift. That gives upturned eaves! Also with 4 height segments can curve edges down between... edges between corners are straight lines; OK. Let me do: cone geometry(1, h, 4, 4) rotated 45°, then for each vertex: compute normalized height t = (y + h/2)/h (0 at base). Apply y += lift * t^3 for all base vertices (lift corners more than edges? Base ring vertices are all at corners... with 4 segments, base ring = 4 corner vertices only). Hmm, ConeGeometry vertices: with radialSegments=4 and heightSegments=4, each ring is a square with 4 vertices (corners on the square). So all base vertices are corners. Lifting them all lifts entire base — makes roof edges at eaves rise uniformly, which is fine, plus scale middle rings outward for flare. Let me just do: rotate, then y += 0.35 * (1 - t)^2 * scale... actually the "sag" curve: middle rings between apex and corners — to get concave slope, push middle ring vertices downward... Cone's slope is linear from apex to corners. Chinese roof is concave: near apex is steep, near eaves is shallow. Achieve by scaling ring radius: r(t) linear in cone. Want more radius near bottom: adjust: for each vertex with t (0 at apex, 1 at base), set new radius = r_cone * (t^0.8)? That widens middle. Simpler: after making cone with heightSegments=3, for each vertex compute t = distance from apex fraction, and set y = -h * t^0.7 (drops slowly at first? no, want y drop slow near apex and fast... concave means: dy/dr steeper near apex). y = -h * (t^1.4)? Then middle rings get higher (less drop) → surface is convex... Let me think: straight line from apex (0,0) to base (R,-h). Concave roof profile (like shallow dip): curve is below straight line near mid? Chinese roof: slope steep near ridge, shallow at eave — profile is like y = -h * t^0.6 (drops fast then flattens)? At t=0 slope infinite — that's like a cone tip, weird. Actually eaves curve up at tips (corners) and roof surface itself is concave viewed from side: descending steeply, then leveling out to eave, then upturn. So y(t): at small t, steep descent; at t→1, flatten: y = -h * t^0.7 with t^0.7 having large slope near 0. Hmm, derivative of t^0.7 at t→0 is infinite. t^0.8 better? Derivative 0.8 t^-0.2 → still infinite. Use y = -h*(t - a*t(1-t))? Simpler: y = -h * (1-(1-t)^1.6): at t=0 slope h*1.6, at t=1 slope 0. That's convex downward — good (steep top, shallow bottom). And corner upturn handled by lifting corners.

Implementation: geometry = ConeGeometry(1, h, 4, 5); rotate Y by 45°? Base vertices at angles 0/90/180/270 → corners on x/z axes. Scale x to w/√2... wait, corners at (±1, 0), (0, ±1) after no rotation, radius 1. For rectangular roof with width w (x) and depth d (z): scale x = w/2, z = d/2 directly on those corner vertices (corners at (±1,0,0) scale to (±w/2,0,0); (0,0,±1) to (0,0,±d/2)). But edges of square between corners become straight lines in scaled space — fine. Then apply profile: for each vertex, t = (apexY - y)/h, where apex at y=+h/2 in cone local, base at -h/2. Compute t=(0.5 - y/h). Then y_new = 0.5h - h*(1-(1-t)^1.6). Then corner upturn: corner vertices are those with |x|=w/2 or |z|=d/2 at base... all base ring vertices are corners. But intermediate ring vertices are on the straight edge (midpoints). Upturn should mainly be at corners: factor = max(|x|/(w/2), |z|/(d/2)) — at corners =1, at edge midpoints =0.6? For square, corner point (w/2, d/2)... wait, corners of scaled square are (±w/2, 0) and (0,±d/2)? No! Cone's base ring with 4 segments has 4 vertices at (r,0),(0,r),(-r,0),(0,-r). Scaled: (w/2,0),(0,d/2),(-w/2,0),(0,-d/2). These 4 points form a diamond (rhombus) not a rectangle! Edges connect (w/2,0) to (0,d/2). So the roof is a diamond footprint. To get rectangular footprint with eaves extending past walls in 4 directions, diamond is actually rotated 45° relative to walls. Solution: rotate cone 45° so corners point along diagonals → then footprint is square rotated 45°, edges parallel to... corners on diagonals, edges parallel to x/z axes. Edge midpoint at (±(w/2+d/2)/2...). Hmm.

Alternative: make the roof as 2 overlapping cones? Or just accept diamond roof rotated 45° relative to building walls — Chinese buildings often have hipped roofs; diamond orientation looks weird.

Simpler: keep pyramid (4-seg cone, rotated 45°) with base diagonal aligned to... building width w: rotate cone 45°, corners at (±r/√2, ±r/√2). Scale x,z: r=1, corners at (0.707,0.707). Scale x = (w/2)/0.707, z = (d/2)/0.707. Then footprint = square with corners matching building corners, edges parallel to walls. Yes! That works: rotateY(45°), then scale x by w/(√2), z by d/(√2) — corners at (±w/2, ±d/2). Edges: line from (w/2,d/2) to (w/2,-d/2) — parallel to z-axis. Good. Then profile adjustment with heightSegments=4, and corner upturn factor based on (|x|/(w/2))*(|z|/(d/2))? At corner both are max → 1; at edge midpoint one is max, other 0 → product 0. Use max? Upturn at eave center vs corner: real roof upturns at corners. With product, only corners lift. But with heightSegments=4, base ring is only 4 vertices (corners) — no vertices at edge midpoints on base ring, so entire base ring lifts uniformly. Edges between adjacent corners (straight lines from (w/2,d/2) to (w/2,-d/2)) — after lifting both corners by same amount, edge stays straight. Hmm, that lifts entire eave uniformly, losing corner upturn. Need edge subdivision: with radialSegments=4 can't subdivide edge.

Trick: use ConeGeometry with more radial segments? Then footprint is polygon (e.g., 8 sides), not square. Alternative: build roof geometry manually — BoxGeometry(w, small, d, 6,1,6) as slab for roof, displace: y += curve based on distance from center for sag, plus corner lift. A slab roof with thickness actually looks nice for low-poly Chinese roof. But no pyramid apex...

Honestly for a stylized scene, simple stacked cones (pyramids) with a slight lift look great. Let me do: for each roof tier: ConeGeometry(1, h, 4, 1) rotated 45°, scaled; plus small box under eaves? Keep simple, add upturn by lifting base ring slightly and scaling outward. It'll look like a pagoda roof. Good enough — the requirements say "layered curved roofs" — approximate curve with 2-3 stacked cones with flares (each tier: bigger cone below smaller one, creating layered look). Let me make a small vertex tweak: for cone with heightSegments=2, middle ring vertex (at half height, on the straight edge) — move outward? For concavity: push middle ring up and outward → creates bulge. Let me just do: cone(1, h, 4, 2); for each vertex with t=0.5 (middle ring), y += h*0.15 (lift middle ring to make roof edge curve down from apex... wait, lifting middle ring makes profile convex upward (tent shape with sagging?). Profile apex→middle→base: if middle is lifted relative to linear, then surface near eave is shallower → concave. Yes: linear y_mid = -h/2 + h/2... apex at +h/2, middle at 0, base at -h/2 (linear). Lift middle to +0.12h → profile steep near base, shallow near apex — that's convex (mushroom-ish). Wrong direction. Chinese: steep near apex, flattens near eave, corners turn up. So want middle ring to be lower than linear (drop faster from apex), then base ring lifts at corners. Lower middle: y_mid = -0.15h. And base corners: with heightSegments=2, base ring is only 4 corner vertices — lifting them lifts entire edge straight. Well, edges from corner to corner: lift base corners by +0.18h and lower middle ring to -0.12h: surface from apex steeply down to below-linear middle, then up to lifted eave — that's actually the concave upturned profile! Great, cheap approximation.

makeRoof(w, d, h, color):
```
const g = new THREE.ConeGeometry(1, h, 4, 2);
g.rotateY(Math.PI/4);
const pos = g.attributes.position;
for i: y = pos.getY(i); t = y/h + 0.5; // 1 at apex, 0 at base
if t===0.5 (middle): y = -0.12*h → set.
if t===0: y = 0.18*h.
then scale x,z: sx=(w/2)/ (Math.SQRT1_2) ... vertices after rotateY45 have x=±r/√2, r=1 → 0.7071. scale factor fx = (w/2)/0.7071, fz=(d/2)/0.7071. But only for base and middle ring x/z? Apex is x=0 unaffected. Middle ring x=±0.7071*f... uniform scaling fine.
g.scale(fx, 1, fz) — but after changing y, scaling x,z independent is fine.
computeVertexNormals; material flatShading.
```
Wait, base y after lift = 0.18h, above cone's base; that's fine.

Building: walls (box, color), maybe windows skip; add roof tiers. Pagoda: 5 tiers with decreasing size, each: small cylinder body + big roof; finial at top.

Waterfall: choose 3 angles; particles falling from rim (r=13.5) from y=0 to y=-16. Each waterfall: Points with ~120 particles, each has angle, radius, offset, speed. Update: y decreases; reset. Also water pool at top near waterfall: small blue box. Mist: skip.

Metro track: circle radius 11, height 7 above ground (ground y=0.6 top). Track: torus radius 11 tube 0.15, y=7. Supports: cylinders every 45° from ground to track. Train: 3 cars, each a box + roof, positioned along circle at parameter θ, θ_i = θ - i*0.15 (angular offset), position (R cos, 7.3, R sin), rotationY = -θ (tangent orientation). Cars face tangent direction: tangent = (-sinθ, 0, cosθ); rotationY = -θ + something. Box length along tangent: rotate car by rotationY = -(θ) + π/2? Let me compute: default car length along x-axis. Tangent direction at angle θ is (-sinθ, 0, cosθ). Angle of that direction from +x axis: atan2(cosθ... rotation around Y: a point rotated by angle a goes... to orient +x axis to direction (dx,dz), rotationY = atan2(-dz? ) In three, rotationY = α maps +x to (cosα, 0, -sinα). Want (cosα, -sinα) = (-sinθ, cosθ) → cosα = -sinθ, sinα = -cosθ → α = θ + π... check: cos(θ+π)=-cosθ no. Try α = -θ - π/2: cos = cos(θ+π/2) = -sinθ ✓; sin(α) = -sin(θ+π/2) = -cosθ, need sinα = -cosθ ✓. So rotationY = -θ - π/2. Hmm let me verify: rotationY(α) maps (1,0,0) to (cosα, 0, -sinα). Yes. So α = -(θ + π/2)? cos(θ+π/2)=-sinθ, -sin(α)= -(-sin(θ+π/2)) = sin(θ+π/2)=cosθ ✓ and cos α = cos(θ+π/2) = -sinθ ✓. So rotationY = -(θ+π/2). Good.

Cars on street: street along x-axis at z=0, width 3, on top y=0.65. Cars move with z-offset ±0.8, wrap at x=±13. Simple boxes with wheels? Just box + cabin.

Lanterns: red sphere, emissive; group; string (thin cylinder). Hung under eaves of buildings and along street on pillars? Simplify: string from paifang and along street on poles. Lantern material: shared MeshStandardMaterial red emissive; at night increase emissiveIntensity. Keep reference to lanternMat to change emissiveIntensity.

Paifang: at x = -10 on street? Street along x from -13 to 13; gate at x=8 spanning street: 2 red pillars (cylinders h=6) at z=±2.2, crossbeam box, small roof above (makeRoof), plaque box.

Floating rocks: 8 dodecahedrons displaced, random orbit radius 16-22, y -2..4, slow bob + rotate.

Day/night: state flag. Day: background 0x87ceeb, fog, sun intensity 1.1, ambient 0.6, hemisphere; night: background 0x0a0e2a, sun 0.15 blueish, ambient 0.15, lanterns glow, stars visible, window lights? Skip windows.

Stars: 400 random points on sphere radius 150, PointsMaterial white size 0.7, visible=false initially.

Also island underside point light? Skip.

Camera: position (28, 16, 28), controls target (0, 2, 0). Enable damping.

Let me write the code. Use three@0.128.0 from unpkg:
<script src="https://unpkg.com/three@0.128.0/build/three.min.js"></script>
<script src="https://unpkg.com/three@0.128.0/examples/js/controls/OrbitControls.js"></script>

Renderer with antialias, shadows optional — shadows add cost; enable basic shadow from sun on island top. Keep shadows on: directional light castShadow with reasonable bounds. Meshes receiveShadow. Fine.

Island rocky bottom: ConeGeometry(13.5, 14, 24, 6), translate to y = -7.5 (tip at -14.5?) cone centered; rotate to point down: rotateX(π) or just create with ConeGeometry pointing up; rotate PI on X so tip is down. Then displace vertices radially with pseudo-noise: for each vertex, r factor = 1 + 0.15*sin(...)*random-like. Use deterministic pseudo-noise: n = fract of sin. Displace x,z outward proportional to noise, y jitter. Then computeVertexNormals with flatShading material — flatShading works with non-indexed? MeshStandardMaterial flatShading works in shader with derivatives; fine.

Also add trees? Not required. Skip for size, maybe few simple trees (cone + cylinder) — cheap nice touch. Add 5 trees.

Waterfall update: store per-particle data array.

Let me write the final HTML.

Building placement: several buildings around center avoiding street along x-axis (|z|<2.5) and pagoda at (-6, z=-6)? Pagoda tall at (-5, 0, -6). Buildings: (2,0,-6), (7,0,5), (-2,0,6), (-9,0,5)... gate at (10, 0, 0)? Track circle radius 11 passes near edges; buildings inside r<9. Track supports at radius 11 on rim — buildings shouldn't intersect: keep buildings within r<8.5, pagoda at (-5,-6) r=7.8 OK. Track pillars might collide with gate at x=10? Gate at x=9, pillars at z=±2.2, r≈9.3; supports every 30° at r=11 — check angles near 0 (x=11, z=0): supports at (11,0) — gate beam at x=9 extends to z ±3, fine.

Street: box from x -12..12? Island radius 13.5, street length 24, width 3.2, y top 0.65+0.05. Add dashed centerline? Skip.

Cars: 4, colors, 2 per direction, y=0.85, length 1.6.

Lantern positions: under gate roof (2), along street on poles at x=-10,-4,4,10 with z=±2.6: poles are cylinders h 3, lantern hanging from arm. Simpler: lanterns floating hanging from building eaves. Let me do street lantern poles: pole + short arm + lantern.

Night toggle also changes fog color.

Writing code:

```html
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>Floating Chinatown Island</title>
<style> body{margin:0;overflow:hidden} #ui{position:fixed;top:12px;left:12px;z-index:1} button{...} </style>
</head>
<body>
<div id="ui"><button id="toggle">🌙 Night</button><div style="color:#fff;font-family:sans-serif;font-size:12px;text-shadow:...">drag to rotate • scroll to zoom</div></div>
<script src=...></script>
<script>
...
</script>
</body></html>
```

Let me flesh out JS details.

Seeded pseudo-random: use mulberry32.

Noise for rocks: function noise3(x,y,z)=sin(x*1.7+y*2.3)*cos(z*1.9+x)*... enough.

Rock geometry:
```
const rockGeo = new THREE.ConeGeometry(13.5, 14, 24, 6);
rockGeo.rotateX(Math.PI); // tip down? Cone tip is +y; rotateX(PI) flips tip to -y. Then translate so base at y=0: after rotation, base at y=+7 (was -7)... cone originally: base at -h/2=-7, apex at +7. After rotateX(PI): apex at -7, base at +7. Translate y -= 7 → base at 0, apex at -14.
```
Displacement: for each vertex, skip base ring? Displace all except those with y>−0.5 slightly. Use radial displacement:
```
const p=geo.attributes.position;
for(i){ x,y,z; if(y > -0.1) continue; const ang=Math.atan2(z,x); const n = Math.sin(ang*5 + y*0.9)*0.5 + Math.sin(ang*11 - y*1.7)*0.5; const f = 1 + 0.12*n*( (y)/-14 ... ) 
```
Simpler: scale factor s = 1 + 0.18*n where n in [-1,1], apply to x,z scaled by depth factor d=(-y)/14 (more displacement deeper? or less). Also add y jitter. Also scale x,z overall by (1 - 0.0) for jaggedness. Then flatShading with computeVertexNormals.

Top grass: CylinderGeometry(13.6, 13.4, 1.4, 24) at y=-0.3 (top at 0.4?). Let me put top surface at y=0: cylinder center at y=-0.7, height 1.4 → top at 0. Rocky base at y=0 downward. Good: buildings at y=0.

Waterfall positions: angles 0.6, 2.5, 4.4 rad, radius ~12.8, top y=-0.2. Particles: each has base pos (x0, y, z0) with slight outward drift. Count per fall 150. PointsMaterial color 0x7fd4ff, size 0.35, transparent opacity 0.8. Update y -= speed*dt; if y < -18 reset to y0 (randomized). Also small pool disk on rim.

Metro: trackY=7, R=11. Rail: TorusGeometry(11, 0.12, 8, 60) rotated flat (rotateX(PI/2)), plus 2nd torus offset? One torus + a beam: use flat box ring? One torus + thin cylinder ring (open-ended cylinder r 11, h 0.3?) Simple: 2 toruses at z-offset ±0.5? Offset in radius: torus radius 10.6 and 11.4 tube 0.1, plus deck: use flat ring — Mesh(new THREE.CylinderGeometry? openEnded ring not possible). Use THREE.RingGeometry rotated flat, double-sided — deck. Deck: RingGeometry(10.4, 11.6, 64) rotateX(-PI/2), material gray, DoubleSide. Rails at r=10.7 and 11.3, tube 0.08, y=7.25. Supports: at angles k*PI/4, cylinder r0.3 from 0 to 7.2, at r=11. Plus small cross-beam box.

Train: speed θ += dt*0.25. Cars: 3, each group: body box(1.4, 1.2, 2.6) yellow/red, roof, windows? Just body + darker top. Spacing angle 0.16.

Street cars: y=0.35 (body center), street top y=0.05? Street box height 0.1, y=0.05, top at 0.1. Car body y=0.45, cabin.

Lanterns: makeLantern(): group: sphere r0.35 scale y 0.8, material lanternMat (shared, red, emissive 0xff2200, intensity 0.4 day / 2 night), top/bottom small gold cylinders, string. Add to scene at positions.

Pagoda: base at (-5,0,-6): 5 tiers: each tier: body cylinder (radius 1.6-0.25*i... decreasing) red/dark, roof makeRoof(w=3.6-0.4i, h=1.0), y stacking. Finial: small sphere stack.

Building makeBuilding(w,d,h,color): box wall + dark trim + roof tiers (2 tiers): main roof makeRoof(w+1.2, d+1.2, 1.2) at top, and smaller upper floor + roof for tiered look. Windows: add small emissive boxes? Add window plane as thin box on front — optional; adds charm at night with emissive material. Keep: windowMat emissive yellow, intensity varies at night. Add a few windows per building.

Paifang at (9,0,0): pillars: cylinder r0.25 h5.5 at z=±2.4, red; crossbeam: box(0.4,0.5,6) y=5; 2nd beam y=4.2; roof: makeRoof(6.5, 1.4, 0.9) at y=5.6; plus small central roof above at higher position? Classic paifang: 3 roofs (center higher). Add central roof makeRoof(2.6,1.6,0.9) at y=6.4 with small pillars? Keep: center roof at y=6.3 above middle span; plaque box gold at center y=4.6.

Trees: cylinder trunk + 2 cones dark green.

Floating rocks: 9, DodecahedronGeometry(r,0) displaced randomly, material rock; store base angle/radius/y/speed; update orbits.

Clouds? Skip.

Lighting:
- Hemisphere (sky, ground, 0.5)
- Directional sun (0xfff2dd, 1.0), position (30,40,20), castShadow, shadow camera bounds ±30.
- Ambient handled by hemi.
Night: sun intensity 0.12, color 0x8899ff; hemi intensity 0.12; lanterns emissive 1.6; window emissive 1.2; stars visible.

Toggle function sets isNight, updates all.

Renderer: shadowMap enabled, PCFSoft.

Fog: scene.fog = new THREE.Fog(bg, 60, 220); update color at night.

OK let me write it all. Careful with OrbitControls in 0.128: new THREE.OrbitControls(camera, renderer.domElement).

Waterfall particle data: for each fall f: positions array; store per particle {x0,y,z0,speed,drift}. Update in loop with clock delta.

Let me write the code in final form, moderately compact but readable.

Edge cases: ConeGeometry with heightSegments and modifying y per ring: identify ring by y value. In ConeGeometry(1,h,4,2): rings at y = h/2 (apex), y = h/2 - h/2=0? heightSegments=2: levels at t=0(apex),0.5,1: y = h/2, 0, -h/2. Wait, cone: y from +h/2 to -h/2. Rings: apex at h/2, middle 0, base -h/2. So: y===h/2 apex; y===0 middle; y===-h/2 base corners.

Apply: base corners y = -h/2 + 0.22h = -0.28h; middle y = -0.12h? That's lower than linear 0 → -0.15h. Profile: apex +0.5h → middle -0.15h → base -0.28h. Segment 1 drop 0.65h over half height; segment 2 drop 0.13h. Concave flare.

Then scale x,z: vertices after rotateY(π/4) have base corners at (±0.707,·,±0.707) and middle ring also at (±0.707·? ) middle ring radius 0.5 → x=±0.354, etc. Scale factors fx=(w/2)/0.7071, fz=(d/2)/0.7071. Apex x=0. Then computeVertexNormals.

Roof material: dark red/teal-ish. Use color param.

Also add underside rocks? Enough.

Time to write. I'll aim for complete and correct.

Also gate: make sure street passes through: street along x from -12.5 to 12.5, gate at x=9.

Cars: x wraps within ±12.5.

Train cars orientation rotationY = -(θ+π/2) derived earlier for car's length along x. Let me make car's length along z instead (box depth is long direction); easier: make body box (1.2 wide, 1.1 tall, 2.4 long along z). Then orientation: car's +z axis should map to tangent. rotationY(α) maps (0,0,1) to (sinα, 0, cosα). Want = (-sinθ, 0, cosθ) → sinα = -sinθ, cosα = cosθ → α = -θ.

So car group rotationY = -θ; position (R cosθ, y, R sinθ). Cars offset: θ_i = θ - i*0.14.

OK let me write.

Lantern glow: also add small PointLight for night? Cheap: 4 point lights at lantern poles that toggle. Add 3-4 point lights intensity 0 (day) / 1.2 (night), distance 12. OK.

Window lights: windowMat shared emissive; toggle emissiveIntensity.

Stars: Points.

Final check on CDN URLs (three 0.128.0): https://unpkg.com/three@0.128.0/build/three.min.js and https://unpkg.com/three@0.128.0/examples/js/controls/OrbitControls.js — valid.

Let me write it out.

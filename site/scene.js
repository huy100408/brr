import * as T from 'three';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';
import { makePenguin } from './penguin.js';

const { lerp, clamp, smoothstep: sstep } = T.MathUtils;
const hash = i => { const v = Math.sin(i * 127.1 + 11.7) * 43758.5453; return v - Math.floor(v); };
const mixc = (a, b, t) => '#' + new T.Color(a).lerp(new T.Color(b), t).getHexString();

// One row per chapter. Everything between rows is blended, so scroll position alone decides the picture.
//            hero  hot   boost  fps   junk  ping  land
const KEYS = {
  alt:       [0,    0,    0.55,  1,    1,    1,    0],
  heat:      [0,    1,    0,     0,    0,    0,    0],
  flame:     [0,    0,    1.15,  1.3,  0.62, 0.55, 0],
  wind:      [0.04, 0,    0.85,  1,    0.45, 0.35, 0.06],
  side:      [1,    -1,   1,     -1,   1,    -1,   0],
  spin:      [-0.35, 0.32, -0.3, 0.62, -0.35, 0.4, 0],
  tilt:      [0,    0,    0,     0.6,  0,    0,    0],
  flap:      [0.22, 0.16, 0.1,   0.12, 0.95, 0.7,  0.3],
  goggles:   [0,    0,    1,     1,    1,    1,    0],
  zoom:      [1,    1.06, 1.02,  1,    1.06, 1.02, 0.9],
  low:       [0,    0,    0,     0,    0,    0,    1],
  ear:       [0,    0,    0,     0,    0,    1,    0],
  speed:     [0,    0,    0.6,   1,    0.12, 0.1,  0],
  junk:      [0,    0,    0,     0,    1,    0,    0],
  ping:      [0,    0,    0,     0,    0,    1,    0],
};
export const CHAPTERS = 7;

export function makeScene(canvas, { film = false } = {}) {
  const r = new T.WebGLRenderer({ canvas, antialias: true, alpha: true, preserveDrawingBuffer: film });
  r.toneMapping = T.NeutralToneMapping; r.toneMappingExposure = 1.05;
  r.shadowMap.enabled = true; r.shadowMap.type = T.PCFShadowMap;
  const scene = new T.Scene(), cam = new T.PerspectiveCamera(30, 1, 0.1, 200);
  const pm = new T.PMREMGenerator(r); scene.environment = pm.fromScene(new RoomEnvironment(), 0.04).texture; scene.environmentIntensity = 0.55;
  scene.fog = new T.Fog('#cfeeff', 16, 60);
  const sun = new T.DirectionalLight('#fff', 2.6); sun.position.set(4, 7, 6); sun.castShadow = true; sun.shadow.mapSize.set(1024, 1024); sun.shadow.radius = 6;
  Object.assign(sun.shadow.camera, { left: -4, right: 4, top: 4, bottom: -4, far: 20 }); sun.shadow.bias = -0.0005; sun.shadow.normalBias = 0.03;
  const rim = new T.DirectionalLight('#8fb4ff', 0); rim.position.set(-5, 3, -6); const glow = new T.PointLight('#ff8a3c', 0, 8, 1.6); glow.position.set(0, -0.7, 0.2);
  scene.add(sun, rim, glow);

  const p = makePenguin(); scene.add(p.root);

  // World that stays behind when he takes off
  const world = new T.Group(); scene.add(world);
  const seaMat = new T.MeshStandardMaterial({ color: '#2f8fd8', flatShading: true, roughness: 0.35 });
  const uT = { value: 0 };
  seaMat.onBeforeCompile = s => { s.uniforms.uT = uT; s.vertexShader = 'uniform float uT;\n' + s.vertexShader.replace('#include <begin_vertex>', `vec3 transformed = position;
    transformed.z += .16*sin(position.x*.9+uT*1.1)+.13*sin(position.y*1.1-uT*.9+position.x*.4)+.07*sin((position.x-position.y)*1.9+uT*1.7);`); };
  const sea = new T.Mesh(new T.PlaneGeometry(130, 90, 120, 84), seaMat); sea.rotation.x = -Math.PI / 2; sea.position.set(0, -0.72, -22); world.add(sea);
  const iceMat = new T.MeshPhysicalMaterial({ color: '#a9dcf7', flatShading: true, roughness: 0.25, clearcoat: 0.6 }), snowMat = new T.MeshStandardMaterial({ color: '#ffffff', roughness: 0.9 });
  function rock(rad, h, n, seed, top = 1) {
    const g = new T.CylinderGeometry(rad * top, rad * 0.8, h, n, 2), a = g.attributes.position;
    for (let i = 0; i < a.count; i++) { const an = Math.atan2(a.getZ(i), a.getX(i)), k = 1 + 0.13 * Math.sin(an * 3 + seed) + 0.07 * Math.sin(an * 5 + seed * 2); a.setX(i, a.getX(i) * k); a.setZ(i, a.getZ(i) * k); }
    g.computeVertexNormals(); return g;
  }
  const floe = new T.Group(); world.add(floe);
  const base = new T.Mesh(rock(1.9, 0.7, 22, 1), iceMat); base.position.y = -0.45;
  const top = new T.Mesh(rock(1.93, 0.16, 44, 1, 0.965), snowMat); top.position.y = -0.08; top.receiveShadow = true; base.receiveShadow = true; floe.add(base, top);
  for (let i = 0; i < 9; i++) {
    const g = new T.Group(), h = 1.6 + 3.6 * hash(i), m = new T.Mesh(rock(1.4 + 2 * hash(i + 9), h, 7, i * 2.1, 0.22 + 0.3 * hash(i + 4)), i % 3 ? iceMat : snowMat);
    m.position.y = h / 2 - 1.2; g.add(m); g.position.set((i - 4) * 7.5 + 5 * (hash(i + 20) - 0.5), 0, -17 - 16 * hash(i + 30)); g.rotation.y = i; world.add(g);
  }

  // Clouds stream past in flight
  const cloudMat = new T.MeshStandardMaterial({ color: '#ffffff', roughness: 1 }), ball = new T.IcosahedronGeometry(1, 3);
  const clouds = [...Array(12)].map((_, i) => {
    const g = new T.Group();
    for (let j = 0; j < 5; j++) { const b = new T.Mesh(ball, cloudMat), s = 0.55 + 0.6 * hash(i * 7 + j); b.position.set((j - 2) * 0.72, 0.3 * hash(i + j * 3) - (Math.abs(j - 2) * 0.12), 0.5 * (hash(i * 3 + j) - 0.5)); b.scale.set(s, s * 0.78, s); g.add(b); }
    g.userData = { x: (hash(i + 1) < 0.5 ? -1 : 1) * (4 + 9 * hash(i + 2)), y: hash(i + 3) * 26, z: -5 - 15 * hash(i + 5) }; g.scale.setScalar(0.7 + 0.8 * hash(i + 6)); scene.add(g); return g;
  });
  const points = (n, spread, size, color) => {
    const a = new Float32Array(n * 3); for (let i = 0; i < n; i++) { a[i * 3] = (hash(i) - 0.5) * spread[0]; a[i * 3 + 1] = (hash(i + n) - 0.5) * spread[1]; a[i * 3 + 2] = spread[2] - hash(i + 2 * n) * spread[3]; }
    const c = document.createElement('canvas'); c.width = c.height = 32; const x = c.getContext('2d'); x.fillStyle = '#fff'; x.beginPath(); x.arc(16, 16, 14, 0, 7); x.fill();
    const m = new T.Points(new T.BufferGeometry().setAttribute('position', new T.BufferAttribute(a, 3)), new T.PointsMaterial({ size, color, map: new T.CanvasTexture(c), transparent: true, depthWrite: false, fog: false })); m.frustumCulled = false; scene.add(m); return m;
  };
  const stars = points(420, [90, 56, -28, 20], 0.17, '#ffffff'), snow = points(260, [16, 12, 5, 14], 0.07, '#ffffff');
  const streakMat = new T.MeshBasicMaterial({ color: '#ffffff', transparent: true, fog: false }), streaks = [...Array(26)].map((_, i) => { const m = new T.Mesh(new T.CapsuleGeometry(0.018, 1.9, 3, 6), streakMat); m.userData = { x: (hash(i + 70) - 0.5) * 17, y: hash(i + 80) * 18, z: -1 - 8 * hash(i + 90) }; scene.add(m); return m; });

  // Launch smoke
  const smokeMat = new T.MeshStandardMaterial({ color: '#ffffff', roughness: 1 }), smoke = [...Array(26)].map(() => { const m = new T.Mesh(ball, smokeMat); scene.add(m); return m; });

  // Junk to blast
  const label = (t, bg) => { const c = document.createElement('canvas'); c.width = c.height = 256; const x = c.getContext('2d'); x.fillStyle = bg; x.fillRect(0, 0, 256, 256); x.fillStyle = '#1b2450'; x.textAlign = 'center'; x.font = '900 48px Nunito, ui-rounded, sans-serif'; const w = t.split(' '); w.forEach((l, i) => x.fillText(l, 128, 144 + (i - (w.length - 1) / 2) * 52)); const tx = new T.CanvasTexture(c); tx.colorSpace = T.SRGBColorSpace; tx.anisotropy = 8; return tx; };
  const junk = ['Old caches', 'npm', 'Xcode builds', 'Logs', 'pip', 'Phone support', 'App caches', 'Installers'].map((t, i) => {
    const m = new T.Mesh(new T.BoxGeometry(0.72, 0.72, 0.72, 2, 2, 2), new T.MeshPhysicalMaterial({ map: label(t, ['#bfe6fb', '#ffd58a', '#f9b3c3', '#ffffff'][i % 4]), roughness: 0.4, clearcoat: 0.4 }));
    m.userData = { a: i / 8 * Math.PI * 2, popped: Infinity }; scene.add(m); return m;
  });
  const rings = [...Array(4)].map(() => { const m = new T.Mesh(new T.TorusGeometry(1, 0.022, 10, 90), new T.MeshBasicMaterial({ color: '#8fe3ff', transparent: true, depthWrite: false, fog: false })); scene.add(m); return m; });

  const key = (n, s) => { const k = KEYS[n], i = clamp(Math.floor(s), 0, CHAPTERS - 2), f = clamp(s - i, 0, 1); return lerp(k[i], k[i + 1], sstep(f, 0.12, 0.88)); };
  const size = new T.Vector2(); let W = 1, H = 1;
  function resize(w, h, dpr) { W = w; H = h; r.setPixelRatio(dpr); r.setSize(w, h, false); cam.aspect = w / h; cam.updateProjectionMatrix(); }

  // st: { s: chapter position, t: seconds, look:{x,y}, poke: seconds since, spin: user spin, hold: 0..1, clear: junk cleared 0..1 }
  function draw(st) {
    const { s, t } = st, K = n => key(n, s), alt = K('alt'), heat = K('heat'), speed = K('speed');
    const tall = W / H < 0.85, side = K('side');
    // Takeoff happens between chapter 1 and 2, the landing between 5 and 6
    const lift = clamp((s - 1.25) / 0.75, 0, 1), crouch = sstep(s, 1.08, 1.28) * (1 - sstep(s, 1.3, 1.42)), land = clamp((s - 5.72) / 0.28, 0, 1);
    const air = sstep(alt, 0.02, 0.3), bump = land > 0 && land < 1 ? Math.exp(-4 * land) * Math.cos(land * 13) * sstep(land, 0, 0.05) : 0;
    const hop = st.poke < 0.55 ? Math.sin(Math.PI * st.poke / 0.55) : 0, thud = st.poke >= 0.55 && st.poke < 1.3 ? Math.exp(-7 * (st.poke - 0.55)) * Math.cos(16 * (st.poke - 0.55)) : 0;
    const hold = st.hold, breathe = Math.sin(t * 2) * 0.008 * (1 - air);
    const flame = Math.max(K('flame') * (s < 2 ? sstep(s, 1.2, 1.4) : 1) * (s > 5 ? 1 - sstep(s, 5.55, 5.8) : 1), hold * 1.1);
    p.pose({
      squash: 0.16 * crouch + 0.2 * bump + 0.13 * thud + breathe - 0.09 * sstep(lift, 0.05, 0.3) * (1 - sstep(lift, 0.5, 1)) - 0.05 * hop - 0.05 * hold,
      lean: Math.sin(t * 1.3) * 0.05 * air - side * 0.05 * air + crouch * Math.sin(t * 70) * 0.012, tilt: K('tilt'),
      flap: K('flap') + hop * 1.3 + hold * 0.8 + air * 0.1 * Math.sin(t * 4.5) + 0.02 * Math.sin(t * 2) + (s > 5.2 && s < 5.8 ? 0.8 * Math.abs(Math.sin(t * 16)) * sstep(s, 5.2, 5.4) : 0),
      ear: K('ear'), flame, wind: Math.max(K('wind'), hold * 0.6), heat, look: st.look, goggles: s < 2 ? sstep(s, 1.04, 1.24) : K('goggles'), mouth: Math.max(sstep(heat, 0.5, 0.9) * (0.7 + 0.3 * Math.sin(t * 7)), hop, hold, 0.7 * sstep(speed, 0.6, 1)),
      blink: t % 3.7 < 0.12,
    }, t);
    const dist = (tall ? 13.6 : 10.4) / K('zoom'), half = Math.tan(cam.fov / 2 * Math.PI / 180) * dist, shift = tall ? 0 : side * half * cam.aspect * 0.42;
    const roll = K('tilt');
    p.root.position.set(shift, hop * 0.55 + hold * 0.9 + air * Math.sin(t * 2.1) * 0.09 + roll * 0.35, 0);
    p.root.rotation.y = K('spin') + st.spin + st.look.x * 0.2 * (1 - roll); p.root.rotation.x = st.look.y * 0.06; p.root.visible = !st.hide;
    const centre = tall ? 1.0 : 1.0 + K('low') * half * 0.36;
    // Tall screens slide the picture up to make room for text. Moving the camera down would put it under the waves.
    if (tall) cam.setViewOffset(W, H, 0, (0.42 + 0.1 * K('low')) * H / 2, W, H); else cam.clearViewOffset(); cam.position.set(0, centre + 0.45, dist); cam.lookAt(0, centre, 0);

    const drop = alt * alt * 60; world.position.y = -drop; world.visible = drop < 34;
    floe.position.set(shift, Math.sin(t * 1.2) * 0.03 - bump * 0.18, 0); floe.scale.setScalar(1 - 0.36 * heat); floe.rotation.y = Math.sin(t * 0.3) * 0.03;
    p.root.position.y += floe.position.y * (1 - air); uT.value = t;
    sun.target = p.root; sun.position.set(shift + 4, 7, 6);

    const night = sstep(alt, 0.25, 0.95);
    const skyTop = mixc(mixc('#7cc9f7', '#ff8a4c', heat), '#0e1040', night), skyLow = mixc(mixc('#dff4ff', '#ffd9a0', heat), '#4a47b0', night);
    scene.fog.color.set(skyLow); seaMat.color.set(mixc('#2f8fd8', '#ee8f80', heat)); sun.color.set(mixc('#ffffff', '#ffd0a0', heat)); sun.intensity = lerp(2.6, 1.7, night);
    rim.intensity = night * 3.2; glow.intensity = flame * 9; glow.position.set(shift, p.root.position.y - 0.6, 0.3);
    cloudMat.color.set(mixc('#ffffff', '#5f58bd', night));

    const run = st.run;
    for (const c of clouds) { const u = c.userData, y = ((u.y - run * 5 + alt * -18) % 26 + 26) % 26 - 9; c.position.set(u.x + Math.sin(t * 0.1 + u.y) * 0.5, y + 3 * (1 - air), u.z); c.visible = air > 0.02 || y > 1; }
    stars.material.opacity = night; stars.rotation.z = s * 0.05; snow.material.opacity = 0.9 * (1 - night) * (1 - sstep(heat, 0.1, 0.5)); snow.visible = snow.material.opacity > 0.01;
    snow.position.set(Math.sin(t * 0.3) * 0.5, -((t * 0.45) % 2.4), 0);
    streakMat.opacity = (tall ? 0.28 : 0.5) * sstep(speed, 0.25, 1); for (const m of streaks) { const u = m.userData; m.visible = streakMat.opacity > 0.01; m.position.set(shift + u.x * 0.42, ((u.y - run * 24) % 18 + 18) % 18 - 8, u.z); m.scale.y = 0.5 + speed; }

    const sm = s < 3 ? (s - 1.24) / 0.7 : -1;
    smoke.forEach((m, i) => { const a = clamp(sm * 1.5 - hash(i) * 0.35, 0, 1), an = i / 26 * Math.PI * 2, d = 0.4 + 2.3 * Math.sqrt(a) * (0.6 + 0.5 * hash(i + 3)); m.visible = a > 0.01 && a < 0.99; m.position.set(shift + Math.cos(an) * d, -drop + 0.12 + 0.55 * a * hash(i + 5), Math.sin(an) * d * 0.8); m.scale.setScalar(0.62 * Math.sin(Math.PI * Math.pow(a, 0.6)) * (0.6 + 0.6 * hash(i + 8)) + 0.001); });

    const jk = K('junk');
    junk.forEach((m, i) => {
      const u = m.userData, gone = clamp((st.t - u.popped) / 0.45, 0, 1), auto = sstep(st.clear, i / 9, i / 9 + 0.12), k = sstep(jk, i * 0.05, 0.6 + i * 0.05) * (1 - Math.max(gone, auto));
      const a = u.a + t * 0.22, out = 1.95 + 0.25 * Math.sin(i * 2.4) + 2.2 * Math.max(gone, auto) + (1 - jk) * 3;
      m.visible = k > 0.01; m.scale.setScalar(k * (tall ? 0.72 : 1) * (1 + 0.5 * Math.sin(Math.PI * gone))); m.position.set(shift + Math.cos(a) * out * (tall ? 0.62 : 1.12), 1.15 + Math.sin(i * 2.4) * (tall ? 0.75 : 0.5) - Math.max(0, Math.sin(a)) * 1.25, Math.sin(a) * out * 0.75); m.rotation.set(0.25 * Math.sin(t * 0.7 + i), 0.5 * Math.sin(t * 0.5 + i * 2) + gone * 5, 0.12 * Math.sin(t + i));
    });
    const pg = K('ping'); rings.forEach((m, i) => { const c = (t * 0.42 + i / 4) % 1; m.visible = pg > 0.02; m.material.opacity = pg * (1 - c) * 0.9; m.scale.setScalar(0.7 + c * 2.6); m.position.set(shift, 1.0, -0.4); });
    r.render(scene, cam);
    return { skyTop, skyLow, night };
  }
  const ray = new T.Raycaster();
  function pick(x, y) { // -1..1
    ray.setFromCamera(new T.Vector2(x, y), cam);
    const hit = ray.intersectObjects([...junk.filter(m => m.visible), p.body])[0]?.object;
    return !hit ? null : hit === p.body ? 'penguin' : hit;
  }
  return { draw, resize, pick, junk, renderer: r };
}

// The penguin, built from code. No model file to download.
import * as T from 'three';

const NAVY = '#1b2450', FLIP = '#2b3a74', BEAK = '#ffa726', BERRY = '#e0345a', WHITE = '#f8fbff';
const vinyl = (color, o = {}) => new T.MeshPhysicalMaterial({ color, roughness: 0.42, clearcoat: 0.5, clearcoatRoughness: 0.35, ...o });
const mesh = (geo, mat, x = 0, y = 0, z = 0) => { const m = new T.Mesh(geo, mat); m.position.set(x, y, z); m.castShadow = true; return m; };

const profile = new T.SplineCurve([[0, 0], [0.42, 0.02], [0.65, 0.17], [0.735, 0.5], [0.69, 0.9], [0.6, 1.22], [0.555, 1.5], [0.45, 1.77], [0.25, 1.94], [0, 2]].map(p => new T.Vector2(...p)));

function bodyMaterial() {
  const m = vinyl(NAVY);
  // Belly, face and cheeks are painted by position, so the edges stay sharp at any size.
  m.onBeforeCompile = s => {
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vP;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvP = position;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
      varying vec3 vP;
      float blob(vec2 c, vec2 r) { float d = length((vP.xy - c) / r) - 1.; float w = fwidth(d) + .002; return 1. - smoothstep(-w, w, d); }`)
      .replace('#include <color_fragment>', `#include <color_fragment>
      if (vP.z > 0.) {
        float w = max(blob(vec2(0., .6), vec2(.5, .53)), max(blob(vec2(-.205, 1.42), vec2(.265, .29)), blob(vec2(.205, 1.42), vec2(.265, .29))));
        diffuseColor.rgb = mix(diffuseColor.rgb, vec3(.94, .97, 1.), w);
        float c = max(blob(vec2(-.37, 1.25), vec2(.085, .055)), blob(vec2(.37, 1.25), vec2(.085, .055)));
        diffuseColor.rgb = mix(diffuseColor.rgb, vec3(1., .3, .36), c * .75);
      }`);
  };
  return m;
}

export function makePenguin() {
  const root = new T.Group(), rig = new T.Group();       // rig squashes and leans around the feet
  root.add(rig);
  const body = mesh(new T.LatheGeometry(profile.getPoints(72), 96, Math.PI), bodyMaterial());
  body.scale.z = 0.94; rig.add(body);

  const eyes = [-1, 1].map(s => {
    const e = new T.Group(); e.position.set(s * 0.185, 1.45, 0.475); e.rotation.y = s * 0.33;
    const b = mesh(new T.SphereGeometry(0.082, 32, 24), new T.MeshPhysicalMaterial({ color: '#0b1026', roughness: 0.12, clearcoat: 1 })); b.scale.set(1, 1.25, 0.55);
    const shine = new T.MeshBasicMaterial({ color: '#fff' });
    e.add(b, mesh(new T.SphereGeometry(0.026, 16, 12), shine, 0.028, 0.042, 0.04), mesh(new T.SphereGeometry(0.012, 12, 8), shine, -0.026, -0.03, 0.043));
    rig.add(e); return e;
  });
  const beak = new T.Group(); beak.position.set(0, 1.29, 0.5); rig.add(beak);
  const up = mesh(new T.SphereGeometry(1, 32, 20), vinyl(BEAK), 0, 0.012, 0.03); up.scale.set(0.145, 0.07, 0.17);
  const jaw = mesh(new T.SphereGeometry(1, 32, 20), vinyl('#f08a12'), 0, -0.02, 0.01); jaw.scale.set(0.11, 0.055, 0.13);
  beak.add(up, jaw);

  const flips = [-1, 1].map(s => {
    const p = new T.Group(); p.position.set(s * 0.6, 1.13, 0.02);
    const f = mesh(new T.SphereGeometry(1, 32, 24), vinyl(FLIP), s * 0.04, -0.36, 0); f.scale.set(0.11, 0.46, 0.25); p.add(f); rig.add(p); return p;
  });
  const feet = [-1, 1].map(s => {
    const g = new T.Group(); g.position.set(s * 0.29, 0.05, 0.16);
    for (const a of [-0.38, 0, 0.38]) { const t = mesh(new T.SphereGeometry(1, 20, 14), vinyl(BEAK), Math.sin(a) * 0.17, 0, 0.16 + Math.cos(a) * 0.06); t.scale.set(0.11, 0.07, 0.23); t.rotation.y = a; g.add(t); }
    rig.add(g); return g;
  });

  const scarfMat = vinyl(BERRY, { roughness: 0.85, clearcoat: 0 });
  const scarf = mesh(new T.TorusGeometry(0.585, 0.115, 20, 64), scarfMat, 0, 1.07, 0); scarf.rotation.x = Math.PI / 2; scarf.scale.set(1.02, 0.97, 0.95); rig.add(scarf);
  const knot = mesh(new T.SphereGeometry(0.135, 24, 16), scarfMat, 0.36, 1.05, 0.5); rig.add(knot);
  const tailPts = [0, 1, 2, 3, 4].map(() => new T.Vector3()), tailCurve = new T.CatmullRomCurve3(tailPts);
  const tail = mesh(new T.BufferGeometry(), scarfMat); tail.frustumCulled = false; rig.add(tail);

  const pack = new T.Group(); rig.add(pack);
  const flames = [];
  for (const s of [-1, 1]) {
    const g = new T.Group(); g.position.set(s * 0.68, 0.9, -0.4); pack.add(g);
    g.add(mesh(new T.CapsuleGeometry(0.2, 0.56, 12, 32), vinyl(WHITE, { roughness: 0.25 })));
    const band = mesh(new T.CylinderGeometry(0.207, 0.207, 0.1, 40), vinyl(BEAK), 0, 0.02, 0);
    const cap = mesh(new T.SphereGeometry(0.205, 32, 16, 0, Math.PI * 2, 0, Math.PI / 2), vinyl(BERRY), 0, 0.285, 0);
    const nozzle = mesh(new T.CylinderGeometry(0.1, 0.17, 0.16, 32), vinyl('#46548c', { metalness: 0.4 }), 0, -0.53, 0);
    g.add(band, cap, nozzle);
    const f = new T.Group(); f.position.y = -0.6; g.add(f);
    const drop = new T.LatheGeometry(new T.SplineCurve([[0, 0.02], [0.13, 0], [0.17, -0.22], [0.1, -0.62], [0, -1]].map(p => new T.Vector2(...p))).getPoints(28), 24);
    [['#ff5a1f', 1, 0.92], ['#ffb52e', 0.68, 0.95], ['#fffbe8', 0.36, 1]].forEach(([c, k, o], i) => {
      const m = new T.Mesh(drop, new T.MeshBasicMaterial({ color: c, transparent: true, opacity: o, depthWrite: false, side: T.DoubleSide, toneMapped: false })); m.scale.setScalar(k); m.renderOrder = 5 + i; f.add(m);
    });
    flames.push(f);
  }

  const goggles = new T.Group(); rig.add(goggles);
  const strap = mesh(new T.TorusGeometry(0.505, 0.035, 12, 64), vinyl('#46548c'), 0, 1.68, 0); strap.rotation.x = Math.PI / 2 - 0.12; goggles.add(strap);
  for (const s of [-1, 1]) {
    const g = new T.Group(); g.position.set(s * 0.19, 1.735, 0.42); g.rotation.set(-0.42, s * 0.34, 0);
    g.add(mesh(new T.TorusGeometry(0.155, 0.045, 16, 48), vinyl(BEAK)));
    g.add(mesh(new T.SphereGeometry(0.15, 32, 16, 0, Math.PI * 2, 0, Math.PI / 2).rotateX(Math.PI / 2).scale(1, 1, 0.35), new T.MeshPhysicalMaterial({ color: '#9fdcff', roughness: 0.05, clearcoat: 1, metalness: 0.15 })));
    goggles.add(g);
  }
  const sweat = [[-0.5, 1.72, 0.3], [0.52, 1.66, 0.28], [0.3, 1.9, 0.3]].map(p => { const m = mesh(new T.SphereGeometry(0.055, 16, 12), new T.MeshPhysicalMaterial({ color: '#6cc6ff', roughness: 0.05, clearcoat: 1 }), ...p); m.castShadow = false; m.userData.home = p; rig.add(m); return m; });

  // o: { squash, lean, tilt, flap, flame, wind, heat, look:{x,y}, blink, goggles, mouth }
  function pose(o, t) {
    rig.scale.set(1 + o.squash * 0.55, 1 - o.squash, 1 + o.squash * 0.55);
    rig.rotation.set(o.tilt, 0, o.lean);
    flips.forEach((f, i) => { const s = i ? 1 : -1; const up = i ? o.ear : 0; f.rotation.set(o.wind * 0.35 * (1 - up), 0, s * (o.flap + up * (1.75 + 0.06 * Math.sin(t * 3)))); });
    eyes.forEach((e, i) => {
      e.position.x = (i ? 1 : -1) * 0.185 + o.look.x * 0.045; e.position.y = 1.45 - o.look.y * 0.045;
      e.scale.y = o.blink ? 0.12 : 1 - 0.62 * T.MathUtils.smoothstep(o.heat, 0.55, 0.95);
    });
    jaw.position.y = -0.02 - o.mouth * 0.075; jaw.rotation.x = o.mouth * 0.5;
    feet.forEach((f, i) => { f.rotation.x = o.wind * (0.9 + 0.12 * Math.sin(t * 9 + i * 2)); });
    flames.forEach((f, i) => { f.visible = o.flame > 0.02; const k = 0.88 + 0.12 * Math.sin(t * 43 + i * 2) + 0.06 * Math.sin(t * 71); f.scale.set(0.75 + 0.3 * o.flame, Math.max(0.01, o.flame * k * 1.15), 0.75 + 0.3 * o.flame); });
    goggles.visible = o.goggles > 0.01; const gs = Math.min(1, 0.5 + o.goggles); goggles.scale.setScalar(gs); goggles.position.y = 1.7 * (1 - gs) + (1 - o.goggles) * 0.75;
    const w = o.wind, sway = Math.sin(t * (2.2 + 7 * w)) * (0.05 + 0.08 * w), sway2 = Math.sin(t * (2.2 + 7 * w) - 1.4) * (0.05 + 0.14 * w);
    const mix = T.MathUtils.lerp;
    tailPts[0].set(0.37, 1.04, 0.53);
    tailPts[1].set(mix(0.42, 0.62, w), mix(0.86, 0.98, w), mix(0.64, 0.5, w));
    tailPts[2].set(mix(0.45, 0.9, w) + sway * 0.6, mix(0.68, 0.98, w) + sway * w, mix(0.69, 0.25, w));
    tailPts[3].set(mix(0.47, 1.18, w) + sway, mix(0.5, 0.94, w) + sway * w * 1.6, mix(0.71, -0.05, w));
    tailPts[4].set(mix(0.49, 1.44, w) + sway2, mix(0.34, 0.92, w) + sway2 * w * 1.6, mix(0.7, -0.32, w));
    tail.geometry.dispose(); tail.geometry = new T.TubeGeometry(tailCurve, 22, 0.085, 10, false);
    sweat.forEach((d, i) => { const c = (t * 0.6 + i * 0.37) % 1, k = T.MathUtils.smoothstep(o.heat, 0.45, 0.7) * Math.sin(Math.PI * c); d.visible = k > 0.02; d.scale.set(k, k * 1.4, k); d.position.y = d.userData.home[1] + 0.12 - c * 0.5; });
  }
  return { root, body, pose };
}

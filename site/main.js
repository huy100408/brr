import { makeScene, CHAPTERS } from './scene.js';

const $ = q => document.querySelector(q), canvas = $('canvas'), root = document.documentElement;
const film = new URLSearchParams(location.search).has('film'), still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));

let scene;
try { await document.fonts.load('900 48px Nunito'); scene = makeScene(canvas, { film }); } catch (e) { console.warn('3D is off:', e.message); root.classList.add('flat'); }

if (scene && film) {
  // Frame-by-frame rendering for the video: the picture depends only on what's passed in.
  root.classList.add('film');
  window.film = (st, w, h) => { scene.resize(w, h, 1); const c = scene.draw({ look: { x: 0, y: 0 }, poke: 99, spin: 0, hold: 0, clear: 0, run: st.t, ...st }); document.body.style.background = `linear-gradient(${c.skyTop}, ${c.skyLow}) fixed`; };
  window.ready = true;
} else if (scene) {
  const parts = [...document.querySelectorAll('section')];
  let stops = [], s = 0, run = 0, last = 0, poke = -99, spin = 0, spinV = 0, hold = 0, down = null, clear = 0, look = { x: 0, y: 0 }, aim = { x: 0, y: 0 }, popped = 0;
  const measure = () => {
    const max = root.scrollHeight - innerHeight;
    stops = parts.map((p, i) => i === 0 ? 0 : i === parts.length - 1 ? max : Math.min(max, p.offsetTop + p.offsetHeight / 2 - innerHeight / 2));
    scene.resize(innerWidth, innerHeight, Math.min(devicePixelRatio, innerWidth < 700 ? 1.75 : 2));
  };
  const chapter = y => { let i = 0; while (i < CHAPTERS - 2 && y > stops[i + 1]) i++; return i + clamp((y - stops[i]) / (stops[i + 1] - stops[i] || 1)); };
  addEventListener('resize', measure); new ResizeObserver(measure).observe(document.body); measure(); s = chapter(scrollY);

  const at = e => ({ x: e.clientX / innerWidth * 2 - 1, y: e.clientY / innerHeight * 2 - 1 });
  addEventListener('pointermove', e => {
    aim = at(e);
    if (down) { const dx = e.clientX - down.x; if (Math.abs(dx) > 4) down.moved = true; if (down.moved) { spinV = dx * 0.011 - down.dx; spin += spinV; down.dx = dx * 0.011; } }
    else if (e.pointerType === 'mouse' && e.target === canvas) canvas.style.cursor = scene.pick(aim.x, -aim.y) ? 'grab' : '';
  });
  canvas.addEventListener('pointerdown', e => {
    const p = at(e), hit = scene.pick(p.x, -p.y);
    if (hit === 'penguin') { down = { x: e.clientX, dx: 0, t: performance.now() }; canvas.style.cursor = 'grabbing'; }
    else if (hit) { hit.userData.popped = performance.now() / 1000; popped++; $('#popped').textContent = popped < 8 ? `${popped} of 8 gone` : 'All clean'; }
  });
  const up = () => { if (down && !down.moved && performance.now() - down.t < 260) poke = performance.now(); down = null; canvas.style.cursor = ''; };
  addEventListener('pointerup', up); addEventListener('pointercancel', up);

  const fps = $('#fps'), temp = $('#temp');
  function frame(ms) {
    const dt = Math.min(0.05, (ms - last) / 1000 || 0); last = ms;
    if (!document.hidden) {
      const want = chapter(scrollY); s += (want - s) * (still ? 1 : 1 - Math.exp(-dt * 7));
      for (const k of ['x', 'y']) look[k] += (aim[k] - look[k]) * (1 - Math.exp(-dt * 6));
      hold += ((down && !down.moved && ms - down.t > 260 ? 1 : 0) - hold) * (1 - Math.exp(-dt * 5));
      if (!down) { spin += spinV; spinV *= Math.exp(-dt * 3); spin -= Math.round(spin / (2 * Math.PI)) * 2 * Math.PI * (1 - Math.exp(-dt * 2)); if (Math.abs(spinV) < 0.002) spin *= Math.exp(-dt * 1.6); }
      run += dt * (still ? 0 : 0.35 + 1.3 * clamp(1 - Math.abs(s - 3)));
      const c = scene.draw({ s, t: still ? 1 : ms / 1000, look: still ? { x: 0, y: 0 } : look, poke: (ms - poke) / 1000, spin, hold, clear, run });
      document.body.style.background = `linear-gradient(${c.skyTop}, ${c.skyLow}) fixed`;
      root.classList.toggle('night', c.night > 0.5);
      fps.textContent = Math.round(60 + 84 * clamp((s - 2.35) / 0.55));
      temp.textContent = Math.round(47 + 48 * clamp(s / 0.9)) + '°C';
      parts.forEach((p, i) => { p.firstElementChild.style.opacity = still ? 1 : 1 - clamp((Math.abs(s - i) - 0.2) / 0.1); });
    }
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame); root.classList.add('ready');
}

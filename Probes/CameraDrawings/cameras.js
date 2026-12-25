const C = { ink:'#1c130b', saddle:'#5d3a19', umber:'#745e4a', clay:'#b97d50', sand:'#e6cfae', paper:'#f4efe8', gold:'#e2ab58', coral:'#d9653b' };

/* ---------- sinks ---------- */
const f1 = n => Math.round(n * 10) / 10;
class SvgSink {
  constructor() { this.o = []; this.n = 0; this.id = 'k' + Math.random().toString(36).slice(2, 7); }
  fill(d, c) { this.o.push(`<path d="${d}" fill="${c}"/>`); }
  push(x, y, sx, sy, r) { this.o.push(`<g transform="translate(${f1(x)} ${f1(y)}) rotate(${r}) scale(${sx} ${sy})">`); }
  clip(d) { const i = this.id + this.n++; this.o.push(`<clipPath id="${i}"><path d="${d}"/></clipPath><g clip-path="url(#${i})">`); }
  pop() { this.o.push('</g>'); }
  text(t, x, y, z, o) { this.o.push(`<text x="${x}" y="${y}" text-anchor="${o.a || 'middle'}" font-family="${o.f.replace(/"/g, "'")}" font-weight="${o.b || 400}" font-size="${z}" letter-spacing="${o.ls || 0}" fill="${o.c}" ${o.s ? `stroke="${o.s}" stroke-width="${o.sw}" stroke-linejoin="round" paint-order="stroke"` : ''}>${t}</text>`); }
  toString() { return this.o.join(''); }
}
class CanvasSink {
  constructor(ctx) { this.c = ctx; }
  fill(d, c) { this.c.fillStyle = c; this.c.fill(new Path2D(d)); }
  push(x, y, sx, sy, r) { this.c.save(); this.c.translate(x, y); this.c.rotate(r * Math.PI / 180); this.c.scale(sx, sy); }
  clip(d) { this.c.save(); this.c.clip(new Path2D(d)); }
  pop() { this.c.restore(); }
  text(t, x, y, z, o) { const c = this.c; c.font = `${o.b || 400} ${z}px ${o.f}`; c.letterSpacing = (o.ls || 0) + 'px'; c.textAlign = o.a || 'center'; c.lineJoin = 'round'; if (o.s) { c.strokeStyle = o.s; c.lineWidth = o.sw; c.strokeText(t, x, y); } c.fillStyle = o.c; c.fillText(t, x, y); }
}

/* ---------- ink engine ---------- */
let G = null, LWM = 1, SEED = 1, AUTO = 0;
const begin = (sink, seed = 1) => { G = sink; LWM = 1; SEED = seed; AUTO = 0; return sink; };
const hash = n => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
const noise = t => { const i = Math.floor(t), f = t - i, u = f * f * (3 - 2 * f); return hash(i) * (1 - u) + hash(i + 1) * u; };

/* points: [x, y] is smooth, [x, y, 1] is a sharp corner. Returns runs of samples split at corners. */
function trace(pts, closed, seed) {
  const n = pts.length, segs = closed ? n : n - 1, runs = []; let run = [];
  const at = i => closed ? pts[(i + n) % n] : pts[Math.max(0, Math.min(n - 1, i))];
  const tan = i => { const p = at(i); if (p[2]) return [0, 0]; const a = at(i - 1), b = at(i + 1); return [(b[0] - a[0]) / 5.4, (b[1] - a[1]) / 5.4]; };
  for (let i = 0; i < segs; i++) {
    const p = at(i), q = at(i + 1), tp = tan(i), tq = tan(i + 1);
    const c1 = [p[0] + tp[0], p[1] + tp[1]], c2 = [q[0] - tq[0], q[1] - tq[1]];
    const len = Math.hypot(q[0] - p[0], q[1] - p[1]), st = Math.max(6, Math.min(34, Math.ceil(len / 9)));
    if (p[2] && run.length > 1) { runs.push(run); run = []; }
    for (let k = run.length ? 1 : 0; k <= st; k++) {
      const t = k / st, m = 1 - t;
      let x = m*m*m*p[0] + 3*m*m*t*c1[0] + 3*m*t*t*c2[0] + t*t*t*q[0], y = m*m*m*p[1] + 3*m*m*t*c1[1] + 3*m*t*t*c2[1] + t*t*t*q[1];
      run.push([x, y]);
    }
  }
  if (run.length) runs.push(run);
  if (closed && !pts[0][2] && runs.length > 1) { const last = runs.pop(); runs[0] = last.concat(runs[0].slice(1)); }
  const wob = 1.1 * LWM; let k = 0;
  for (const r of runs) for (const p of r) { p[0] += (noise(p[1] / 38 + seed * 7.3 + p[0] / 90) - .5) * wob * 2; p[1] += (noise(p[0] / 38 + seed * 3.1 + 50 + p[1] / 90) - .5) * wob * 2; k++; }
  return runs;
}
const dOf = (runs, closed) => 'M' + runs.flat().map(p => f1(p[0]) + ' ' + f1(p[1])).join('L') + (closed ? 'Z' : '');
function ribbon(run, w, seed, sign, taper, loop) {
  const L = [], R = [], n = run.length; let s = 0; const tot = run.reduce((a, p, i) => i ? a + Math.hypot(p[0] - run[i-1][0], p[1] - run[i-1][1]) : 0, 0) || 1; let first, last;
  for (let i = 0; i < n; i++) {
    const a = run[i ? i - 1 : loop ? n - 2 : 0], b = run[i < n - 1 ? i + 1 : loop ? 1 : n - 1], p = run[i];
    if (i) s += Math.hypot(p[0] - run[i-1][0], p[1] - run[i-1][1]);
    let dx = b[0] - a[0], dy = b[1] - a[1]; const l = Math.hypot(dx, dy) || 1; dx /= l; dy /= l;
    const nx = dy, ny = -dx, lit = sign ? Math.max(0, (nx * .55 + ny * .83) * sign) : .3;
    let q = w * (.56 + .42 * lit + .34 * noise(s / (46 * LWM) + seed * 11.7));
    if (taper) q *= Math.pow(Math.sin(Math.PI * Math.min(1, Math.max(0, .06 + .9 * s / tot))), taper);
    if (i === 0) first = q; last = q;
    L.push([p[0] + nx * q / 2, p[1] + ny * q / 2]); R.push([p[0] - nx * q / 2, p[1] - ny * q / 2]);
  }
  const j = a => a.map(p => f1(p[0]) + ' ' + f1(p[1])).join('L');
  G.fill(loop ? `M${j(L)}ZM${j(R.reverse())}Z` : `M${j(L)}L${j(R.reverse())}Z`, G.lineColor || C.ink);
  return loop || taper ? '' : [[run[0], first], [run[n-1], last]].map(([p, q]) => { const r = f1(q / 2); return `M${f1(p[0] - r)} ${f1(p[1])}a${r} ${r} 0 1 0 ${2*r} 0a${r} ${r} 0 1 0 ${-2*r} 0`; }).join('');
}
/* shape: fill plus brush outline. opts: c fill, w line width (0 none), in: drawn clipped inside, lc line colour */
function sh(pts, o = {}) {
  const seed = SEED * 17 + AUTO++, runs = trace(pts, true, seed), d = dOf(runs, true), w = (o.w ?? 7) * LWM;
  if (o.c) G.fill(d, o.c);
  if (o.in) { const keep = AUTO; G.clip(d); o.in(); G.pop(); AUTO = keep + 40; }
  if (w) {
    const all = runs.flat(); let A = 0; all.forEach((p, i) => { const q = all[(i + 1) % all.length]; A += p[0] * q[1] - q[0] * p[1]; });
    const old = G.lineColor; G.lineColor = o.lc; const smooth = !pts.some(p => p[2]);
    const caps = runs.map((r, i) => ribbon(r, w, seed + i * 3, A > 0 ? 1 : -1, 0, smooth)).join('');
    if (caps) G.fill(caps, o.lc || C.ink); G.lineColor = old;
  }
}
/* open brush line, tapered at both ends by default */
function ln(pts, w = 6, c = C.ink, taper = .5) {
  const seed = SEED * 17 + AUTO++, runs = trace(pts, false, seed), old = G.lineColor; G.lineColor = c;
  const one = runs.length === 1, caps = runs.map((r, i) => ribbon(r, w * LWM, seed + i * 5, 0, one ? taper : 0)).join(''); if (caps) G.fill(caps, c); G.lineColor = old;
}
const el = (x, y, rx, ry = rx, o = {}) => sh([...Array(12)].map((_, i) => { const a = i / 12 * 2 * Math.PI; return [x + rx * Math.cos(a), y + ry * Math.sin(a)]; }), o);
const bx = (x, y, w, h, o = {}) => sh([[x, y, 1], [x + w, y, 1], [x + w, y + h, 1], [x, y + h, 1]], o);
const rb = (x, y, w, h, r, o = {}) => sh([[x + r, y, 1], [x + w - r, y, 1], [x + w - r * .29, y + r * .29], [x + w, y + r, 1], [x + w, y + h - r, 1], [x + w - r * .29, y + h - r * .29], [x + w - r, y + h, 1], [x + r, y + h, 1], [x + r * .29, y + h - r * .29], [x, y + h - r, 1], [x, y + r, 1], [x + r * .29, y + r * .29]], o);
const pg = (a, o = {}) => sh(a.map(p => [p[0], p[1], 1]), o);
function at(x, y, s, fn, r = 0, flip = 1) { const k = LWM; LWM = k / Math.pow(s, .55); G.push(x, y, s * flip, s, r); fn(); G.pop(); LWM = k; }

/* ---------- the five cameras. generic designs, no brands. each about 240 wide, centred on 0,0 ---------- */
const lens = (x, y, r, ring = C.umber) => { el(x, y, r, r, { c: C.ink, w: 6 }); el(x, y, r * .78, r * .78, { c: ring, w: 4 }); el(x, y, r * .52, r * .52, { c: C.ink, w: 0 }); sh([[x - r * .34, y - r * .06], [x - r * .18, y - r * .36], [x + r * .06, y - r * .34], [x - r * .14, y - r * .14]], { c: C.gold, w: 0 }); };
function camDisposable() {
  rb(-122, -66, 244, 138, 14, { c: C.coral, w: 9, in: () => { bx(-130, 26, 260, 60, { c: C.saddle, w: 0 }); pg([[-130, 26], [-130, -4], [130, 12], [130, 30]], { c: C.gold, w: 0 }); } });
  ln([[-120, -3], [120, 12]], 5, C.ink, .05); ln([[-120, 27], [120, 29]], 5, C.ink, .05);
  rb(-104, -52, 66, 42, 6, { c: C.paper, w: 7, in: () => { for (let x = -96; x < -38; x += 13) ln([[x, -56], [x, -8]], 3.5, C.umber, 0); } });
  rb(36, -54, 48, 30, 5, { c: C.ink, w: 6 }); pg([[44, -48], [60, -48], [50, -32], [42, -32]], { c: C.sand, w: 0 });
  lens(8, 24, 36, C.sand); el(98, -78, 15, 9, { c: C.gold, w: 6 }); el(-106, -72, 18, 9, { c: C.umber, w: 6 }); for (const i of [-1, 0, 1]) ln([[-106 + i * 8, -80], [-106 + i * 8, -64]], 3, C.ink, 0);
}
function camInstant(print = 0) {
  pg([[-108, 98], [108, 98], [126, 126], [-126, 126]], { c: C.umber, w: 8 });
  if (print) { pg([[-76, 104], [76, 104], [84, 104 + 176 * print], [-84, 104 + 176 * print]], { c: C.paper, w: 7 }); if (print > .5) pg([[-62, 116], [62, 116], [67, 116 + 118 * print], [-67, 116 + 118 * print]], { c: C.gold, w: 5 }); }
  sh([[-112, 98, 1], [-104, -40, 1], [-70, -96], [-40, -104, 1], [48, -104, 1], [74, -96], [104, -40, 1], [112, 98, 1]], { c: C.sand, w: 9, in: () => sh([[60, -120, 1], [130, -120, 1], [130, 110, 1], [76, 110, 1], [84, 10]], { c: C.umber, w: 0 }) });
  ln([[-105, -38], [105, -38]], 6, C.ink, .05); lens(-4, 22, 48, C.saddle);
  rb(-72, -88, 74, 36, 6, { c: C.gold, w: 6 }); for (let x = -60; x < 0; x += 15) ln([[x, -86], [x, -54]], 3.5, C.ink, 0);
  rb(26, -86, 38, 32, 6, { c: C.ink, w: 6 }); el(84, -6, 13, 13, { c: C.coral, w: 6 }); bx(-86, 80, 172, 12, { c: C.ink, w: 3 });
}
function cam66() {
  pg([[-64, -78], [-84, -168], [84, -168], [64, -78]], { c: C.umber, w: 8, in: () => pg([[-40, -78], [-52, -150], [52, -150], [40, -78]], { c: C.ink, w: 0 }) }); pg([[-64, -78], [-84, -168], [-52, -150], [-40, -78]], { c: C.saddle, w: 6 });
  bx(-92, -80, 184, 176, { c: C.umber, w: 9, in: () => { bx(-100, -56, 200, 128, { c: C.ink, w: 0 }); pg([[60, -90], [100, -90], [100, 110], [70, 110]], { c: C.saddle, w: 0 }); } });
  ln([[-90, -56], [90, -56]], 5, C.sand, .05); ln([[-90, 74], [90, 74]], 5, C.sand, .05);
  el(0, 8, 70, 70, { c: C.umber, w: 8 }); for (let i = 0; i < 22; i++) { const a = i / 22 * 6.283; ln([[60 * Math.cos(a), 8 + 60 * Math.sin(a)], [70 * Math.cos(a), 8 + 70 * Math.sin(a)]], 5, C.ink, 0); }
  lens(0, 8, 54, C.sand);
  rb(92, -18, 20, 44, 4, { c: C.sand, w: 6 }); ln([[112, 4, 1], [132, 4, 1], [132, 40, 1]], 9, C.ink, 0); el(132, 46, 10, 10, { c: C.sand, w: 5 }); el(-104, -34, 12, 20, { c: C.sand, w: 6 });
}
function camSuper8() {
  sh([[-6, 44, 1], [46, 44, 1], [58, 100], [66, 154, 1], [14, 160, 1], [0, 100]], { c: C.ink, w: 8 }); for (const y of [74, 96, 118]) ln([[14, y], [50, y - 3]], 4, C.umber, .1);
  sh([[-28, 46, 1], [-12, 46, 1], [-14, 78, 1], [-26, 70, 1]], { c: C.coral, w: 6 });
  rb(-62, -62, 172, 112, 18, { c: C.sand, w: 9, in: () => { bx(-70, 14, 200, 50, { c: C.umber, w: 0 }); } });
  ln([[-60, 14], [108, 14]], 5, C.ink, .05); el(38, -22, 25, 25, { c: C.paper, w: 6 }); el(38, -22, 6, 6, { c: C.ink, w: 0 }); for (let i = 0; i < 3; i++) { const a = i * 2.09 + .5; el(38 + 15 * Math.cos(a), -22 + 15 * Math.sin(a), 5, 5, { c: C.ink, w: 0 }); }
  bx(-104, -44, 44, 72, { c: C.umber, w: 8 }); bx(-132, -52, 30, 88, { c: C.ink, w: 7 }); ln([[-124, -46], [-124, 28]], 5, C.umber, .1); ln([[-93, -40], [-93, 24]], 4); ln([[-80, -40], [-80, 24]], 4);
  rb(-30, -88, 118, 26, 8, { c: C.saddle, w: 7 }); rb(88, -90, 36, 32, 6, { c: C.ink, w: 6 }); el(-40, -40, 8, 8, { c: C.coral, w: 4 });
}
function cam16() {
  sh([[-34, -104, 1], [-20, -132], [70, -132], [84, -104, 1], [66, -104, 1], [58, -116], [-10, -116], [-18, -104, 1]], { c: C.ink, w: 6 });
  sh([[-70, -100, 1], [74, -100, 1], [112, -76], [118, 0], [112, 88], [74, 104, 1], [-70, 104, 1]], { c: C.saddle, w: 9, in: () => sh([[74, -110, 1], [130, -110, 1], [130, 120, 1], [20, 120, 1], [88, 60]], { c: C.ink, w: 0 }) });
  el(30, 4, 58, 58, { c: C.umber, w: 7 }); ln([[-6, 4], [66, 4]], 6, C.ink, .1); el(30, 4, 14, 14, { c: C.sand, w: 5 });
  el(88, 62, 12, 12, { c: C.sand, w: 5 }); ln([[88, 62, 1], [118, 80, 1], [132, 66, 1]], 9, C.sand, 0);
  bx(-88, -64, 22, 140, { c: C.umber, w: 7 });
  bx(-128, -58, 42, 34, { c: C.sand, w: 7 }); bx(-152, -16, 66, 44, { c: C.ink, w: 7 }); bx(-116, 36, 30, 30, { c: C.sand, w: 7 }); ln([[-134, -12], [-134, 24]], 5, C.gold, .1); ln([[-116, -52], [-116, -28]], 4);
  bx(-60, -118, 100, 18, { c: C.umber, w: 6 }); el(-44, 82, 8, 8, { c: C.coral, w: 4 });
}
const CAMS = { disposable: camDisposable, instant: camInstant, medium: cam66, super8: camSuper8, cinema: cam16 };


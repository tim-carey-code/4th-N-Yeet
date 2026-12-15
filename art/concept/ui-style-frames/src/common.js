// Shared data and helpers for the Haymaker UI style frames (mock-ups only).
const LINE_Y = 40;
const FORM = { WR1: [10, LINE_Y], C: [50, LINE_Y], G: [40, LINE_Y], SL: [66, LINE_Y + 3], WR2: [90, LINE_Y], QB: [50, LINE_Y + 9], HB: [50, LINE_Y + 18] };

// Each play: name, carrier path (hot), other paths. Coordinates in a 100 x 64 box, offense moving up.
const PLAYS = [
  { name: "IRON DIVE", hot: [[50, 58], [46, 44], [46, 14]], routes: [[[10, 40], [10, 26]], [[90, 40], [90, 26]], [[66, 43], [58, 36]]] },
  { name: "TOSS CRACK", hot: [[50, 58], [78, 54], [90, 30], [90, 10]], routes: [[[90, 40], [72, 34]], [[66, 43], [80, 34]], [[10, 40], [24, 22]]] },
  { name: "COUNTER CRUSH", hot: [[50, 58], [58, 54], [36, 44], [30, 12]], routes: [[[40, 40], [30, 36]], [[66, 43], [52, 34]], [[90, 40], [86, 22]]] },
  { name: "WALL RIDE", hot: [[50, 58], [20, 50], [3, 36], [3, 8]], routes: [[[10, 40], [22, 30]], [[40, 40], [26, 38]], [[90, 40], [80, 18]]] },
  { name: "QB KEEPER", hot: [[50, 49], [60, 42], [64, 12]], hotFrom: "QB", routes: [[[50, 58], [30, 50]], [[66, 43], [74, 30]], [[90, 40], [90, 18]]] },
  { name: "STRETCH LEFT", hot: [[50, 58], [26, 52], [18, 40], [16, 10]], routes: [[[40, 40], [28, 36]], [[10, 40], [16, 28]], [[66, 43], [54, 36]]] },
  { name: "DRAW BOMB", hot: [[50, 58], [50, 54], [54, 42], [56, 10]], routes: [[[10, 40], [10, 12]], [[90, 40], [90, 12]], [[66, 43], [66, 22]]] },
  { name: "PITCH N DITCH", hot: [[50, 58], [82, 58], [94, 40], [94, 8]], routes: [[[66, 43], [84, 38]], [[90, 40], [74, 28]], [[10, 40], [20, 20]]] },
  { name: "BULLDOZER", hot: [[50, 58], [52, 46], [52, 10]], routes: [[[40, 40], [44, 30]], [[66, 43], [56, 30]], [[10, 40], [10, 28]]] },
];

function pts(p) { return p.map(q => q.join(",")).join(" "); }

function playSVG(play, o) {
  const c = Object.assign({ dot: "#fff", ring: "#000", route: "#fff", hot: "#ff0", line: "rgba(255,255,255,.25)", sw: 2.4, hsw: 4 }, o || {});
  let s = `<svg viewBox="0 0 100 64" preserveAspectRatio="xMidYMid meet"><defs><marker id="ah${c.id}" viewBox="0 0 10 10" refX="5" refY="5" markerWidth="4" markerHeight="4" orient="auto-start-reverse"><path d="M0 0 L10 5 L0 10 z" fill="${c.route}"/></marker><marker id="hh${c.id}" viewBox="0 0 10 10" refX="5" refY="5" markerWidth="3.2" markerHeight="3.2" orient="auto-start-reverse"><path d="M0 0 L10 5 L0 10 z" fill="${c.hot}"/></marker></defs>`;
  s += `<line x1="2" y1="${LINE_Y - 3.5}" x2="98" y2="${LINE_Y - 3.5}" stroke="${c.line}" stroke-width="1" stroke-dasharray="3 2"/>`;
  for (const r of play.routes) s += `<polyline points="${pts(r)}" fill="none" stroke="${c.route}" stroke-width="${c.sw}" stroke-linejoin="round" stroke-linecap="round" marker-end="url(#ah${c.id})"/>`;
  s += `<polyline points="${pts(play.hot)}" fill="none" stroke="${c.hot}" stroke-width="${c.hsw}" stroke-linejoin="round" stroke-linecap="round" marker-end="url(#hh${c.id})"/>`;
  for (const k in FORM) {
    const [x, y] = FORM[k];
    s += `<circle cx="${x}" cy="${y}" r="3.6" fill="${c.dot}" stroke="${c.ring}" stroke-width="1.4"/>`;
  }
  return s + "</svg>";
}

function glyph(letter, cls) { return `<span class="glyph g-${letter.toLowerCase()} ${cls || ""}">${letter}</span>`; }

function fillPlays(selIndex, colors) {
  document.querySelectorAll(".plays").forEach((el, gi) => {
    el.innerHTML = PLAYS.map((p, i) => `<div class="card${i === selIndex ? " sel" : ""}"><div class="art">${playSVG(p, Object.assign({ id: gi + "_" + i }, i === selIndex && colors.sel ? colors.sel : colors))}</div><div class="name">${p.name}</div></div>`).join("");
  });
  document.querySelectorAll("[data-glyph]").forEach(el => { el.innerHTML = glyph(el.dataset.glyph) + el.innerHTML; });
}

// Seeded random so frames render the same every time.
let _seed = 7;
function rnd() { _seed = (_seed * 16807) % 2147483647; return (_seed - 1) / 2147483646; }
// Torn-paper clip path: jagged top and bottom (and optionally sides).
function torn(el, amp) {
  amp = amp || 4; const p = [];
  for (let x = 0; x <= 100; x += 2.5) p.push(`${x}% ${rnd() * amp}px`);
  for (let y = 0; y <= 100; y += 20) p.push(`calc(100% - ${rnd() * amp}px) ${y}%`);
  for (let x = 100; x >= 0; x -= 2.5) p.push(`${x}% calc(100% - ${rnd() * amp}px)`);
  for (let y = 100; y >= 0; y -= 20) p.push(`${rnd() * amp}px ${y}%`);
  el.style.clipPath = `polygon(${p.join(",")})`;
}
function tearAll() { document.querySelectorAll(".torn").forEach(e => torn(e, +e.dataset.amp || 5)); }
// Star burst clip path.
function burst(el, n, inner) {
  n = n || 14; inner = inner || 0.72; const p = [];
  for (let i = 0; i < n * 2; i++) { const a = Math.PI * i / n; const r = (i % 2 ? inner + rnd() * 0.08 : 1) * 50; p.push(`${50 + r * Math.cos(a)}% ${50 + r * Math.sin(a)}%`); }
  el.style.clipPath = `polygon(${p.join(",")})`;
}
function burstAll() { document.querySelectorAll(".burst").forEach(e => burst(e, +e.dataset.n || 14, +e.dataset.inner || 0.72)); }

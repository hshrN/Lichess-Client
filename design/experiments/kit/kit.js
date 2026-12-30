/* Lichess Rapid client: design experiments kit (classic script, no build step).
   Gives every prototype the same tokens, board, keys, wells and screen scaffolding as the Tactile plus design.
   Globals: window.LX. Needs kit/chess.js (window.Chess) loaded first for legal moves.
   URL params every prototype understands:
     ?theme=light|dark   colour scheme (defaults to the system setting)
     ?scene=<id>         which scene to open
     ?still=1            render only the phone, frozen at the scene's key moment (used for the PNG renders)
     ?pieces=porcelain|cburnett   piece drawing (both are Colin M.L. Burnett's set; porcelain adds shading) */
(function () {
  'use strict';
  const LX = (window.LX = {});
  const FILES = 'abcdefgh';
  const P = new URLSearchParams(location.search);
  LX.params = P;
  LX.still = P.has('still');
  LX.reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const me = document.currentScript && document.currentScript.src;
  LX.root = me ? me.replace(/kit\/kit\.js.*$/, '') : '../';
  LX.pieceSet = P.get('pieces') || 'porcelain';
  LX.pieceURL = (code, set) => LX.root + 'assets/pieces/' + (set || LX.pieceSet) + '/' + code + '.svg';
  LX.NAMES = { k: 'king', q: 'queen', r: 'rook', b: 'bishop', n: 'knight', p: 'pawn' };

  // ---------- theme ----------
  LX.setTheme = (t) => { document.documentElement.dataset.theme = t; LX.theme = t; };
  LX.setTheme(P.get('theme') || (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'));

  // ---------- tiny helpers ----------
  LX.esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  LX.el = (html) => { const t = document.createElement('template'); t.innerHTML = html.trim(); return t.content.firstElementChild; };
  LX.sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  LX.fmt = (ms) => {
    if (ms <= 0) return '0:00';
    if (ms < 10000) { const s = ms / 1000; return '0:0' + s.toFixed(1); }
    const s = Math.ceil(ms / 1000), m = Math.floor(s / 60), r = s % 60;
    return m + ':' + String(r).padStart(2, '0');
  };
  LX.slow = 1;   // motion multiplier (prototype slow-motion control)
  LX.haptic = (kind) => { document.dispatchEvent(new CustomEvent('lx-haptic', { detail: kind })); };
  LX.ease = { out: 'cubic-bezier(.2,.8,.2,1)', inOut: 'cubic-bezier(.65,0,.35,1)', spring: 'cubic-bezier(.3,1.35,.5,1)', press: 'cubic-bezier(.3,.7,.4,1)' };

  // ---------- icons (inline stroke SVG, currentColor) ----------
  const IC = {
    back: '<path d="M15 5l-7 7 7 7"/>', fwd: '<path d="M9 5l7 7-7 7"/>', up: '<path d="M5 15l7-7 7 7"/>', down: '<path d="M5 9l7 7 7-7"/>',
    gear: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
    flag: '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>', chat: '<path d="M4 5h16v11H9l-5 4V5z"/>', more: '<circle cx="5" cy="12" r="1.3" fill="currentColor"/><circle cx="12" cy="12" r="1.3" fill="currentColor"/><circle cx="19" cy="12" r="1.3" fill="currentColor"/>',
    plus: '<path d="M12 5v14M5 12h14"/>', x: '<path d="M6 6l12 12M18 6L6 18"/>', check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    arrow: '<path d="M5 12h14M13 6l6 6-6 6"/>', undo: '<path d="M9 14L4 9l5-5"/><path d="M4 9h10a6 6 0 0 1 0 12h-3"/>',
    send: '<path d="M4 12l16-8-6 16-2.5-6.5L4 12z"/>', eye: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.6"/>',
    download: '<path d="M12 4v11M7 10l5 5 5-5M5 20h14"/>', play: '<path d="M8 5l11 7-11 7V5z"/>', pause: '<path d="M8 5v14M16 5v14"/>',
    refresh: '<path d="M20 11a8 8 0 1 0-2.3 5.7"/><path d="M20 4v7h-7"/>', clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
    puzzle: '<path d="M10 4h4v2.2a1.8 1.8 0 1 0 3.6 0V4H20v6h-2.2a1.8 1.8 0 1 0 0 3.6H20V20h-6v-2.2a1.8 1.8 0 1 0-3.6 0V20H4v-6h2.2a1.8 1.8 0 1 0 0-3.6H4V4h6z"/>',
    chip: '<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"/>',
    book: '<path d="M4 5a2 2 0 0 1 2-2h13v16H6a2 2 0 0 0-2 2V5z"/><path d="M4 19a2 2 0 0 1 2-2h13"/>',
    web: '<polygon points="12,3 20.5,8 20.5,16 12,21 3.5,16 3.5,8"/><path d="M12 3v18M3.5 8l17 8M20.5 8l-17 8"/>',
    branch: '<circle cx="6" cy="5" r="2"/><circle cx="6" cy="19" r="2"/><circle cx="18" cy="9" r="2"/><path d="M6 7v10M18 11c0 4-6 3-11.5 6.5"/>',
    hand: '<path d="M8 13V5.5a1.5 1.5 0 0 1 3 0V11m0-1V4.5a1.5 1.5 0 0 1 3 0V11m0-.5V6a1.5 1.5 0 0 1 3 0v8a7 7 0 0 1-7 7h-.5a6 6 0 0 1-4.9-2.6L3 14.5a1.6 1.6 0 0 1 2.5-2L8 15"/>',
    bolt: '<path d="M13 3L5 14h6l-1 7 8-11h-6l1-7z"/>', vib: '<rect x="8" y="4" width="8" height="16" rx="2"/><path d="M4 9v6M20 9v6M2 11v2M22 11v2"/>',
    sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
    moon: '<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z"/>', target: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="4.5"/><circle cx="12" cy="12" r="1" fill="currentColor"/>',
    layers: '<path d="M12 3l9 5-9 5-9-5 9-5z"/><path d="M3 13l9 5 9-5"/>', lock: '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  };
  LX.icon = (name, size = 22, sw = 1.6, extra = '') =>
    `<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${sw}" stroke-linecap="round" stroke-linejoin="round" style="display:block;flex:none;${extra}">${IC[name] || ''}</svg>`;

  // ---------- people ----------
  const TINT = {
    light: { hashir: ['#E6E9F0', '#4A4F5C'], mary: ['#F6E3D4', '#9A5A2C'], zara: ['#DDF0E2', '#2F7A47'], danny_k: ['#DCE6FA', '#2E55B0'], theo: ['#EBE5F7', '#6A55A6'], maia: ['#E1ECEF', '#2D6A78'], ana: ['#F7E0E6', '#A03B5A'] },
    dark: { hashir: ['#262B37', '#B5BAC7'], mary: ['#3A2A1F', '#E3B08A'], zara: ['#1C3326', '#86D6A0'], danny_k: ['#1D2A4A', '#9CB6F5'], theo: ['#2A2440', '#BFAEF0'], maia: ['#17303A', '#8FD0DD'], ana: ['#3A1E28', '#F0A0B7'] },
  };
  LX.ME = { name: 'hashir', rating: 1702 };
  LX.avatar = (name, size = 36, status) => {
    const [bg, fg] = (TINT[LX.theme] || TINT.light)[name] || TINT[LX.theme].hashir;
    const d = Math.max(10, Math.round(size * 0.26));
    const dot = status ? `<span class="dot" style="width:${d}px;height:${d}px;background:${status === 'online' ? 'var(--good)' : 'var(--accent)'}"></span>` : '';
    const inner = name === 'maia' ? LX.icon('chip', Math.round(size * 0.52), 1.7) : LX.esc(name[0].toUpperCase());
    return `<span class="avatar" aria-hidden="true" style="width:${size}px;height:${size}px;background:${bg};color:${fg};font-size:${Math.round(size * 0.42)}px">${inner}${dot}</span>`;
  };

  // ---------- chess helpers ----------
  LX.chessAfter = (sans, fen) => { const c = new Chess(fen); for (const s of sans) c.move(s); return c; };
  LX.lastMove = (c) => { const h = c.history({ verbose: true }); const m = h[h.length - 1]; return m ? [m.from, m.to] : null; };
  LX.kingSquare = (c, color) => { for (const row of c.board()) for (const p of row) if (p && p.type === 'k' && p.color === color) return p.square; return null; };
  LX.sanPairs = (c, from = 1) => {
    const h = c.history(); const out = [];
    for (let i = 0; i < h.length; i += 2) out.push({ n: i / 2 + 1, w: h[i], b: h[i + 1] });
    return out.filter((p) => p.n >= from);
  };

  // =====================================================================
  // Board: enamel tiles on a raised slab, pieces as positioned images so they can move.
  // =====================================================================
  class Board {
    constructor(host, o = {}) {
      this.o = o;
      this.size = o.size || 374; this.sq = this.size / 8;
      this.flip = o.orientation === 'b';
      this.radius = o.radius == null ? 12 : o.radius;
      this.set = o.pieceSet || LX.pieceSet;
      const d = getComputedStyle(document.documentElement).getPropertyValue('--d').trim() || '5px';
      this.el = LX.el(`<div class="lx-board" style="width:${this.size}px;height:calc(${this.size}px + ${d})"></div>`);
      this.base = LX.el(`<div class="base" style="width:${this.size}px;height:${this.size}px;border-radius:${this.radius}px"></div>`);
      this.top = LX.el(`<div class="top" role="img" aria-label="Chess board" style="width:${this.size}px;height:${this.size}px;border-radius:${this.radius}px"></div>`);
      this.el.append(this.base, this.top);
      this.sqEls = {};
      for (let r = 0; r < 8; r++) for (let f = 0; f < 8; f++) {
        const name = FILES[f] + (8 - r);
        const dark = (f + (8 - r)) % 2 === 0;
        const { x, y } = this.xy(name);
        const s = LX.el(`<div class="sq ${dark ? 'd' : 'l'}" style="left:${x}px;top:${y}px;width:${this.sq}px;height:${this.sq}px"><i></i></div>`);
        this.sqEls[name] = s; this.top.append(s);
      }
      if (o.coords !== false) this.drawCoords();
      this.marks = LX.el('<div class="layer"></div>');
      this.under = LX.el('<div class="layer"></div>');
      this.pcs = LX.el('<div class="layer"></div>');
      this.svg = LX.el(`<svg class="arrows" width="${this.size}" height="${this.size}" viewBox="0 0 ${this.size} ${this.size}"></svg>`);
      this.over = LX.el('<div class="layer"></div>');
      this.top.append(this.under, this.marks, this.pcs, this.svg, this.over, LX.el('<div class="rim"></div>'));
      this.pieces = new Map();
      if (o.fen) this.setPosition(o.fen);
      host && host.append(this.el);
    }
    xy(name) {
      const f = FILES.indexOf(name[0]), r = +name[1];
      const col = this.flip ? 7 - f : f, row = this.flip ? r - 1 : 8 - r;
      return { x: col * this.sq, y: row * this.sq };
    }
    at(x, y) {
      const col = Math.floor(x / this.sq), row = Math.floor(y / this.sq);
      if (col < 0 || col > 7 || row < 0 || row > 7) return null;
      return this.flip ? FILES[7 - col] + (row + 1) : FILES[col] + (8 - row);
    }
    drawCoords() {
      const ins = 3.8;
      for (let i = 0; i < 8; i++) {
        const rank = this.flip ? i + 1 : 8 - i, file = this.flip ? FILES[7 - i] : FILES[i];
        const leftSq = (this.flip ? 'h' : 'a') + rank, botSq = file + (this.flip ? 8 : 1);
        const cl = (n) => (this.sqEls[n].classList.contains('d') ? 'var(--coord-on-dark)' : 'var(--coord-on-light)');
        this.sqEls[leftSq].append(LX.el(`<span class="coord" style="left:${ins}px;top:${ins - 1}px;color:${cl(leftSq)}">${rank}</span>`));
        this.sqEls[botSq].append(LX.el(`<span class="coord" style="right:${ins}px;bottom:${ins - 1}px;color:${cl(botSq)}">${file}</span>`));
      }
    }
    pieceEl(code, name) {
      const s = this.sq, cw = s * 0.66;
      const alt = (code[0] === 'w' ? 'white ' : 'black ') + LX.NAMES[code[1].toLowerCase()];
      const e = LX.el(`<div class="pc" style="width:${s}px;height:${s}px"><span class="shadow" style="left:${(s - cw) / 2}px;top:${s * 0.79}px;width:${cw}px;height:${s * 0.16}px"></span><img alt="${alt}" src="${LX.pieceURL(code, this.set)}" draggable="false"></div>`);
      e.dataset.code = code;
      this.place(e, name);
      return e;
    }
    place(e, name, dx = 0, dy = 0, scale = 1) {
      const { x, y } = this.xy(name);
      e.style.transform = `translate(${x + dx}px,${y + dy}px) scale(${scale})`;
      e.dataset.sq = name;
    }
    setPosition(fen) {
      this.fen = fen; this.pcs.innerHTML = ''; this.pieces.clear();
      const rows = fen.split(' ')[0].split('/');
      rows.forEach((row, i) => {
        let f = 0;
        for (const ch of row) {
          if (/\d/.test(ch)) { f += +ch; continue; }
          const name = FILES[f] + (8 - i);
          const code = (ch === ch.toUpperCase() ? 'w' : 'b') + ch.toUpperCase();
          const e = this.pieceEl(code, name); this.pcs.append(e); this.pieces.set(name, e); f++;
        }
      });
      return this;
    }
    // highlight state. o: {last:[a,b], sel, targets:[...], check, pre:[...], hover, occupied:Set}
    mark(o = {}) {
      this.state = o;
      for (const [n, s] of Object.entries(this.sqEls)) {
        s.classList.toggle('last', !!(o.last && o.last.includes(n)));
        s.classList.toggle('sel', o.sel === n);
        s.classList.toggle('pre', !!(o.pre && o.pre.includes(n)));
        s.classList.toggle('hover', o.hover === n);
      }
      this.marks.innerHTML = '';
      const s = this.sq;
      if (o.check) { const { x, y } = this.xy(o.check); this.under.innerHTML = `<div class="check" style="left:${x}px;top:${y}px;width:${s}px;height:${s}px"></div>`; }
      else this.under.innerHTML = '';
      for (const t of o.targets || []) {
        const { x, y } = this.xy(t);
        if (this.pieces.has(t)) this.marks.append(LX.el(`<div class="ring" style="left:${x}px;top:${y}px;width:${s}px;height:${s}px"></div>`));
        else { const dd = s * 0.27; this.marks.append(LX.el(`<div class="dot" style="left:${x + (s - dd) / 2}px;top:${y + (s - dd) / 2}px;width:${dd}px;height:${dd}px"></div>`)); }
      }
      return this;
    }
    // arrows: [{from,to,color,width,dash,label,opacity}]
    arrows(list = []) {
      const s = this.sq, c = (n) => { const { x, y } = this.xy(n); return [x + s / 2, y + s / 2]; };
      let out = '<defs>';
      list.forEach((a, i) => { out += `<marker id="ah${i}" viewBox="0 0 10 10" refX="5" refY="5" markerWidth="3.2" markerHeight="3.2" orient="auto-start-reverse"><path d="M0 0 L10 5 L0 10 z" fill="${a.color}"/></marker>`; });
      out += '</defs>';
      list.forEach((a, i) => {
        const [x1, y1] = c(a.from), [x2, y2] = c(a.to);
        const len = Math.hypot(x2 - x1, y2 - y1), k = (len - s * 0.32) / len;
        const ex = x1 + (x2 - x1) * k, ey = y1 + (y2 - y1) * k;
        const w = a.width || s * 0.18;
        out += `<line x1="${x1}" y1="${y1}" x2="${ex}" y2="${ey}" stroke="${a.color}" stroke-width="${w}" stroke-linecap="round" opacity="${a.opacity || 0.85}" ${a.dash ? `stroke-dasharray="${a.dash}"` : ''} marker-end="url(#ah${i})"/>`;
        if (a.label) {
          // badge sits in the target square's top-right corner so it never covers a piece's face
          const bx = a.labelAt === 'from' ? x1 : x2 + s * 0.3, by = a.labelAt === 'from' ? y1 : y2 - s * 0.3;
          out += `<g><circle cx="${bx}" cy="${by}" r="${s * 0.17}" fill="${a.color}" stroke="#fff" stroke-width="1.5"/><text x="${bx}" y="${by + s * 0.068}" text-anchor="middle" font-size="${s * 0.2}" font-weight="700" fill="#fff" font-family="Geist, system-ui">${a.label}</text></g>`;
        }
      });
      this.svg.innerHTML = out;
      return this;
    }
    overlay(html) { this.over.innerHTML = html || ''; return this; }
    lift(name, dx = 0, dy = -6, scale = 1.08) {
      const e = this.pieces.get(name); if (!e) return;
      e.classList.add('lift'); this.place(e, name, dx, dy, scale); e.style.zIndex = 5;
      const sh = e.querySelector('.shadow'); sh.style.transform = `translate(${-dx * 0.3}px,${-dy}px) scale(.8)`; sh.style.opacity = .7;
    }
    // animate a move. returns a promise. opts: {ms, captureStyle:'sink'|'fade', promo:'q'}
    async move(from, to, opts = {}) {
      const ms = LX.reduced ? 0 : (opts.ms == null ? 200 : opts.ms) * (LX.slow || 1);
      const e = this.pieces.get(from); if (!e) return;
      const victim = this.pieces.get(to);
      const a = this.xy(from), b = this.xy(to);
      e.style.zIndex = 6; e.classList.remove('lift');
      const sh = e.querySelector('.shadow'); sh.style.transform = ''; sh.style.opacity = '';
      this.pieces.delete(from); this.pieces.set(to, e); e.dataset.sq = to;
      const kf = [{ transform: e.style.transform || `translate(${a.x}px,${a.y}px)` }];
      if (opts.arc) kf.push({ transform: `translate(${(a.x + b.x) / 2}px,${(a.y + b.y) / 2 - this.sq * 0.25}px) scale(1.06)`, offset: 0.5 });
      kf.push({ transform: `translate(${b.x}px,${b.y}px)` });
      const anim = ms ? e.animate(kf, { duration: ms, easing: opts.easing || LX.ease.out }) : null;
      e.style.transform = `translate(${b.x}px,${b.y}px)`;
      if (victim) {
        if (ms) {
          const sink = opts.captureStyle === 'fade' ? [{ opacity: 1 }, { opacity: 0 }]
            : [{ transform: victim.style.transform, opacity: 1, filter: 'brightness(1)' },
               { transform: victim.style.transform + ' scale(.86)', opacity: 0.9, filter: 'brightness(.7)', offset: 0.55 },
               { transform: victim.style.transform + ' scale(.7)', opacity: 0 }];
          victim.animate(sink, { duration: ms * 1.1, easing: 'ease-in', delay: ms * 0.45, fill: 'forwards' }).finished.then(() => victim.remove());
        } else victim.remove();
      }
      if (anim) await anim.finished;
      e.style.zIndex = '';
      if (opts.promo) { const code = e.dataset.code[0] + opts.promo.toUpperCase(); e.dataset.code = code; e.querySelector('img').src = LX.pieceURL(code, this.set); }
      if (opts.land !== false && ms && !LX.reduced) e.animate([{ transform: e.style.transform + ' scale(1.04)' }, { transform: e.style.transform }], { duration: 120, easing: LX.ease.out });
    }
    // apply a chess.js verbose move with all side effects (castling rook, en passant, promotion)
    async play(m, opts = {}) {
      const jobs = [];
      if (m.flags.includes('e')) { const cap = m.to[0] + m.from[1]; const v = this.pieces.get(cap); if (v) { this.pieces.delete(cap); v.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 220, delay: 90, fill: 'forwards' }).finished.then(() => v.remove()); } }
      if (m.flags.includes('k') || m.flags.includes('q')) {
        const r = m.from[1], [rf, rt] = m.flags.includes('k') ? ['h' + r, 'f' + r] : ['a' + r, 'd' + r];
        jobs.push(LX.sleep(opts.ms ? opts.ms * 0.35 : 0).then(() => this.move(rf, rt, { ms: opts.ms, land: false })));
      }
      jobs.push(this.move(m.from, m.to, { ...opts, promo: m.promotion }));
      await Promise.all(jobs);
    }
    // pointer input. o: {canMove(sq)->bool, targets(sq)->[sq], onMove(from,to), liftY (px piece sits above finger), dragScale, onLift(sq,to)}
    input(o) {
      this.inp = o;
      let drag = null;
      const local = (ev) => { const r = this.top.getBoundingClientRect(); const k = r.width / this.size; return { x: (ev.clientX - r.left) / k, y: (ev.clientY - r.top) / k }; };
      const select = (sq) => { this.selected = sq; this.mark({ ...(this.state || {}), sel: sq, targets: sq ? o.targets(sq) : [] }); };
      this.top.addEventListener('pointerdown', (ev) => {
        const p = local(ev), sq = this.at(p.x, p.y); if (!sq) return;
        if (this.selected && o.targets(this.selected).includes(sq)) { const f = this.selected; select(null); o.onMove(f, sq); return; }
        if (this.pieces.has(sq) && o.canMove(sq)) {
          select(sq); LX.haptic('Selection tick (pick up)');
          drag = { sq, start: p, moved: false, id: ev.pointerId };
          this.top.setPointerCapture(ev.pointerId);
        } else select(null);
      });
      this.top.addEventListener('pointermove', (ev) => {
        if (!drag) return;
        const p = local(ev);
        if (!drag.moved && Math.hypot(p.x - drag.start.x, p.y - drag.start.y) < 4) return;
        drag.moved = true;
        const e = this.pieces.get(drag.sq); const s = this.sq, lift = o.liftY || 0, sc = o.dragScale || 1.15;
        e.classList.add('lift'); e.style.zIndex = 9;
        e.style.transform = `translate(${p.x - s / 2}px,${p.y - s / 2 - lift}px) scale(${sc})`;
        const over = this.at(p.x, p.y - lift);
        const ok = over && o.targets(drag.sq).includes(over) ? over : null;
        this.mark({ ...(this.state || {}), hover: ok });
        o.onDrag && o.onDrag(drag.sq, ok, { x: p.x, y: p.y - lift });
      });
      const end = (ev) => {
        if (!drag) return;
        const p = local(ev), lift = o.liftY || 0, d = drag; drag = null;
        const e = this.pieces.get(d.sq); e.classList.remove('lift'); e.style.zIndex = '';
        o.onDrag && o.onDrag(null);
        if (!d.moved) { this.place(e, d.sq); return; }
        const to = this.at(p.x, p.y - lift);
        if (to && o.targets(d.sq).includes(to)) { select(null); o.onMove(d.sq, to, true); }
        else { LX.haptic('Soft bump (not a legal square)'); e.animate([{ transform: e.style.transform }, { transform: `translate(${this.xy(d.sq).x}px,${this.xy(d.sq).y}px)` }], { duration: 160, easing: LX.ease.out }); this.place(e, d.sq); this.mark({ ...(this.state || {}), hover: null }); }
      };
      this.top.addEventListener('pointerup', end);
      this.top.addEventListener('pointercancel', end);
      return this;
    }
  }
  LX.Board = Board;

  // ---------- small parts ----------
  LX.key = (label, cls = '', attrs = '') => `<button class="key ${cls}" ${attrs}>${label}</button>`;
  LX.clock = (ms, cls = '', attrs = '') => `<div class="well clock ${cls}" ${attrs}>${LX.fmt(ms)}</div>`;
  LX.seg = (opts, on, aria = 'Options') => `<div class="well seg" role="group" aria-label="${aria}">${opts.map((o) => `<button aria-pressed="${o === on}">${o}</button>`).join('')}</div>`;

  // =====================================================================
  // Game screen scaffolding (the Tactile plus game layout).
  //   o: {title, subtitle, opp:{name,rating,ms,run,note}, me:{...}, fen|chess, orientation, strip:[san...], bar:[...]|false,
  //       boardY, size, boardOpts}
  // Returns refs: {board, oppClock, meClock, header, strip, bar, oppRow, meRow}
  // =====================================================================
  LX.TOP = 54; LX.BOTTOM = 34;
  LX.game = (phone, o = {}) => {
    const size = o.size || 374, bx = (390 - size) / 2, by = o.boardY || 196;
    const R = {};
    if (o.header !== false) {
      R.header = LX.el(`<div class="abs" style="left:0;right:0;top:${LX.TOP}px;height:46px;display:flex;align-items:center;justify-content:center">
        <button class="iconbtn" aria-label="Back" style="position:absolute;left:8px;top:1px">${LX.icon('back', 22, 1.8)}</button>
        <div style="text-align:center"><div class="title" data-r="title">${o.title || 'Your move'}</div><div class="sub" data-r="sub">${o.subtitle || 'Rapid · 10+5 · Rated'}</div></div>
        ${o.headerRight || ''}</div>`);
      phone.append(R.header);
    }
    if (o.strip !== false) {
      R.strip = LX.el(`<div class="abs" style="left:0;right:0;top:104px;height:30px;overflow:hidden"></div>`);
      phone.append(R.strip);
      LX.renderStrip(R.strip, o.chess);
    }
    const row = (who, y, top) => {
      const p = o[who]; if (!p) return null;
      const el = LX.el(`<div class="abs" style="left:20px;right:20px;top:${y}px;height:48px;display:flex;align-items:center;gap:12px">
        ${LX.avatar(p.name, 36, p.status)}
        <div style="flex:1;min-width:0"><div style="display:flex;align-items:baseline;gap:7px"><span style="font-weight:500">${p.name}</span><span class="ink2 tnum" style="font-size:14px">${p.rating}</span></div>
        <div data-r="note" style="font-size:13px;color:var(--ink2);margin-top:2px;min-height:16px">${p.note || ''}</div></div>
        ${o.clocks === false ? '' : LX.clock(p.ms, p.run ? 'run accent' : (p.low ? 'run warn' : ''), 'data-r="clock" style="min-width:104px"')}</div>`);
      phone.append(el); return el;
    };
    R.oppRow = row(o.orientation === 'b' ? 'me' : 'opp', by - 54);
    R.board = new LX.Board(phone, { size, fen: o.fen || (o.chess && o.chess.fen()), orientation: o.orientation, ...(o.boardOpts || {}) });
    Object.assign(R.board.el.style, { position: 'absolute', left: bx + 'px', top: by + 'px' });
    if (o.chess && o.mark !== false) R.board.mark({ last: LX.lastMove(o.chess), check: o.chess.inCheck() ? LX.kingSquare(o.chess, o.chess.turn()) : null });
    R.meRow = row(o.orientation === 'b' ? 'opp' : 'me', by + size + 14);
    R.oppClock = R.oppRow && R.oppRow.querySelector('[data-r=clock]');
    R.meClock = R.meRow && R.meRow.querySelector('[data-r=clock]');
    if (o.bar !== false) {
      const items = o.bar || [['½', 'Draw'], ['flag', 'Resign'], ['chat', 'Chat'], ['more', 'More']];
      R.bar = LX.el(`<div class="abs" style="left:16px;right:16px;bottom:${LX.BOTTOM + 10}px;display:flex;gap:10px"></div>`);
      for (const [ic, label] of items) {
        const glyph = ic === '½' ? '<span style="font-size:17px;font-weight:600;line-height:22px">½</span>' : LX.icon(ic, 21, 1.7);
        R.bar.append(LX.el(`<button class="key" style="flex:1;height:62px;flex-direction:column;gap:4px;font-size:13px;padding:0">${glyph}<span>${label}</span></button>`));
      }
      phone.append(R.bar);
    }
    return R;
  };
  LX.renderStrip = (strip, chess) => {
    if (!strip) return;
    const h = chess ? chess.history() : [];
    let html = '';
    h.forEach((s, i) => {
      if (i % 2 === 0) html += `<span class="ink3 tnum" style="margin-left:${i ? 10 : 0}px">${i / 2 + 1}.</span>`;
      const last = i === h.length - 1;
      html += last ? `<span class="key chosen knob" style="height:26px;padding:0 7px;border-radius:8px;font-size:15px;margin-left:4px">${s}</span>`
        : `<span class="ink2" style="margin-left:4px">${s}</span>`;
    });
    strip.innerHTML = `<div style="position:absolute;right:16px;top:0;height:30px;display:flex;align-items:center;white-space:nowrap;font-size:15px">${html}</div>`;
  };
  LX.setClock = (el, ms, state) => {
    if (!el) return;
    el.textContent = LX.fmt(ms);
    el.classList.toggle('run', state === 'run' || state === 'low');
    el.classList.toggle('accent', state === 'run');
    el.classList.toggle('warn', state === 'low');
  };

  // =====================================================================
  // A playable game against a tiny local bot (prototype stand-in for a Lichess opponent).
  // o: {chess, me:'w', times:{w,b} ms, inc ms, speed, ctx, onClock(times,turn), onMove(m,who), onEnd(reason,winner), moveMs}
  // =====================================================================
  const VAL = { p: 1, n: 3, b: 3, r: 5, q: 9, k: 0 };
  LX.botPick = (c) => {
    const ms = c.moves({ verbose: true });
    const score = (m) => (m.captured ? VAL[m.captured] * 10 - VAL[m.piece] : 0) + (m.san.includes('+') ? 2 : 0) + (m.san.includes('#') ? 999 : 0) + Math.random() * 3;
    return ms.sort((a, b) => score(b) - score(a))[0];
  };
  LX.match = (R, o) => {
    const c = o.chess, me = o.me || 'w', ctx = o.ctx;
    const t = { ...o.times }; let last = performance.now(), over = false;
    const api = { times: t, over: () => over };
    const end = (reason, winner) => { over = true; o.onEnd && o.onEnd(reason, winner); };
    const markAfter = () => {
      const lm = LX.lastMove(c);
      R.board.mark({ last: lm, check: c.inCheck() ? LX.kingSquare(c, c.turn()) : null });
      LX.renderStrip(R.strip, c);
    };
    api.apply = async (mv, dragged) => {
      const mover = c.turn();
      const m = c.move(mv); if (!m) return null;
      t[mover] += o.inc || 0;
      if (mover === me) LX.haptic(m.captured ? 'Medium impact (capture)' : 'Light impact (move lands)');
      else if (c.inCheck()) LX.haptic('Warning double tap (you are in check)');
      o.onMove && o.onMove(m, mover);
      markAfter();
      await R.board.play(m, { ms: dragged ? 110 : (o.moveMs || 220) });
      if (c.isCheckmate()) end('checkmate', mover);
      else if (c.isDraw() || c.isStalemate()) end('draw', null);
      else if (c.turn() !== me) ctx.after(o.botDelay ? o.botDelay() : 500 + Math.random() * 900, () => { if (!over) api.apply(LX.botPick(c)); });
      return m;
    };
    R.board.input({
      canMove: (sq) => !over && c.turn() === me && c.get(sq) && c.get(sq).color === me,
      targets: (sq) => c.moves({ square: sq, verbose: true }).map((m) => m.to),
      onMove: (f, to, dragged) => api.apply({ from: f, to, promotion: 'q' }, dragged),
      onDrag: o.onDrag, liftY: o.liftY, dragScale: o.dragScale,
    });
    ctx.every(100, () => {
      const now = performance.now(), dt = (now - last) * (o.speed || 1); last = now;
      if (over || o.paused) return;
      t[c.turn()] -= dt;
      if (t[c.turn()] <= 0) { t[c.turn()] = 0; end('time', c.turn() === 'w' ? 'b' : 'w'); }
      o.onClock && o.onClock(t, c.turn());
    });
    markAfter();
    if (c.turn() !== me) ctx.after(900, () => api.apply(LX.botPick(c)));
    return api;
  };

  // =====================================================================
  // Viewer: the page around a prototype. scenes: [{id,label,note,render(phone,ctx)}]
  // ctx: {still, after(ms,fn), every(ms,fn), frame(fn), onEnd(fn)}
  // =====================================================================
  LX.viewer = (o) => {
    document.title = o.title + ' · Lichess Rapid experiments';
    const scenes = o.scenes; let cur = null, timers = [], ends = [];
    const ctx = {
      still: LX.still,
      after: (ms, fn) => timers.push(setTimeout(fn, ms)),
      every: (ms, fn) => timers.push(setInterval(fn, ms)),
      onEnd: (fn) => ends.push(fn),
    };
    const phone = LX.el('<div class="phone"></div>');
    const want = P.get('scene') || scenes[0].id;
    const show = (id) => {
      timers.forEach((t) => { clearTimeout(t); clearInterval(t); }); timers = []; ends.forEach((f) => f()); ends = [];
      const s = scenes.find((x) => x.id === id) || scenes[0]; cur = s;
      phone.innerHTML = ''; phone.getAnimations({ subtree: true }).forEach((a) => a.cancel());
      ctx.still = LX.still || LX.reduced;
      s.render(phone, ctx);
      document.querySelectorAll('[data-scene]').forEach((b) => b.setAttribute('aria-current', String(b.dataset.scene === s.id)));
      const note = document.getElementById('note'); if (note) note.innerHTML = s.note || '';
      if (!LX.still) { const u = new URL(location); u.searchParams.set('scene', s.id); history.replaceState(null, '', u); }
    };
    if (LX.still) { document.body.style.background = 'var(--bg)'; document.body.append(phone); show(want); return; }
    const page = LX.el(`<div class="viewer">
      <aside>
        <div class="sub"><a href="${LX.root}prototypes/index.html">All experiments</a> · ${o.num || ''}</div>
        <h1>${o.title}</h1>
        <p>${o.intro || ''}</p>
        <div class="scenes" role="list"></div>
        <p id="note" style="min-height:40px"></p>
        <div class="row">
          <button class="key small" id="replay">${LX.icon('refresh', 16, 1.8)}Replay</button>
          <button class="key small" id="theme">${LX.icon(LX.theme === 'dark' ? 'sun' : 'moon', 16, 1.8)}<span>${LX.theme === 'dark' ? 'Light' : 'Dark'}</span></button>
        </div>
        ${o.extra || ''}
      </aside>
      <main><div class="frame"></div></main></div>`);
    const list = page.querySelector('.scenes');
    for (const s of scenes) {
      const b = LX.el(`<button data-scene="${s.id}" role="listitem">${s.label}</button>`);
      b.onclick = () => show(s.id); list.append(b);
    }
    page.querySelector('.frame').append(phone);
    page.querySelector('#replay').onclick = () => show(cur.id);
    page.querySelector('#theme').onclick = () => { const u = new URL(location); u.searchParams.set('theme', LX.theme === 'dark' ? 'light' : 'dark'); u.searchParams.set('scene', cur.id); location.href = u; };
    document.body.append(page);
    show(want);
    o.after && o.after(page, show);
  };
})();

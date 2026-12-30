/* Home screen, rebuilt from the implementation handoff (B1-home) so experiments that touch Home
   sit on the real layout. Absolute positions match the handoff render at 390 × 844.
   LX.home(phone, {
     slot: html | null (default: last game card) | false (no slot),
     slotH: px height of the slot area (default 70),
     seeking: '10+5' | null, seekSecs,
     mode: 'Rapid' | 'Classical' | ..., dim: bool,
     headRight: extra html placed left of the gear (e.g. a streak tag),
   }) -> { el refs } */
(function () {
  const FRIENDS = [['mary', 'Online', 'online'], ['zara', 'Online', 'online'], ['danny_k', 'Playing', 'playing'], ['theo', '2h ago', null]];
  const TCS = { Rapid: ['10+5', '15+10', '25+10'], Classical: ['30+0', '30+20', '45+45'] };

  LX.slotCard = (o) => `<div class="well" style="height:70px;border-radius:18px;display:flex;align-items:center;gap:12px;padding:0 12px 0 14px">
      ${o.avatar || LX.avatar(o.who || 'kestrel', 36)}
      <div style="flex:1;min-width:0"><div style="font-weight:500;font-size:16px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${o.title}</div>
      <div class="sub" style="margin-top:3px;white-space:nowrap">${o.sub || ''}</div></div>
      ${o.action || ''}</div>`;

  LX.home = (phone, o = {}) => {
    const R = {};
    const dim = o.seeking ? 'opacity:.45' : '';
    phone.append(R.head = LX.el(`<div class="abs" style="left:20px;right:12px;top:${LX.TOP + 14}px;height:40px;display:flex;align-items:center;gap:10px">
      ${LX.avatar('hashir', 36)}<span style="font-weight:500;font-size:17px">hashir <span class="ink2" style="font-weight:400">1702</span></span>
      <span style="flex:1"></span>${o.headRight || ''}<button class="iconbtn" aria-label="Settings">${LX.icon('gear', 24, 1.6)}</button></div>`));
    phone.append(R.friends = LX.el(`<div class="abs" style="left:0;right:0;top:124px;${dim}">
      <div style="display:flex;align-items:baseline;gap:10px;padding:0 20px"><span style="font-size:20px;font-weight:600;letter-spacing:-0.01em">Friends</span><span class="ink2" style="font-size:16px">3 online</span><span style="flex:1"></span><span class="ink2" style="font-size:15px">See all ›</span></div>
      <div style="display:flex;gap:18px;padding:18px 20px 0;overflow:hidden">
        <div style="text-align:center;width:58px;flex:none"><button class="key round" style="width:58px;height:58px" aria-label="Invite">${LX.icon('plus', 24, 1.6)}</button><div style="font-size:13px;color:var(--ink2);margin-top:12px">Invite</div></div>
        ${FRIENDS.map(([n, s, st]) => `<div style="text-align:center;width:60px;flex:none"><div class="key round" style="width:58px;height:58px;padding:0;overflow:visible">${LX.avatar(n, 58, st === 'online' ? 'online' : st === 'playing' ? 'playing' : null)}</div>
          <div style="font-size:13px;margin-top:10px">${n}</div><div style="font-size:12px;color:var(--ink2);margin-top:2px">${s}</div></div>`).join('')}
      </div></div>`));
    const slotH = o.slotH || 70;
    if (o.slot !== false) {
      const slot = o.slot || LX.slotCard({ who: 'kestrel', title: 'You beat kestrel', sub: '15+10 · Rated <span style="color:var(--good)">+6</span> · 2h ago', action: '<button class="key primary small" style="height:38px">Rematch</button>' });
      phone.append(R.slot = LX.el(`<div class="abs" style="left:20px;right:20px;top:288px;${dim}">${slot}</div>`));
    }
    const shift = o.slot === false ? -90 : slotH - 70;
    const mode = o.mode || 'Rapid', other = mode === 'Rapid' ? 'Classical' : 'Correspondence';
    phone.append(R.mode = LX.el(`<div class="abs" style="left:20px;right:0;top:${398 + shift}px;white-space:nowrap;${dim}">
      <span style="font-size:38px;font-weight:600;letter-spacing:-0.03em">${mode}</span><span style="font-size:38px;font-weight:600;letter-spacing:-0.03em;color:var(--ink3);margin-left:22px">${other}</span>
      <div style="display:flex;gap:5px;justify-content:center;margin:8px 0 0 -20px">${[1, 0, 0, 0].map((x) => `<i style="width:5px;height:5px;border-radius:50%;background:${x ? 'var(--ink)' : 'var(--ink3)'}"></i>`).join('')}</div></div>`));
    const tcs = TCS[mode] || TCS.Rapid;
    R.keys = tcs.map((tc, i) => {
      const y = 478 + shift + i * 101;
      const [a, b] = tc.split('+');
      const big = `<span style="line-height:1;font-size:44px;font-weight:500;letter-spacing:-0.03em">${a}<span style="color:var(--ink3)">+</span>${b}</span>`;
      let k;
      if (o.seeking === tc) {
        k = LX.el(`<div class="abs" style="left:20px;right:20px;top:${y}px;height:84px;border-radius:18px;background:var(--ckey-face);color:var(--ckey-ink);overflow:hidden;
            box-shadow:0 0 0 1px var(--key-ring), 0 1px 0 0 var(--key-side), 0 2px 2px var(--key-contact);transform:translateY(4px)">
          <div style="position:absolute;left:24px;top:11px;line-height:1">${big.replace(/var\(--ink3\)/, 'color-mix(in srgb, var(--ckey-ink) 45%, transparent)')}</div>
          <div style="position:absolute;left:24px;bottom:13px;font-size:14px;font-weight:500" data-r="t">Finding an opponent · 0:${String(o.seekSecs || 7).padStart(2, '0')}</div>
          <div style="position:absolute;right:22px;top:30px;font-size:16px;font-weight:500">Cancel</div>
          <div style="position:absolute;left:0;bottom:0;height:3px;width:${o.seekBar ?? 36}%;background:var(--pkey-face)" data-r="bar"></div></div>`);
      } else {
        k = LX.el(`<button class="key" style="position:absolute;left:20px;top:${y}px;height:84px;border-radius:18px;justify-content:space-between;padding:0 26px;${o.seeking ? 'opacity:.5' : ''}">${big}${LX.icon('arrow', 22, 1.6)}</button>`);
        k.style.width = '350px';
      }
      phone.append(k); return k;
    });
    phone.append(R.foot = LX.el(`<div class="abs" style="left:20px;right:20px;top:${774 + shift}px;display:flex;justify-content:space-between;${o.seeking ? 'opacity:.5' : ''}">
      ${LX.seg(['Casual', 'Rated'], 'Rated', 'Rated or casual')}
      <div class="well seg" role="group" aria-label="Colour" style="gap:6px;padding:4px 8px;align-items:center">
        <span style="width:20px;height:20px;border-radius:50%;background:#fff;box-shadow:inset 0 0 0 1px var(--line)"></span>
        <span style="width:34px;height:28px;border-radius:9px;display:flex;align-items:center;justify-content:center;background:var(--key-face);box-shadow:0 0 0 1px var(--key-ring),0 2px 0 0 var(--key-side)"><span style="width:20px;height:20px;border-radius:50%;background:linear-gradient(90deg,#fff 50%,#111 50%);box-shadow:inset 0 0 0 1.5px #111"></span></span>
        <span style="width:20px;height:20px;border-radius:50%;background:#111"></span></div></div>`));
    return R;
  };
})();

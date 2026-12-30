/* Preview chrome: theme and platform switches, screen notes, arrow-key navigation. Not part of the design. */
(function () {
  var r = document.documentElement, meta = JSON.parse(document.getElementById('screen-meta').textContent);
  if (r.dataset.bare) return;
  function set(k, v) { r.dataset[k] = v; localStorage.setItem('lrc-' + k, v); paint(); }
  var p = document.createElement('aside'); p.className = 'pv-panel'; document.body.appendChild(p);
  function li(a) { return a.length ? '<ul>' + a.map(function (x) { return '<li><code>' + x.replace(/</g, '&lt;') + '</code></li>'; }).join('') + '</ul>' : '<p>None.</p>'; }
  function link(id) { return id ? '<a class="btn" href="' + id + '.html">' : '<a class="btn" style="opacity:.4">'; }
  function paint() {
    p.innerHTML = '<div class="bar"><a class="btn" href="../index.html">All screens</a>' + link(meta.prev) + '&larr; Prev</a>' + link(meta.next) + 'Next &rarr;</a></div>' +
      '<div class="bar" style="margin-top:8px"><button data-k="theme" data-v="' + (r.dataset.theme === 'dark' ? 'light' : 'dark') + '">' + (r.dataset.theme === 'dark' ? 'Light' : 'Dark') + ' mode</button>' +
      '<button data-k="platform" data-v="' + (r.dataset.platform === 'android' ? 'ios' : 'android') + '">' + (r.dataset.platform === 'android' ? 'iPhone 393×852' : 'Android 412×915') + '</button></div>' +
      '<p style="margin:16px 0 0;color:var(--c-ink2)">' + meta.id + ' · ' + meta.group + '</p><h1>' + meta.title + '</h1>' +
      '<span class="tier ' + meta.tier + '">' + ({core: 'Core', p2: 'Optional, phase 2', p3: 'Optional, phase 3', debug: 'Debug only'}[meta.tier]) + '</span>' +
      '<h2>Behaviour</h2><p>' + (meta.notes || '') + '</p><h2>Lichess API</h2>' + li(meta.api) + '<h2>Goes to</h2>' + li(meta.goes) +
      '<p style="margin-top:18px;color:var(--c-ink2)">Keys: ← → screens, T theme, P platform.</p>';
  }
  p.addEventListener('click', function (e) { var b = e.target.closest('button[data-k]'); if (b) set(b.dataset.k, b.dataset.v); });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'ArrowRight' && meta.next) location.href = meta.next + '.html';
    if (e.key === 'ArrowLeft' && meta.prev) location.href = meta.prev + '.html';
    if (e.key === 't') set('theme', r.dataset.theme === 'dark' ? 'light' : 'dark');
    if (e.key === 'p') set('platform', r.dataset.platform === 'android' ? 'ios' : 'android');
  });
  paint();
})();

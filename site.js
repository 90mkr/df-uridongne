/* 니즈콕 PC 사이트 공통 스크립트 (대표님 12-09) */
(function () {
  var DARI = 'https://dongne-dari.dfmail.workers.dev';
  var KEY = 'nk.region';
  var B = document.body;
  var FEAT = B.getAttribute('data-feat') || '';
  var CUR = B.getAttribute('data-code') || '';
  var CAT = B.getAttribute('data-cat') || '';

  function $(s, el) { return (el || document).querySelector(s); }
  function $$(s, el) { return Array.prototype.slice.call((el || document).querySelectorAll(s)); }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
  function get(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }
  function set(k, v) { try { localStorage.setItem(k, v); } catch (e) {} }
  function json(u) { return fetch(u).then(function (r) { if (!r.ok) throw 0; return r.json(); }); }
  window.NK = { $: $, $$: $$, esc: esc, json: json, DARI: DARI };

  // ── 휴대폰 메뉴
  var mb = $('.mbtn');
  if (mb) mb.onclick = function () { $('.nav').classList.toggle('on'); };

  // ── 내 동네 기억
  if (CUR) set(KEY, CUR);
  var REG = null;
  function regions() { return REG ? Promise.resolve(REG) : json('/regions.json').then(function (j) { REG = j; return j; }); }
  function urlFor(code) {
    if (FEAT === 'cat') return '/dongne/' + code + '/' + CAT + '/';
    if (FEAT && FEAT !== 'home' && FEAT !== 'hub' && FEAT !== 'list') return '/' + FEAT + '/' + code + '/';
    return '/dongne/' + code + '/';
  }
  function label(code) {
    if (!REG) return '';
    for (var i = 0; i < REG.length; i++) for (var j = 0; j < REG[i].g.length; j++) if (REG[i].g[j][0] === code) return REG[i].s + ' ' + REG[i].g[j][1];
    return '';
  }
  var my = get(KEY);
  regions().then(function () {
    var l = label(CUR || my);
    $$('.rg span').forEach(function (s) { if (l) s.textContent = l; });
    $$('[data-mylink]').forEach(function (a) { var c = CUR || my; if (c) a.href = a.getAttribute('data-mylink').replace('{c}', c); });
  }).catch(function () {});

  // ── 동네 고르기 창
  var md = $('#md');
  function openMd() {
    regions().then(function (R) {
      var l = $('.mdc .l', md), r = $('.mdc .r', md);
      var mine = CUR || get(KEY);
      var si = 0;
      R.forEach(function (s, i) { s.g.forEach(function (g) { if (g[0] === mine) si = i; }); });
      function showSido(i) {
        si = i;
        l.innerHTML = R.map(function (s, k) { return '<button class="' + (k === i ? 'on' : '') + '" data-i="' + k + '">' + esc(s.s) + '</button>'; }).join('');
        r.innerHTML = R[i].g.map(function (g) { return '<a href="' + urlFor(g[0]) + '" class="' + (g[0] === mine ? 'on' : '') + '" data-c="' + g[0] + '">' + esc(g[1]) + '</a>'; }).join('');
        $$('button', l).forEach(function (b) { b.onclick = function () { showSido(+b.getAttribute('data-i')); }; });
        $$('a', r).forEach(function (a) {
          a.onclick = function (e) {
            set(KEY, a.getAttribute('data-c'));
            if (FEAT === 'home') { e.preventDefault(); location.href = '/dongne/' + a.getAttribute('data-c') + '/'; }
          };
        });
      }
      showSido(si);
      md.classList.add('on');
    });
  }
  $$('.rg,[data-pick]').forEach(function (b) { b.onclick = function (e) { e.preventDefault(); openMd(); }; });
  if (md) {
    md.onclick = function (e) { if (e.target === md) md.classList.remove('on'); };
    $('.mdh button', md).onclick = function () { md.classList.remove('on'); };
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape') md.classList.remove('on'); });
  }

  // ── 첫 화면 시도·구 고르기
  var ss = $('#selSido'), sg = $('#selGu');
  if (ss && sg) {
    regions().then(function (R) {
      var mine = get(KEY) || '28185';
      ss.innerHTML = R.map(function (s, i) { return '<option value="' + i + '">' + esc(s.s) + '</option>'; }).join('');
      function fill() {
        var s = R[+ss.value];
        sg.innerHTML = s.g.map(function (g) { return '<option value="' + g[0] + '"' + (g[0] === mine ? ' selected' : '') + '>' + esc(g[1]) + '</option>'; }).join('');
      }
      R.forEach(function (s, i) { s.g.forEach(function (g) { if (g[0] === mine) ss.value = i; }); });
      fill();
      ss.onchange = fill;
      $('#goGu').onclick = function () { set(KEY, sg.value); location.href = '/dongne/' + sg.value + '/'; };
    });
  }

  // ── 스크롤 등장 (다시 올라왔다 내려가면 다시 등장)
  if ('IntersectionObserver' in window) {
    var io = new IntersectionObserver(function (es) { es.forEach(function (e) { e.target.classList.toggle('in', e.isIntersecting); }); }, { rootMargin: '0px 0px -6% 0px' });
    $$('.rv').forEach(function (el) { io.observe(el); });
  } else $$('.rv').forEach(function (el) { el.classList.add('in'); });

  // ── 전화번호 찾기 (카카오 — 누르는 순간에만 부르고 저장하지 않음)
  function findPhone(btn) {
    var tr = btn.closest('tr'), n = btn.getAttribute('data-n') || (tr && tr.cells[0].textContent.trim()) || '', x = btn.getAttribute('data-x'), y = btn.getAttribute('data-y');
    btn.disabled = true; btn.textContent = '찾는 중…'; n = n.trim();
    var u = DARI + '/kk/v2/local/search/keyword.json?query=' + encodeURIComponent(n) + (x ? '&x=' + x + '&y=' + y + '&radius=400&sort=distance' : '');
    fetch(u, { headers: { 'X-App': 'dongne' } }).then(function (r) { return r.json(); }).then(function (j) {
      var d = (j.documents || []).filter(function (d) { return d.phone; });
      var hit = d.filter(function (d) { return d.place_name.replace(/\s/g, '').indexOf(n.replace(/\s/g, '')) >= 0; })[0] || d[0];
      var td = btn.parentNode;
      if (hit) td.innerHTML = '<a href="tel:' + esc(hit.phone) + '">' + esc(hit.phone) + '</a>';
      else td.innerHTML = '<span class="muted">번호 없음</span>';
    }).catch(function () { btn.disabled = false; btn.textContent = '다시 찾기'; });
  }
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('.fp');
    if (b) { e.preventDefault(); findPhone(b); return; }
    var m = e.target.closest && e.target.closest('.mp');
    if (m) { e.preventDefault(); var r = m.closest('tr'); window.open('https://map.naver.com/p/search/' + encodeURIComponent(m.textContent.trim() + ' ' + (r && r.cells[2] ? r.cells[2].textContent.trim() : '')), '_blank', 'noopener'); }
  });

  // ── 표 글자 찾기 (보이는 줄만)
  $$('[data-filter]').forEach(function (inp) {
    var t = $(inp.getAttribute('data-filter'));
    inp.addEventListener('input', function () {
      var q = inp.value.trim().replace(/\s/g, '');
      $$('tbody tr', t).forEach(function (tr) { tr.style.display = !q || tr.textContent.replace(/\s/g, '').indexOf(q) >= 0 ? '' : 'none'; });
      if (window.NK.onFilter) window.NK.onFilter(q);
    });
  });
})();

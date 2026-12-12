{{flutter_js}}
{{flutter_build_config}}

// 새로 올린 화면이 바로 보이도록 서비스 워커(오프라인 저장본)를 쓰지 않는다.
// 예전에 등록된 것이 있으면 해제한다.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.getRegistrations().then(function (list) {
    list.forEach(function (r) { r.unregister(); });
  });
}

// ── PC 소개 화면 (12-06 대표님) ──────────────────────────────
// 넓은 화면(PC)에서는 왼쪽에 니즈콕 소개, 오른쪽에 태블릿 틀 안에 실제 앱을 띄운다 (12-12 휴대폰 틀 → 태블릿 틀).
// 휴대폰 틀 안은 같은 주소를 ?in=1 로 다시 연 것이라 앱이 그대로 돈다.
// 휴대폰·좁은 창, 또는 ?full=1 이면 예전처럼 앱만 바로 연다.
(function () {
  // 휴대폰 폭이 제대로 잡히도록 화면 폭 표시를 먼저 넣는다 (없으면 휴대폰도 폭 980으로 잡혀 PC 화면이 뜸 — 12-06 아침 고침)
  if (!document.querySelector('meta[name="viewport"]')) {
    var vp = document.createElement('meta');
    vp.name = 'viewport';
    vp.content = 'width=device-width, initial-scale=1';
    document.head.appendChild(vp);
  }
  var WIDE = 1200; // 12-09 대표님: 태블릿 폭까지는 앱 화면 (전엔 900)
  var q = location.search;
  var inner = window.self !== window.top || /[?&]in=1/.test(q);
  var full = /[?&]full=1/.test(q);
  // 손가락 화면(휴대폰·폴드 펼침·태블릿)은 폭과 상관없이 앱만 (크롬 「데스크톱 사이트」를 켜도) — 12-09 폴드7 펼치면 PC 화면이 뜨던 것 고침
  var phone = false;
  try { phone = matchMedia('(pointer: coarse)').matches || (matchMedia('(hover: none)').matches && navigator.maxTouchPoints > 0); } catch (e) {}
  if (inner || full || phone || window.innerWidth < WIDE) {
    if (!inner && !full && !phone) watch(false);
    _flutter.loader.load();
    return;
  }
  landing();
  watch(true);

  // 창 크기가 기준을 넘나들면 알맞은 화면으로 다시 연다
  function watch(isLanding) {
    var t;
    window.addEventListener('resize', function () {
      clearTimeout(t);
      t = setTimeout(function () {
        if ((window.innerWidth >= WIDE) !== isLanding) location.reload();
        else if (isLanding) fit();
      }, 250);
    });
  }

  // 12-12 대표님: 오른쪽 틀을 휴대폰 말고 태블릿으로 — PC에서도 넓게 실제로 쓰게.
  // 줄여 보이기(확대·축소) 없이 틀 크기 자체를 화면에 맞춰, 안의 앱이 태블릿 폭으로 제 크기 글자로 돈다.
  function fit() {
    var ph = document.getElementById('nk-phone');
    if (!ph) return;
    var txt = document.querySelector('#nk .txt');
    var h = Math.max(520, window.innerHeight - 64 - 46); // 46 = 위 「실제 작동」 안내 줄
    var room = Math.min(window.innerWidth, 1560) - 96 - (txt ? txt.offsetWidth : 400) - 48;
    var w = Math.max(640, Math.min(760, room)); // 12-12 대표님: PC는 보완용이라 폭을 줄임 (940 → 760)
    ph.style.width = w + 'px';
    ph.style.height = h + 'px';
    var wrap = document.getElementById('nk-phone-wrap');
    wrap.style.width = w + 'px';
  }

  function landing() {
    var A = 'assets/assets/icons/';
    var feats = [
      ['weather.png', '날씨·미세먼지'],
      ['bus.png', '단지 앞 버스'],
      ['recycle.png', '분리수거 요일'],
      ['pharm.png', '문 연 약국'],
      ['parking.png', '공영주차장'],
      ['deals.png', '단지 실거래'],
      ['toilet.png', '가까운 화장실'],
      ['pet.png', '반려동물']
    ];
    var icons = feats.map(function (f) {
      return '<li><img src="' + A + f[0] + '" alt=""><span>' + f[1] + '</span></li>';
    }).join('');
    var src = location.pathname + (q ? q + '&' : '?') + 'in=1' + location.hash;
    var full = location.pathname + (q ? q + '&' : '?') + 'full=1' + location.hash;
    var expand = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M14 4h6v6M10 20H4v-6M20 4l-7 7M4 20l7-7"/></svg>';

    var css = '' +
      '@import url("https://cdn.jsdelivr.net/gh/orioncactus/pretendard@v1.3.9/dist/web/variable/pretendardvariable-dynamic-subset.min.css");' +
      'html,body{margin:0;height:100%;}' +
      '#nk{position:fixed;inset:0;overflow:auto;font-family:"Pretendard Variable",Pretendard,-apple-system,sans-serif;color:#17181C;' +
      'background:#fff;-webkit-font-smoothing:antialiased;}' +
      '#nk:before{content:"";position:fixed;right:-12vw;top:50%;width:62vw;height:62vw;transform:translateY(-50%);border-radius:50%;' +
      'background:radial-gradient(closest-side,rgba(23,146,79,.13),rgba(23,146,79,.05) 55%,rgba(255,255,255,0));pointer-events:none;}' +
      '#nk .in{position:relative;box-sizing:border-box;min-height:100%;max-width:1560px;margin:0 auto;padding:32px 48px;' +
      'display:flex;align-items:center;justify-content:center;gap:80px;}' +
      '#nk .txt{flex:none;width:400px;}' +
      '#nk .brand{display:flex;align-items:center;gap:10px;margin-bottom:56px;}' +
      '#nk .brand img{width:40px;height:40px;border-radius:11px;}' +
      '#nk .brand b{font-size:20px;font-weight:800;letter-spacing:-.4px;}' +
      '#nk .kick{font-size:15px;font-weight:600;color:#17924F;letter-spacing:-.2px;margin:0 0 14px;}' +
      '#nk h1{margin:0;letter-spacing:-2.2px;line-height:1.08;}' +
      '#nk h1 .l{display:block;font-size:40px;font-weight:300;color:#3A3D45;}' +
      '#nk h1 .b{display:block;font-size:58px;font-weight:800;}' +
      '#nk h1 .b i{font-style:normal;color:#17924F;}' +
      '#nk .sub{margin:20px 0 0;font-size:15.5px;line-height:1.55;color:#5E626C;letter-spacing:-.3px;}' +
      '#nk ul{list-style:none;padding:0;margin:44px 0 0;display:grid;grid-template-columns:repeat(4,1fr);gap:20px 8px;max-width:400px;}' +
      '#nk li{display:flex;flex-direction:column;align-items:center;gap:8px;font-size:13px;color:#4A4E57;letter-spacing:-.3px;transition:transform .25s;}' +
      '#nk li:hover{transform:translateY(-4px);}' +
      '#nk li img{width:46px;height:46px;object-fit:contain;}' +
      '#nk .more{margin:18px 0 0;font-size:13px;color:#9A9EA8;}' +
      '#nk .store{display:flex;gap:10px;margin-top:44px;}' +
      '#nk .store a,#nk .store span{display:inline-flex;align-items:center;gap:10px;height:52px;padding:0 18px;border-radius:12px;' +
      'text-decoration:none;font-size:15px;font-weight:700;letter-spacing:-.3px;box-sizing:border-box;}' +
      '#nk .store a{background:#17181C;color:#fff;transition:background .2s;}' +
      '#nk .store a:hover{background:#17924F;}' +
      '#nk .store a small,#nk .store span small{display:block;font-size:11px;font-weight:500;opacity:.7;margin-bottom:1px;}' +
      '#nk .store span{border:1px solid #DDE2E8;color:#9A9EA8;}' +
      '#nk .store svg{width:22px;height:22px;flex:none;}' +
      '#nk .foot{margin-top:56px;font-size:12px;color:#A3A7B0;}' +
      '#nk .foot a{color:#A3A7B0;text-decoration:none;margin-left:12px;}' +
      '#nk .foot a:hover{color:#17181C;}' +
      '#nk-phone-wrap{flex:none;position:relative;display:flex;flex-direction:column;gap:12px;}' +
      '#nk .live{display:flex;align-items:center;justify-content:space-between;height:34px;}' +
      '#nk .live p{margin:0;display:flex;align-items:center;gap:8px;font-size:13.5px;color:#4A4E57;letter-spacing:-.3px;}' +
      '#nk .live p b{color:#17924F;font-weight:700;}' +
      '#nk .live i{width:8px;height:8px;border-radius:50%;background:#17924F;box-shadow:0 0 0 0 rgba(23,146,79,.5);animation:nkPulse 1.8s infinite;}' +
      '#nk .live a{display:inline-flex;align-items:center;gap:6px;height:34px;padding:0 14px;border:1px solid #CFE6D9;border-radius:9px;' +
      'background:#fff;color:#17924F;font-size:13px;font-weight:700;text-decoration:none;letter-spacing:-.2px;transition:background .2s,color .2s;}' +
      '#nk .live a:hover{background:#17924F;color:#fff;border-color:#17924F;}' +
      '#nk .live a svg{width:15px;height:15px;}' +
      '@keyframes nkPulse{0%{box-shadow:0 0 0 0 rgba(23,146,79,.45)}70%{box-shadow:0 0 0 8px rgba(23,146,79,0)}100%{box-shadow:0 0 0 0 rgba(23,146,79,0)}}' +
      '#nk-phone{position:relative;width:760px;height:760px;box-sizing:border-box;' +
      'background:#111214;border-radius:36px;padding:16px;' +
      'box-shadow:0 0 0 2px #2A2C31,0 30px 80px rgba(20,41,29,.16),0 8px 24px rgba(0,0,0,.08);}' +
      '#nk-phone iframe{display:block;width:100%;height:100%;border:0;border-radius:22px;background:#fff;}' +
      '#nk .hint{position:absolute;left:0;right:0;bottom:-34px;text-align:center;font-size:12px;color:#A3A7B0;white-space:nowrap;}' +
      '@media (max-width:1440px){#nk .txt{width:340px}#nk h1 .l{font-size:34px}#nk h1 .b{font-size:48px}#nk ul{max-width:340px}#nk .in{padding:28px 32px;gap:64px}#nk .brand{margin-bottom:40px}#nk ul,#nk .store{margin-top:32px}}' +
      '@keyframes nkUp{from{opacity:0;transform:translateY(16px)}to{opacity:1;transform:none}}' +
      '#nk .txt>*{animation:nkUp .7s both}#nk .txt>*:nth-child(2){animation-delay:.06s}#nk .txt>*:nth-child(3){animation-delay:.12s}' +
      '#nk .txt>*:nth-child(4){animation-delay:.18s}#nk .txt>*:nth-child(5){animation-delay:.24s}#nk .txt>*:nth-child(6){animation-delay:.3s}';

    var play = '<svg viewBox="0 0 24 24"><path fill="#34A853" d="M3.6 2.3 13.4 12l-9.8 9.7c-.3-.2-.5-.6-.5-1.1V3.4c0-.5.2-.9.5-1.1z"/>' +
      '<path fill="#FBBC04" d="m16.7 15.3-3.3-3.3 3.3-3.3 3.8 2.2c1 .6 1 1.6 0 2.2z"/>' +
      '<path fill="#EA4335" d="M13.4 12 3.6 21.7c.3.2.8.2 1.3-.1l11.8-6.3z"/>' +
      '<path fill="#4285F4" d="M3.6 2.3c.3-.2.8-.2 1.3.1l11.8 6.3L13.4 12z"/></svg>';
    var apple = '<svg viewBox="0 0 24 24" fill="#B4B8C0"><path d="M16.4 12.6c0-2.4 2-3.6 2.1-3.7-1.1-1.7-2.9-1.9-3.5-1.9-1.5-.2-2.9.9-3.7.9-.8 0-1.9-.9-3.2-.8-1.6 0-3.1 1-4 2.4-1.7 3-.4 7.4 1.2 9.8.8 1.2 1.8 2.5 3 2.4 1.2 0 1.7-.8 3.1-.8 1.5 0 1.9.8 3.2.8 1.3 0 2.1-1.2 2.9-2.4.9-1.3 1.3-2.6 1.3-2.7 0 0-2.4-.9-2.4-4zM14 5.5c.7-.8 1.1-1.9 1-3-1 0-2.1.7-2.8 1.5-.6.7-1.2 1.8-1 2.9 1.1.1 2.1-.6 2.8-1.4z"/></svg>';

    var html = '<div class="in">' +
      '<div class="txt">' +
        '<div class="brand"><img src="icons/Icon-192.png" alt=""><b>니즈콕</b></div>' +
        '<p class="kick">우리 동네 생활정보 앱</p>' +
        '<h1><span class="l">우리 동네,</span><span class="b">필요한 것만 <i>콕</i></span></h1>' +
        '<p class="sub">단지 앞 버스, 분리수거 요일, 지금 문 연 약국, 날씨까지.<br>매일 찾아보던 동네 정보를 한 앱에 모았어요.</p>' +
        '<ul>' + icons + '</ul>' +
        '<div class="store">' +
          '<a href="https://play.google.com/store/apps/details?id=kr.designfeel.dongne" target="_blank" rel="noopener">' + play + '<div><small>지금 받기</small>Google Play</div></a>' +
          '<span>' + apple + '<div><small>준비 중</small>App Store</div></span>' +
        '</div>' +
        '<p class="foot">© 디자인필<a href="policy/privacy.html" target="_blank">개인정보처리방침</a><a href="policy/terms.html" target="_blank">이용약관</a></p>' +
      '</div>' +
      // 12-12 대표님: 견본처럼 보이지 않게 「실제로 쓸 수 있다」고 알리고, 틀을 풀어 전체 화면으로도 쓰게
      '<div id="nk-phone-wrap">' +
        '<div class="live"><p><i></i><b>실제로 작동하는 니즈콕</b>이에요 · 화면을 눌러 바로 써 보세요</p>' +
        '<a href="' + full + '">' + expand + '전체 화면으로 쓰기</a></div>' +
        '<div id="nk-phone"><iframe src="' + src + '" title="니즈콕 앱 화면" allow="geolocation; clipboard-write"></iframe></div>' +
      '</div>' +
    '</div>';

    var st = document.createElement('style');
    st.textContent = css;
    document.head.appendChild(st);
    var box = document.createElement('div');
    box.id = 'nk';
    box.innerHTML = html;
    document.body.appendChild(box);
    fit();
  }
})();

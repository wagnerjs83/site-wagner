// Tema, menu mobile, copiar código, busca/filtro de artigos,
// progresso de leitura e compartilhamento.
(function () {
  var root = document.documentElement;

  /* ---------- Tema claro/escuro ---------- */
  var nav = document.querySelector('.nav');
  if (nav) {
    var themeBtn = document.createElement('button');
    themeBtn.type = 'button';
    themeBtn.className = 'theme-toggle';
    var syncLabel = function () {
      var dark = root.dataset.theme !== 'light';
      themeBtn.textContent = dark ? '☀' : '☾';
      themeBtn.setAttribute('aria-label', dark ? 'Usar tema claro' : 'Usar tema escuro');
      themeBtn.title = themeBtn.getAttribute('aria-label');
    };
    syncLabel();
    themeBtn.addEventListener('click', function () {
      root.dataset.theme = root.dataset.theme === 'light' ? 'dark' : 'light';
      try { localStorage.setItem('theme', root.dataset.theme); } catch (e) {}
      syncLabel();
    });
    nav.insertBefore(themeBtn, nav.querySelector('.nav-toggle'));
    var social = document.createElement('div');
    social.className = 'social';
    social.innerHTML =
      '<a class="social-btn li" href="https://www.linkedin.com/in/wagnerjs83/" target="_blank" rel="noopener" aria-label="LinkedIn" title="LinkedIn"><svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M20.447 20.452h-3.554v-5.569c0-1.328-.027-3.037-1.852-3.037-1.853 0-2.136 1.445-2.136 2.939v5.667H9.351V9h3.414v1.561h.046c.477-.9 1.637-1.85 3.37-1.85 3.601 0 4.267 2.37 4.267 5.455v6.286zM5.337 7.433c-1.144 0-2.063-.926-2.063-2.065 0-1.138.92-2.063 2.063-2.063 1.14 0 2.064.925 2.064 2.063 0 1.139-.925 2.065-2.064 2.065zm1.782 13.019H3.555V9h3.564v11.452zM22.225 0H1.771C.792 0 0 .774 0 1.729v20.542C0 23.227.792 24 1.771 24h20.451C23.2 24 24 23.227 24 22.271V1.729C24 .774 23.2 0 22.222 0h.003z"/></svg></a>' +
      '<a class="social-btn yt" href="https://youtube.com/wagnerjs83" target="_blank" rel="noopener" aria-label="YouTube" title="YouTube"><svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M23.498 6.186a3.016 3.016 0 0 0-2.122-2.136C19.505 3.545 12 3.545 12 3.545s-7.505 0-9.377.505A3.017 3.017 0 0 0 .502 6.186C0 8.07 0 12 0 12s0 3.93.502 5.814a3.016 3.016 0 0 0 2.122 2.136c1.871.505 9.376.505 9.376.505s7.505 0 9.377-.505a3.015 3.015 0 0 0 2.122-2.136C24 15.93 24 12 24 12s0-3.93-.502-5.814zM9.545 15.568V8.432L15.818 12l-6.273 3.568z"/></svg></a>';
    nav.insertBefore(social, themeBtn);
  }

  /* ---------- Menu mobile ---------- */
  var toggle = document.querySelector('.nav-toggle');
  var links = document.querySelector('.nav-links');
  if (toggle && links) {
    toggle.addEventListener('click', function () {
      var open = links.classList.toggle('open');
      toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
  }

  /* ---------- Copiar código ---------- */
  document.querySelectorAll('.prose pre, .code-view pre').forEach(function (pre) {
    var btn = document.createElement('button');
    btn.className = 'copy';
    btn.type = 'button';
    btn.textContent = 'copiar';
    btn.addEventListener('click', function () {
      var code = pre.querySelector('code');
      var text = code ? code.innerText : pre.innerText;
      if (!navigator.clipboard) return;
      navigator.clipboard.writeText(text).then(function () {
        btn.textContent = 'copiado';
        setTimeout(function () { btn.textContent = 'copiar'; }, 1500);
      });
    });
    pre.appendChild(btn);
  });

  /* ---------- Busca + filtro de artigos ---------- */
  var cards = document.querySelectorAll('[data-tags]');
  if (cards.length) {
    var filters = document.querySelectorAll('.filters button');
    var search = document.getElementById('busca');
    var empty = document.getElementById('sem-resultado');
    var params = new URLSearchParams(location.search);
    var current = params.get('tag') || 'all';

    var norm = function (s) {
      return s.toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
    };
    var apply = function () {
      var q = search ? norm(search.value.trim()) : '';
      var shown = 0;
      cards.forEach(function (card) {
        var okTag = current === 'all' || card.dataset.tags.split(' ').indexOf(current) !== -1;
        var okText = !q || norm(card.innerText).indexOf(q) !== -1;
        card.hidden = !(okTag && okText);
        if (!card.hidden) shown++;
      });
      filters.forEach(function (x) { x.setAttribute('aria-pressed', x.dataset.tag === current ? 'true' : 'false'); });
      if (empty) empty.hidden = shown !== 0;
    };
    filters.forEach(function (b) {
      b.addEventListener('click', function () { current = b.dataset.tag; apply(); });
    });
    if (search) search.addEventListener('input', apply);
    apply();
  }

  /* ---------- Artigo: progresso de leitura + compartilhar ---------- */
  var prose = document.querySelector('.prose');
  if (prose) {
    var bar = document.createElement('div');
    bar.className = 'progress';
    document.body.appendChild(bar);
    var onScroll = function () {
      var r = prose.getBoundingClientRect();
      var total = r.height - innerHeight;
      var pct = total > 0 ? Math.min(100, Math.max(0, (-r.top / total) * 100)) : 100;
      bar.style.width = pct + '%';
    };
    addEventListener('scroll', onScroll, { passive: true });
    onScroll();

    var author = prose.querySelector('.author-box');
    if (author) {
      var share = document.createElement('div');
      share.className = 'share';
      var url = location.href.split('#')[0];
      share.innerHTML =
        '<span>Gostou? Compartilhe com quem administra AD:</span>' +
        '<a class="btn" target="_blank" rel="noopener" href="https://www.linkedin.com/sharing/share-offsite/?url=' +
        encodeURIComponent(url) + '">Compartilhar no LinkedIn</a>' +
        '<button type="button" class="btn" data-copy-link>Copiar link</button>';
      author.parentNode.insertBefore(share, author);
      share.querySelector('[data-copy-link]').addEventListener('click', function (e) {
        if (!navigator.clipboard) return;
        navigator.clipboard.writeText(url).then(function () {
          e.target.textContent = 'Link copiado';
          setTimeout(function () { e.target.textContent = 'Copiar link'; }, 1500);
        });
      });
    }
  }

  var y = document.getElementById('year');
  if (y) y.textContent = new Date().getFullYear();
})();

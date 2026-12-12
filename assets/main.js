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

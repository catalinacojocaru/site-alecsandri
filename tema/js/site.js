/* Colegiul Național „Vasile Alecsandri” Iași – scripturile site-ului */
(function () {
  'use strict';

  // ---- meniul pentru telefon și submeniurile
  var header = document.querySelector('.header');
  var menuBtn = document.querySelector('.menu-btn');
  if (header && menuBtn) {
    menuBtn.addEventListener('click', function () {
      var open = header.classList.toggle('is-menu-open');
      menuBtn.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
  }
  Array.prototype.forEach.call(document.querySelectorAll('.nav__toggle'), function (btn) {
    btn.addEventListener('click', function () {
      var item = btn.closest('.nav__item');
      var open = !item.classList.contains('is-open');
      Array.prototype.forEach.call(document.querySelectorAll('.nav__item.is-open'), function (other) {
        if (other !== item) {
          other.classList.remove('is-open');
          var b = other.querySelector('.nav__toggle');
          if (b) b.setAttribute('aria-expanded', 'false');
        }
      });
      item.classList.toggle('is-open', open);
      btn.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
  });
  document.addEventListener('keydown', function (e) {
    if (e.key !== 'Escape') return;
    Array.prototype.forEach.call(document.querySelectorAll('.nav__item.is-open'), function (item) {
      item.classList.remove('is-open');
      var b = item.querySelector('.nav__toggle');
      if (b) b.setAttribute('aria-expanded', 'false');
    });
  });
  document.addEventListener('click', function (e) {
    if (e.target.closest('.nav__item')) return;
    Array.prototype.forEach.call(document.querySelectorAll('.nav__item.is-open'), function (item) {
      if (window.matchMedia('(min-width: 1181px)').matches) {
        item.classList.remove('is-open');
        var b = item.querySelector('.nav__toggle');
        if (b) b.setAttribute('aria-expanded', 'false');
      }
    });
  });

  // ---- adresele vechi de tip /evenimente?page=3 duc la pagina nouă
  var list = document.querySelector('[data-list-base]');
  if (list) {
    var m = /[?&]page=(\d+)/.exec(window.location.search);
    if (m && parseInt(m[1], 10) > 0) {
      var n = parseInt(m[1], 10) + 1;
      var max = parseInt(list.getAttribute('data-list-pages'), 10) || n;
      if (n > max) n = max;
      window.location.replace(list.getAttribute('data-list-base') + (n > 1 ? 'pagina/' + n + '/' : ''));
    }
  }

  // ---- alegerea anului școlar
  Array.prototype.forEach.call(document.querySelectorAll('select[data-go]'), function (sel) {
    sel.addEventListener('change', function () { if (sel.value) window.location.href = sel.value; });
  });

  // ---- copiază linkul
  Array.prototype.forEach.call(document.querySelectorAll('[data-copy-link]'), function (btn) {
    btn.addEventListener('click', function () {
      var done = function () { var t = btn.textContent; btn.textContent = 'Link copiat'; setTimeout(function () { btn.textContent = t; }, 1800); };
      if (navigator.clipboard) navigator.clipboard.writeText(window.location.href).then(done, done);
      else { window.prompt('Copiază linkul:', window.location.href); }
    });
  });
  Array.prototype.forEach.call(document.querySelectorAll('[data-print]'), function (btn) {
    btn.addEventListener('click', function () { window.print(); });
  });

  // ---- galeria foto mărită
  var galleries = document.querySelectorAll('.gallery');
  if (galleries.length) {
    var box = document.createElement('div');
    box.className = 'lightbox';
    box.setAttribute('role', 'dialog');
    box.setAttribute('aria-modal', 'true');
    box.setAttribute('aria-label', 'Fotografie mărită');
    box.innerHTML = '<img alt=""><p class="lightbox__count"></p>' +
      '<button class="lightbox__close" type="button" aria-label="Închide"><svg width="22" height="22" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6 6 18" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/></svg></button>' +
      '<button class="lightbox__prev" type="button" aria-label="Fotografia anterioară"><svg width="22" height="22" viewBox="0 0 24 24" aria-hidden="true"><path d="M15 5l-7 7 7 7" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg></button>' +
      '<button class="lightbox__next" type="button" aria-label="Fotografia următoare"><svg width="22" height="22" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 5l7 7-7 7" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg></button>';
    document.body.appendChild(box);
    var img = box.querySelector('img');
    var count = box.querySelector('.lightbox__count');
    var items = [], idx = 0, lastFocus = null;
    var show = function (i) {
      idx = (i + items.length) % items.length;
      img.src = items[idx].getAttribute('href');
      var t = items[idx].querySelector('img');
      img.alt = t ? t.alt : '';
      count.textContent = (idx + 1) + ' / ' + items.length;
    };
    var close = function () { box.classList.remove('is-open'); document.body.style.overflow = ''; if (lastFocus) lastFocus.focus(); };
    Array.prototype.forEach.call(galleries, function (g) {
      var links = g.querySelectorAll('a');
      Array.prototype.forEach.call(links, function (a, i) {
        a.addEventListener('click', function (e) {
          e.preventDefault();
          items = Array.prototype.slice.call(links);
          lastFocus = a;
          show(i);
          box.classList.add('is-open');
          document.body.style.overflow = 'hidden';
          box.querySelector('.lightbox__close').focus();
        });
      });
    });
    box.querySelector('.lightbox__close').addEventListener('click', close);
    box.querySelector('.lightbox__prev').addEventListener('click', function () { show(idx - 1); });
    box.querySelector('.lightbox__next').addEventListener('click', function () { show(idx + 1); });
    box.addEventListener('click', function (e) { if (e.target === box) close(); });
    document.addEventListener('keydown', function (e) {
      if (!box.classList.contains('is-open')) return;
      if (e.key === 'Escape') close();
      if (e.key === 'ArrowLeft') show(idx - 1);
      if (e.key === 'ArrowRight') show(idx + 1);
    });
    var x0 = null;
    box.addEventListener('touchstart', function (e) { x0 = e.touches[0].clientX; }, { passive: true });
    box.addEventListener('touchend', function (e) {
      if (x0 === null) return;
      var dx = e.changedTouches[0].clientX - x0;
      if (Math.abs(dx) > 40) show(idx + (dx < 0 ? 1 : -1));
      x0 = null;
    });
  }

  // ---- căutarea în site
  var results = document.getElementById('search-results');
  if (results) {
    var params = new URLSearchParams(window.location.search);
    var q = (params.get('q') || '').trim();
    var cat = (params.get('cat') || '').trim();
    var input = document.getElementById('search-q');
    var status = document.getElementById('search-status');
    if (input) input.value = q;
    var norm = function (s) {
      return (s || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/ş/g, 's').replace(/ţ/g, 't');
    };
    var esc = function (s) { return s.replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); };
    if (!q) {
      status.textContent = 'Scrie un cuvânt în caseta de mai sus.';
    } else {
      status.textContent = 'Caut…';
      fetch(results.getAttribute('data-index')).then(function (r) { return r.json(); }).then(function (data) {
        var terms = norm(q).split(/\s+/).filter(function (t) { return t.length > 1; });
        if (!terms.length) terms = [norm(q)];
        var found = [];
        data.forEach(function (p) {
          if (cat && (p.c || []).indexOf(cat) < 0) return;
          var t = norm(p.t), x = norm(p.x), score = 0;
          for (var i = 0; i < terms.length; i++) {
            var inT = t.indexOf(terms[i]) >= 0, inX = x.indexOf(terms[i]) >= 0;
            if (!inT && !inX) return;
            score += inT ? 10 : 1;
          }
          found.push({ p: p, s: score });
        });
        found.sort(function (a, b) { return b.s - a.s || (b.p.d || '').localeCompare(a.p.d || ''); });
        var label = cat ? ' în „' + cat + '”' : '';
        status.textContent = found.length ? (found.length === 1 ? 'Un rezultat' : found.length + ' rezultate') + ' pentru „' + q + '”' + label + '.' : 'Nu am găsit nimic pentru „' + q + '”' + label + '. Încearcă alt cuvânt.';
        var mark = function (s) {
          var ns = norm(s);
          if (ns.length !== s.length) return esc(s);
          var hits = [];
          terms.forEach(function (t) { var i = ns.indexOf(t); if (i >= 0) hits.push([i, i + t.length]); });
          hits.sort(function (a, b) { return a[0] - b[0]; });
          var out = '', pos = 0;
          hits.forEach(function (h) {
            if (h[0] < pos) return;
            out += esc(s.slice(pos, h[0])) + '<mark>' + esc(s.slice(h[0], h[1])) + '</mark>';
            pos = h[1];
          });
          return out + esc(s.slice(pos));
        };
        results.innerHTML = found.slice(0, 80).map(function (f) {
          var p = f.p;
          var snip = p.x.length > 220 ? p.x.slice(0, 220) + '…' : p.x;
          var meta = [(p.c || []).join(', '), p.dd].filter(Boolean).join(' · ');
          return '<a class="row-card" href="' + p.u + '"><span class="row-card__text">' +
            (meta ? '<span class="row-card__cat">' + esc(meta) + '</span>' : '') +
            '<span class="row-card__title">' + mark(p.t) + '</span>' +
            '<p class="row-card__snip">' + esc(snip) + '</p></span></a>';
        }).join('');
      }).catch(function () { status.textContent = 'Căutarea nu a putut fi încărcată. Reîncearcă peste câteva momente.'; });
    }
  }
})();

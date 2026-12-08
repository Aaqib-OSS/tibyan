/* altibyan.app home: the working reader and its player.
   Texts come verbatim from /api/quran/* (the app's own database); this file
   only shows them. Verse text is never animated or altered: each word is
   wrapped in its own span (the characters and spaces stay exactly as sent)
   so the word being recited can be marked. */
(function () {
  'use strict';
  var $ = function (sel, root) { return (root || document).querySelector(sel); };
  var $$ = function (sel, root) { return Array.prototype.slice.call((root || document).querySelectorAll(sel)); };

  /* ---------- share (works without the reader) ---------- */
  var share = $('[data-share]');
  if (share) share.addEventListener('click', function () {
    var url = share.dataset.url;
    if (navigator.share) { navigator.share({ title: document.title, url: url }).catch(function () {}); return; }
    if (navigator.clipboard) navigator.clipboard.writeText(url).then(function () { share.textContent = share.dataset.copied; });
  });

  /* ---------- the promise lights up line by line as it is read ---------- */
  var why = $('[data-reveal]');
  if (why && window.matchMedia('(prefers-reduced-motion: no-preference)').matches) {
    var lines = $$('span', why), raf = 0;
    var paint = function () {
      raf = 0;
      var r = why.getBoundingClientRect(), vh = window.innerHeight;
      var p = Math.min(1, Math.max(0, (vh * 0.95 - r.top) / (vh * 0.4)));
      lines.forEach(function (el, i) {
        el.style.setProperty('--o', Math.min(1, Math.max(0.22, p * lines.length - i)).toFixed(2));
      });
    };
    window.addEventListener('scroll', function () { if (!raf) raf = requestAnimationFrame(paint); }, { passive: true });
    paint();
  }

  /* ---------- tasmee demo (labelled, does not listen) ---------- */
  var demo = $('[data-tasmee-demo]');
  if (demo) {
    var steps = $$('[data-step]', $('[data-tasmee-steps]')), words = $$('.x-demo-verse span', demo), note = $('[data-demo-note]', demo);
    var demoTimer = 0, slip = Math.min(2, words.length - 1);
    if (words[slip]) words[slip].classList.add('is-slip');
    var still = !window.matchMedia('(prefers-reduced-motion: no-preference)').matches;
    var setStep = function (n) {
      clearInterval(demoTimer);
      demo.dataset.step = n;
      steps.forEach(function (b) { b.setAttribute('aria-pressed', String(Number(b.dataset.step) === n)); });
      note.textContent = note.dataset['n' + n];
      words.forEach(function (w) { w.classList.remove('is-said'); });
      if (n === 1) {
        var i = 0;
        if (still) { words.forEach(function (w) { w.classList.add('is-said'); }); return; }
        demoTimer = setInterval(function () {
          if (i < words.length) words[i++].classList.add('is-said');
          else { words.forEach(function (w) { w.classList.remove('is-said'); }); i = 0; }
        }, 650);
      }
    };
    // While on screen the demo walks its own steps (about 4 s each).
    var tour = 0, cur = 0;
    var next = function () {
      cur = (cur + 1) % 4; setStep(cur);
      tour = setTimeout(next, cur === 1 ? words.length * 650 + 1500 : 4000);
    };
    var stopTour = function () { clearTimeout(tour); tour = 0; };
    // A click jumps to that step; the tour carries on from there after a longer pause.
    var visible = false;
    steps.forEach(function (b) { b.addEventListener('click', function () {
      stopTour(); setStep(cur = Number(b.dataset.step));
      if (!still && visible) tour = setTimeout(next, cur === 1 ? words.length * 650 + 4000 : 7000);
    }); });
    setStep(0);
    if (!still && 'IntersectionObserver' in window) {
      new IntersectionObserver(function (es) {
        visible = es[0].isIntersecting;
        if (visible) { if (!tour) tour = setTimeout(next, 1600); } else { stopTour(); }
      }, { threshold: 0.5 }).observe(demo);
    }
  }

  /* ---------- a day with Tibyan: tabs ---------- */
  var daySec = $('[data-day]');
  if (daySec) {
    var tabs = $$('[data-day-tab]', daySec);
    var pickDay = function (t, focus) {
      tabs.forEach(function (b) {
        var on = b === t;
        b.setAttribute('aria-selected', String(on)); b.tabIndex = on ? 0 : -1;
        document.getElementById(b.getAttribute('aria-controls')).hidden = !on;
      });
      daySec.dataset.day = t.dataset.dayTab;
      if (focus) t.focus();
    };
    tabs.forEach(function (b, i) {
      b.addEventListener('click', function () { pickDay(b); });
      b.addEventListener('keydown', function (e) {
        var rtl = document.dir === 'rtl', d = { ArrowRight: rtl ? -1 : 1, ArrowLeft: rtl ? 1 : -1, Home: -99, End: 99 }[e.key];
        if (d == null) return;
        e.preventDefault();
        var j = d === -99 ? 0 : d === 99 ? tabs.length - 1 : (i + d + tabs.length) % tabs.length;
        pickDay(tabs[j], true);
      });
    });
  }

  var reader = $('[data-reader]');
  if (!reader) return;

  var S = JSON.parse($('#x-strings').textContent);
  var page = $('[data-page]', reader), flow = $('[data-flow]', reader), index = $('[data-surahs]', reader);
  var dock = $('[data-dock]'), audio = $('[data-audio]'), fill = $('[data-fill]'), seek = $('[data-seek]');
  var msg = $('[data-dock-msg]');
  var phone = window.matchMedia('(max-width: 720px)');

  var state = {
    surah: Number(reader.dataset.surah), mode: 'read', picked: null,
    reciter: Number($('[data-reciter-select]').value),
    timing: null,          // {surah, reciter, url, ayahs:[[n,start,end]]} of what is loaded in <audio>
    playingAyah: null,
    playingWord: null      // the marked .x-w element
  };
  var texts = {};          // surah id -> {n: verse text}, as received
  texts[state.surah] = {};
  $$('.x-ayah', flow).forEach(function (e) { texts[state.surah][e.dataset.n] = e.textContent; wordify(e); });

  /* Words as in the app's word timings: the verse's whitespace-separated
     words, without the closing verse-number mark and without ۞. */
  function wordify(el) {
    var parts = el.textContent.split(/(\s+)/), last = parts.length - 1, k = 0;
    while (last >= 0 && !parts[last].trim()) last--;
    el.textContent = '';
    parts.forEach(function (p, i) {
      if (!p) return;
      if (!p.trim() || i === last || p === '\u06DE') { el.appendChild(document.createTextNode(p)); return; }
      var w = document.createElement('span');
      w.className = 'x-w';
      w.dataset.w = ++k;
      w.textContent = p;
      el.appendChild(w);
    });
  }

  function surahButton(id) { return $('[data-pick="' + id + '"]', index); }
  function surahName(id) {
    var b = surahButton(id);
    return S.ar ? S.surah + ' ' + b.dataset.nameAr : b.dataset.nameEn;
  }
  function getJSON(url) {
    return fetch(url, { headers: { Accept: 'application/json' } }).then(function (r) {
      if (!r.ok) throw new Error(String(r.status));
      return r.json();
    });
  }
  function ayahEl(n) { return $('.x-ayah[data-n="' + n + '"]', flow); }

  /* ---------- the side pane ---------- */
  function setPane(view, open) {
    reader.dataset.pane = view;
    reader.classList.toggle('is-pane-open', !!open);
  }
  function restPane() {          // what the pane shows when nothing asks for it
    if (state.mode === 'reflect') setPane('tafsir', !phone.matches || state.picked != null);
    else if (state.mode === 'memorize') setPane('memo', true);
    else setPane('index', false);
  }
  $('[data-close-pane]', reader).addEventListener('click', function () {
    reader.classList.remove('is-pane-open');
    if (state.mode !== 'read') reader.dataset.pane = state.mode === 'reflect' ? 'tafsir' : 'memo';
  });
  $('[data-open-surahs]', reader).addEventListener('click', function () {
    var showing = reader.dataset.pane === 'index' && (!phone.matches || reader.classList.contains('is-pane-open'));
    if (showing && (phone.matches || state.mode !== 'read')) { restPane(); if (phone.matches) reader.classList.remove('is-pane-open'); return; }
    setPane('index', true);
    var cur = surahButton(state.surah);
    if (cur) cur.scrollIntoView({ block: 'center' });
  });

  /* ---------- modes ---------- */
  function setMode(mode) {
    state.mode = mode;
    reader.dataset.mode = mode;
    $$('[data-verbs] .x-verb', reader).forEach(function (b) {
      var on = b.dataset.mode === mode;
      b.classList.toggle('is-on', on);
      b.setAttribute('aria-pressed', String(on));
    });
    if (mode === 'memorize') hideAll();
    restPane();
    if (mode === 'reflect' && !phone.matches) pick(state.picked || 1);
  }
  $$('[data-verbs] .x-verb', reader).forEach(function (b) {
    b.addEventListener('click', function () { setMode(b.dataset.mode); });
  });

  /* ---------- verses ---------- */
  function pick(n) {
    $$('.x-ayah.is-picked', flow).forEach(function (e) { e.classList.remove('is-picked'); });
    var el = ayahEl(n);
    if (!el) return;
    state.picked = n;
    el.classList.add('is-picked');
    if (state.mode === 'reflect') showTafsir(n);
  }
  function onAyah(el, word) {
    var n = Number(el.dataset.n);
    if (state.mode === 'memorize') { el.classList.toggle('is-shown'); countShown(); return; }
    pick(n);
    if (isLoaded() && !audio.paused && state.timing.surah === state.surah) {
      var t = word && wordStart(n, Number(word.dataset.w));
      if (t != null) audio.currentTime = t; else seekToAyah(n);
    }
  }
  flow.addEventListener('click', function (e) {
    var el = e.target.closest('.x-ayah');
    if (el) onAyah(el, e.target.closest('.x-w'));
  });
  flow.addEventListener('keydown', function (e) {
    var el = e.target.closest('.x-ayah');
    if (el && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); onAyah(el); }
  });
  function countShown() {
    $('[data-memo-shown]', reader).textContent = $$('.x-ayah.is-shown', flow).length;
    $('[data-memo-total]', reader).textContent = $$('.x-ayah', flow).length;
  }
  function hideAll() { $$('.x-ayah.is-shown', flow).forEach(function (e) { e.classList.remove('is-shown'); }); countShown(); }
  $('[data-hide-all]', reader).addEventListener('click', hideAll);

  /* ---------- tafsir: the verse, then its interpretation ---------- */
  var tafsirTicket = 0;
  function showTafsir(n) {
    var ticket = ++tafsirTicket, text = $('[data-tafsir-text]', reader);
    $('[data-tafsir-ref]', reader).textContent = S.tafsir + ' · ' + S.ayah + ' ' + n;
    $('[data-tafsir-ayah]', reader).textContent = (texts[state.surah] || {})[n] || '';
    text.textContent = S.loading;
    setPane('tafsir', true);
    getJSON('/api/quran/tafsir/' + state.surah + '/' + n).then(function (d) {
      if (ticket === tafsirTicket) text.textContent = d.text;
    }).catch(function () {
      if (ticket === tafsirTicket) text.textContent = S.loadError;
    });
  }
  function clearTafsir() {
    tafsirTicket++;
    $('[data-tafsir-ref]', reader).textContent = '';
    $('[data-tafsir-ayah]', reader).textContent = '';
    $('[data-tafsir-text]', reader).textContent = S.tapForTafsir;
  }

  /* ---------- surah loading ---------- */
  function render(d) {
    var old = $('[data-basmala]', page);
    if (old) old.remove();
    if (d.basmala) {
      var b = document.createElement('p');
      b.className = 'x-basmala';
      b.setAttribute('data-basmala', '');
      b.textContent = d.basmala;
      page.insertBefore(b, flow);
    }
    flow.textContent = '';
    texts[d.id] = {};
    d.ayahs.forEach(function (a) {
      texts[d.id][a.n] = a.t;
      var s = document.createElement('span');
      s.className = 'x-ayah';
      s.setAttribute('role', 'button');
      s.tabIndex = 0;
      s.dataset.n = a.n;
      s.textContent = a.t;
      wordify(s);
      flow.appendChild(s);
      flow.appendChild(document.createTextNode(' '));
    });
  }
  function loadSurah(id, ayah) {
    page.classList.add('is-loading');
    return getJSON('/api/quran/surah/' + id).then(function (d) {
      state.surah = id;
      state.picked = null;
      reader.dataset.surah = id;
      $('[data-surah-name]', reader).textContent = surahName(id);
      $$('[data-pick]', index).forEach(function (b) { b.removeAttribute('aria-current'); });
      surahButton(id).setAttribute('aria-current', 'true');
      render(d);
      clearTafsir();
      countShown();
      page.scrollTop = 0;
      restPane();
      if (ayah) { pick(ayah); var el = ayahEl(ayah); if (el) page.scrollTop = Math.max(0, el.offsetTop - page.offsetTop - 40); }
      else if (state.mode === 'reflect' && !phone.matches) pick(1);
      markPlaying();
    }).catch(function () {
      flow.textContent = S.loadError;
    }).then(function () { page.classList.remove('is-loading'); });
  }

  /* ---------- surah index ---------- */
  index.addEventListener('click', function (e) {
    var b = e.target.closest('[data-pick]');
    if (!b) return;
    var id = Number(b.dataset.pick), wasPlaying = isLoaded() && !audio.paused;
    loadSurah(id).then(function () { if (wasPlaying) play(1); });
  });
  var strip = function (s) { return s.replace(/[ً-ٰٟـ]/g, '').replace(/[أإآٱ]/g, 'ا').toLowerCase(); };
  $('[data-surah-filter]', index).addEventListener('input', function (e) {
    var q = strip(e.target.value.trim());
    $$('[data-pick]', index).forEach(function (b) {
      var hit = !q || b.dataset.pick === q || strip(b.dataset.nameAr).indexOf(q) > -1 || b.dataset.nameEn.toLowerCase().indexOf(q) > -1;
      b.parentNode.hidden = !hit;
    });
  });

  /* ---------- search ---------- */
  var form = $('[data-search]', reader), results = $('[data-results]', form), searchBtn = $('[data-toggle-search]', reader);
  var searchTimer = 0, searchTicket = 0;
  searchBtn.addEventListener('click', function () {
    form.hidden = !form.hidden;
    searchBtn.setAttribute('aria-expanded', String(!form.hidden));
    if (!form.hidden) $('input', form).focus();
  });
  form.addEventListener('submit', function (e) { e.preventDefault(); });
  $('input', form).addEventListener('input', function (e) {
    clearTimeout(searchTimer);
    var q = e.target.value.trim(), ticket = ++searchTicket;
    if (q.length < 2) { results.textContent = ''; return; }
    searchTimer = setTimeout(function () {
      getJSON('/api/quran/search?q=' + encodeURIComponent(q)).then(function (d) {
        if (ticket !== searchTicket) return;
        results.textContent = '';
        if (!d.results.length) { empty(S.noResults); return; }
        d.results.forEach(function (r) {
          var li = document.createElement('li'), b = document.createElement('button');
          var where = document.createElement('b'), t = document.createElement('span');
          b.type = 'button';
          where.textContent = (S.ar ? S.surah + ' ' + r.name_ar : r.name_en) + ' · ' + S.ayah + ' ' + r.n;
          t.textContent = r.t;
          t.lang = 'ar';
          b.appendChild(where); b.appendChild(t); li.appendChild(b); results.appendChild(li);
          b.addEventListener('click', function () {
            form.hidden = true;
            searchBtn.setAttribute('aria-expanded', 'false');
            if (state.mode === 'memorize') setMode('read');
            loadSurah(r.s, r.n);
          });
        });
      }).catch(function () { if (ticket === searchTicket) { results.textContent = ''; empty(S.loadError); } });
    }, 260);
  });
  function empty(text) {
    var li = document.createElement('li');
    li.className = 'x-empty';
    li.textContent = text;
    results.appendChild(li);
  }

  /* ---------- player ---------- */
  function isLoaded() { return !!state.timing && !!audio.getAttribute('src'); }
  function total() {
    if (isFinite(audio.duration) && audio.duration > 0) return audio.duration;
    var a = state.timing && state.timing.ayahs;
    return a && a.length ? a[a.length - 1][2] / 1000 : 0;
  }
  function ayahAt(sec) {
    var a = state.timing.ayahs, ms = sec * 1000, lo = 0, hi = a.length - 1, hit = null;
    while (lo <= hi) {
      var mid = (lo + hi) >> 1;
      if (ms < a[mid][1]) hi = mid - 1; else { hit = a[mid]; lo = mid + 1; }
    }
    return hit ? hit[0] : null;
  }
  // the word playing at sec: the last one started, while its verse plays
  function wordAt(sec) {
    var w = state.timing.words, ms = sec * 1000, lo = 0, hi = w.length - 1, hit = null;
    while (lo <= hi) {
      var mid = (lo + hi) >> 1;
      if (ms < w[mid][2]) hi = mid - 1; else { hit = w[mid]; lo = mid + 1; }
    }
    return hit && hit[0] === state.playingAyah ? hit : null;
  }
  function wordStart(n, k) {
    var w = state.timing.words;
    for (var i = 0; i < w.length; i++) if (w[i][0] === n && w[i][1] === k) return w[i][2] / 1000;
    return null;
  }
  function markWord() {
    var el = null;
    if (isLoaded() && state.timing.words.length && state.timing.surah === state.surah && state.playingAyah != null) {
      var hit = wordAt(audio.currentTime), a = hit && ayahEl(hit[0]);
      el = a ? $('.x-w[data-w="' + hit[1] + '"]', a) : null;
    }
    if (el !== state.playingWord) {
      if (state.playingWord) state.playingWord.classList.remove('is-word');
      if (el) el.classList.add('is-word');
      state.playingWord = el;
    }
    // the listen stage shows the playing verse of whatever surah is loaded
    var st = null;
    if (isLoaded() && state.timing.words.length && state.playingAyah != null) {
      var h = wordAt(audio.currentTime);
      st = h ? $('.x-w[data-w="' + h[1] + '"]', $('[data-stage-text]')) : null;
    }
    if (st === state.stageWord) return;
    if (state.stageWord) state.stageWord.classList.remove('is-word');
    if (st) st.classList.add('is-word');
    state.stageWord = st;
  }
  var wordRaf = 0;
  function wordLoop() {
    wordRaf = 0;
    if (!isLoaded() || audio.paused || !state.timing.words.length) return;
    markWord();
    wordRaf = requestAnimationFrame(wordLoop);
  }
  function startWords() { if (!wordRaf) wordRaf = requestAnimationFrame(wordLoop); }
  function startOf(n) {
    var a = state.timing.ayahs;
    for (var i = 0; i < a.length; i++) if (a[i][0] === n) return a[i][1] / 1000;
    return 0;
  }
  function drawTicks() {
    var bar = $('[data-bar]', dock), a = state.timing.ayahs, end = a.length ? a[a.length - 1][2] : 0;
    $$('i', bar).forEach(function (t) { t.remove(); });
    if (!end || a.length > 300) return;
    a.forEach(function (t) {
      if (t[0] < 2) return;
      var i = document.createElement('i');
      i.style.insetInlineStart = (t[1] / end * 100) + '%';
      bar.insertBefore(i, seek);
    });
  }
  function setIcons(playing) {
    document.body.classList.toggle('is-playing', playing);
    $$('[data-play]').forEach(function (b) {
      // only the buttons that speak for what is loaded show «pause»
      var mine = playing && (b.closest('[data-dock]') || b.closest('[data-stage]') || state.timing.surah === state.surah);
      $('[data-icon-play]', b).toggleAttribute('hidden', !!mine);    // SVG has no .hidden property
      $('[data-icon-pause]', b).toggleAttribute('hidden', !mine);
    });
    var label = $('[data-stage-play-label]');
    label.textContent = playing ? label.dataset.pauseText : label.dataset.playText;
  }
  function markReciter() {
    $$('[data-reciter]').forEach(function (b) {
      b.setAttribute('aria-pressed', String(isLoaded() && Number(b.dataset.reciter) === state.reciter));
    });
    $('[data-reciter-select]').value = String(state.reciter);
  }
  function markPlaying() {
    $$('.x-ayah.is-playing', flow).forEach(function (e) { e.classList.remove('is-playing'); });
    if (state.playingWord && !flow.contains(state.playingWord)) state.playingWord = null;
    markWord();
    if (!isLoaded() || state.timing.surah !== state.surah || state.playingAyah == null) return;
    var el = ayahEl(state.playingAyah);
    if (!el) return;
    el.classList.add('is-playing');
    // follow the recitation inside the reader only (never scroll the whole page)
    var top = el.offsetTop - page.offsetTop, view = page.clientHeight;
    if (top < page.scrollTop || top + el.offsetHeight > page.scrollTop + view) page.scrollTop = Math.max(0, top - view / 3);
  }
  function showNow() {
    var ref = $('[data-stage-ref]'), text = $('[data-stage-text]'), hint = $('[data-stage-hint]');
    if (!isLoaded()) {
      ref.textContent = ref.dataset.idle; text.textContent = ''; hint.hidden = false;
      return;
    }
    var n = state.playingAyah, name = surahName(state.timing.surah), where = n ? S.ayah + ' ' + n : S.opening;
    $('[data-now-surah]', dock).textContent = name;
    $('[data-now-ayah]', dock).textContent = where;
    $('[data-surah-select]').value = String(state.timing.surah);
    ref.textContent = name + ' · ' + where;
    text.textContent = n ? ((texts[state.timing.surah] || {})[n] || '') : '';
    state.stageWord = null;
    if (n && state.timing.words.length) wordify(text);
    hint.hidden = true;
  }
  $('[data-stage-ref]').dataset.idle = $('[data-stage-ref]').textContent;

  function load(surah, reciter) {
    msg.textContent = '';
    return getJSON('/api/quran/timing/' + reciter + '/' + surah).then(function (d) {
      // words: [[ayah, word, start, end]] when this recitation has word timings, else verses only
      state.timing = { surah: surah, reciter: reciter, url: d.url, ayahs: d.ayahs, words: d.words || [] };
      state.reciter = reciter;
      state.playingAyah = null;
      audio.src = d.url;
      dock.hidden = false;
      document.body.classList.add('has-dock');
      drawTicks(); markReciter(); showNow(); loadPeaks(); session();
    });
  }
  function play(fromAyah) {
    var need = !isLoaded() || state.timing.surah !== state.surah || state.timing.reciter !== state.reciter;
    var ready = need ? load(state.surah, state.reciter) : Promise.resolve();
    return ready.then(function () {
      if (fromAyah && fromAyah > 1) seekToAyah(fromAyah);
      return audio.play();
    }).catch(function (e) {
      if (e && e.name === 'AbortError') return;
      dock.hidden = false;
      msg.textContent = S.audioError;
      setIcons(false);
    });
  }
  function seekToAyah(n) {
    var t = startOf(n);
    try { audio.currentTime = t; } catch (e) {
      audio.addEventListener('loadedmetadata', function once() { audio.removeEventListener('loadedmetadata', once); audio.currentTime = t; });
    }
  }
  function resumeOrPause() { if (audio.paused) audio.play().catch(function () {}); else audio.pause(); }
  function toggle() {
    if (isLoaded() && state.timing.surah === state.surah && state.timing.reciter === state.reciter) resumeOrPause();
    else play(state.picked);
  }
  $$('[data-play]').forEach(function (b) {
    b.addEventListener('click', function () {
      // the dock and the stage drive what is loaded; the reader button drives the open surah
      if ((b.closest('[data-dock]') || b.closest('[data-stage]')) && isLoaded()) resumeOrPause();
      else toggle();
    });
  });
  $$('[data-reciter]').forEach(function (b) {
    b.addEventListener('click', function () {
      var id = Number(b.dataset.reciter);
      if (isLoaded() && id === state.reciter && state.timing.surah === state.surah) { toggle(); return; }
      state.reciter = id;
      play(state.picked);
    });
  });
  $('[data-reciter-select]').addEventListener('change', function (e) {
    var at = state.playingAyah, surah = state.timing ? state.timing.surah : state.surah;
    state.reciter = Number(e.target.value);
    load(surah, state.reciter).then(function () { if (at) seekToAyah(at); return audio.play(); }).catch(function () { msg.textContent = S.audioError; });
  });
  $('[data-surah-select]').addEventListener('change', function (e) {
    loadSurah(Number(e.target.value)).then(function () { play(1); });
  });
  $('[data-volume]').addEventListener('input', function (e) { audio.volume = e.target.value / 100; });
  function step(dir) {
    if (!isLoaded()) return;
    var a = state.timing.ayahs, cur = state.playingAyah == null ? 0 : state.playingAyah, idx = 0;
    for (var i = 0; i < a.length; i++) if (a[i][0] === cur) idx = i;
    var next = a[Math.min(a.length - 1, Math.max(0, idx + dir))];
    if (next) audio.currentTime = next[1] / 1000;
  }
  $('[data-prev]', dock).addEventListener('click', function () { step(-1); });
  $('[data-next]', dock).addEventListener('click', function () { step(1); });
  $('[data-stop]', dock).addEventListener('click', function () {
    audio.pause();
    audio.removeAttribute('src');
    audio.load();
    state.timing = null; state.playingAyah = null;
    dock.hidden = true;
    document.body.classList.remove('has-dock');
    setIcons(false); markReciter(); markPlaying(); showNow();
  });
  seek.addEventListener('input', function () {
    var t = total();
    if (isLoaded() && t) audio.currentTime = seek.value / 1000 * t;
  });
  function buffering(on) {
    dock.classList.toggle('is-buffering', on);
    if (on) msg.textContent = S.buffering; else if (msg.textContent === S.buffering) msg.textContent = '';
  }
  audio.addEventListener('waiting', function () { buffering(true); });
  audio.addEventListener('loadstart', function () { if (audio.getAttribute('src')) buffering(true); });
  audio.addEventListener('playing', function () { buffering(false); });
  audio.addEventListener('canplay', function () { buffering(false); });
  audio.addEventListener('play', function () { setIcons(true); startWords(); });
  audio.addEventListener('pause', function () { setIcons(false); });
  audio.addEventListener('ended', function () { setIcons(false); });
  audio.addEventListener('error', function () {
    if (!audio.getAttribute('src')) return;
    dock.classList.remove('is-buffering');
    msg.textContent = S.audioError;
    setIcons(false);
  });
  audio.addEventListener('timeupdate', function () {
    if (!isLoaded()) return;
    var t = total(), now = audio.currentTime;
    if (t) { fill.style.width = (now / t * 100) + '%'; seek.value = Math.round(now / t * 1000); }
    var n = ayahAt(now);
    if (n === 0) n = null;
    if (n !== state.playingAyah) { state.playingAyah = n; showNow(); markPlaying(); }
    else markWord();   // seeks while paused; the frame loop does the rest
  });

  /* ---------- waveform, times, skip, media session ---------- */
  var wave = $('[data-wave]'), canvas = $('[data-wave-canvas]'), waveSeek = $('[data-wave-seek]');
  var track = canvas.parentNode, peaks = null, peaksKey = '', bars = null;
  function fmt(sec) {
    if (!isFinite(sec) || sec < 0) sec = 0;
    var h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), x = Math.floor(sec % 60);
    return (h ? h + ':' + (m < 10 ? '0' : '') : '') + m + ':' + (x < 10 ? '0' : '') + x;
  }
  function times() {
    var now = isLoaded() ? audio.currentTime : 0, t = isLoaded() ? total() : 0;
    $$('[data-t-now]').forEach(function (e) { e.textContent = fmt(now); });
    $$('[data-t-total]').forEach(function (e) { e.textContent = fmt(t); });
    if (t) waveSeek.value = Math.round(now / t * 1000);
  }
  function makeBars() {
    var w = track.clientWidth, n = Math.max(40, Math.floor(w / 4));
    bars = new Float32Array(n);
    if (!peaks || !peaks.length) return;
    var per = peaks.length / n;
    for (var i = 0; i < n; i++) {
      var a = Math.floor(i * per), b = Math.max(a + 1, Math.floor((i + 1) * per)), m = 0;
      for (var j = a; j < b && j < peaks.length; j++) if (peaks[j] > m) m = peaks[j];
      bars[i] = m / 255;
    }
  }
  function drawWave() {
    if (!peaks || track.hidden) return;
    var dpr = window.devicePixelRatio || 1, w = track.clientWidth, h = track.clientHeight;
    if (!w) return;
    if (canvas.width !== Math.round(w * dpr)) { canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr); makeBars(); }
    var c = canvas.getContext('2d'), n = bars.length, bw = w / n, t = total();
    var done = t ? audio.currentTime / t : 0, rtl = getComputedStyle(track).direction === 'rtl';
    c.setTransform(dpr, 0, 0, dpr, 0, 0);
    c.clearRect(0, 0, w, h);
    for (var i = 0; i < n; i++) {
      var v = Math.max(0.04, bars[i]), bh = v * (h - 4), x = rtl ? w - (i + 1) * bw : i * bw;
      c.fillStyle = i / n < done ? '#0A4F4A' : 'rgba(10,79,74,0.22)';
      c.fillRect(x + 0.5, (h - bh) / 2, Math.max(1, bw - 1.5), bh);
    }
  }
  function loadPeaks() {
    var key = state.timing.reciter + '/' + state.timing.surah;
    wave.hidden = false;
    if (key === peaksKey) { drawWave(); return; }
    peaksKey = key; peaks = null; track.hidden = true; wave.classList.add('is-loading');
    fetch('/api/quran/peaks/' + key).then(function (r) { return r.ok ? r.arrayBuffer() : null; }).then(function (buf) {
      if (key !== peaksKey) return;
      wave.classList.remove('is-loading');
      if (!buf || !buf.byteLength) return;      // no measured waveform: show none
      peaks = new Uint8Array(buf); track.hidden = false; canvas.width = 0; drawWave();
    }).catch(function () { wave.classList.remove('is-loading'); });
  }
  waveSeek.addEventListener('input', function () {
    var t = total();
    if (isLoaded() && t) audio.currentTime = waveSeek.value / 1000 * t;
  });
  $$('[data-skip]').forEach(function (b) {
    b.addEventListener('click', function () {
      if (!isLoaded()) return;
      audio.currentTime = Math.min(total(), Math.max(0, audio.currentTime + Number(b.dataset.skip)));
    });
  });
  if (!$('[data-dock] [data-skip]')) {
    var ctl = $('.x-dock-ctl', dock);
    [-10, 10].forEach(function (d) {
      var src = $('[data-skip="' + d + '"]'), b = src.cloneNode(true);
      b.addEventListener('click', function () { if (isLoaded()) audio.currentTime = Math.min(total(), Math.max(0, audio.currentTime + d)); });
      if (d < 0) ctl.insertBefore(b, ctl.firstChild); else ctl.appendChild(b);
    });
  }
  window.addEventListener('resize', function () { canvas.width = 0; drawWave(); });
  function session() {
    if (!('mediaSession' in navigator) || !isLoaded()) return;
    var name = surahName(state.timing.surah), who = (($('[data-reciter-select] option[value="' + state.reciter + '"]') || {}).textContent || '');
    try {
      navigator.mediaSession.metadata = new MediaMetadata({ title: name, artist: who, album: S.ar ? 'تبيان' : 'Tibyan',
        artwork: [{ src: '/static/icon-512.png', sizes: '512x512', type: 'image/png' }] });
    } catch (e) {}
  }
  if ('mediaSession' in navigator) {
    var ms = navigator.mediaSession, set = function (a, f) { try { ms.setActionHandler(a, f); } catch (e) {} };
    set('play', function () { audio.play().catch(function () {}); });
    set('pause', function () { audio.pause(); });
    set('seekbackward', function () { audio.currentTime = Math.max(0, audio.currentTime - 10); });
    set('seekforward', function () { audio.currentTime = Math.min(total(), audio.currentTime + 10); });
    set('previoustrack', function () { step(-1); });
    set('nexttrack', function () { step(1); });
  }
  audio.addEventListener('loadedmetadata', function () { times(); session(); canvas.width = 0; drawWave(); });
  audio.addEventListener('timeupdate', function () { times(); drawWave(); });
  audio.addEventListener('emptied', function () { if (!isLoaded()) { wave.hidden = true; times(); } });

  phone.addEventListener('change', restPane);
  countShown();
})();

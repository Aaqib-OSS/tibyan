/* Progressive enhancement: every screenshot is also a direct image link. */
(() => {
  const dialog = document.querySelector('[data-screenshot-viewer]');
  if (typeof dialog?.showModal !== 'function') return;

  const find = selector => dialog.querySelector(selector);
  const cards = [...document.querySelectorAll('.feature-detail-media a')];
  const viewport = find('[data-viewer-viewport]');
  const image = find('[data-viewer-image]');
  const title = find('#screenshot-title');
  const previous = find('[data-viewer-prev]');
  const next = find('[data-viewer-next]');
  const smaller = find('[data-viewer-smaller]');
  const larger = find('[data-viewer-larger]');
  let index = 0;
  let trigger;
  let scale = 0;
  let drag;

  function fitScale() {
    if (!image.naturalWidth) return 1;
    return Math.min(1, viewport.clientWidth / image.naturalWidth,
      viewport.clientHeight / image.naturalHeight);
  }

  function resize(requested = scale, keepCenter = false) {
    const fit = fitScale();
    const oldWidth = image.offsetWidth;
    const oldHeight = image.offsetHeight;
    const x = (viewport.scrollLeft + viewport.clientWidth / 2) / Math.max(1, oldWidth);
    const y = (viewport.scrollTop + viewport.clientHeight / 2) / Math.max(1, oldHeight);
    scale = requested ? Math.min(3, Math.max(fit, requested)) : 0;
    const effective = scale || fit;
    image.style.width = image.naturalWidth ? `${Math.floor(image.naturalWidth * effective)}px` : '';
    smaller.disabled = effective <= fit;
    larger.disabled = effective >= 3;
    if (keepCenter) {
      viewport.scrollTo(x * image.offsetWidth - viewport.clientWidth / 2,
        y * image.offsetHeight - viewport.clientHeight / 2);
    } else {
      viewport.scrollTo(0, 0);
    }
  }

  function show(position) {
    index = position;
    scale = 0;
    const link = cards[index];
    image.alt = link.querySelector('img').alt;
    title.textContent = image.alt;
    image.style.width = '';
    image.src = link.href;
    previous.disabled = index === 0;
    next.disabled = index === cards.length - 1;
    if (image.complete) resize();
  }

  cards.forEach((link, position) => {
    link.setAttribute('aria-haspopup', 'dialog');
    link.addEventListener('click', event => {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      trigger = link;
      dialog.showModal();
      show(position);
    });
  });
  image.addEventListener('load', () => resize());
  find('[data-viewer-close]').addEventListener('click', () => dialog.close());
  dialog.addEventListener('click', event => {
    if (event.target === dialog) dialog.close();
  });
  dialog.addEventListener('close', () => trigger?.focus({ preventScroll: true }));
  previous.addEventListener('click', () => show(index - 1));
  next.addEventListener('click', () => show(index + 1));
  smaller.addEventListener('click', () => resize((scale || fitScale()) / 1.4, true));
  larger.addEventListener('click', () => resize((scale || fitScale()) * 1.4, true));
  find('[data-viewer-fit]').addEventListener('click', () => resize(0));
  find('[data-viewer-original]').addEventListener('click', () => resize(1, true));
  window.addEventListener('resize', () => { if (dialog.open) resize(); });

  viewport.addEventListener('pointerdown', event => {
    if (event.pointerType !== 'mouse' || event.button !== 0 ||
      (viewport.scrollWidth <= viewport.clientWidth && viewport.scrollHeight <= viewport.clientHeight)) return;
    if (event.target !== image) return;
    drag = { x: event.clientX, y: event.clientY };
    viewport.setPointerCapture(event.pointerId);
    viewport.classList.add('is-dragging');
  });
  viewport.addEventListener('pointermove', event => {
    if (!drag) return;
    viewport.scrollBy(drag.x - event.clientX, drag.y - event.clientY);
    drag = { x: event.clientX, y: event.clientY };
  });
  viewport.addEventListener('lostpointercapture', () => {
    drag = undefined;
    viewport.classList.remove('is-dragging');
  });
})();

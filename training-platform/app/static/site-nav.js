(function () {
  const bar = document.querySelector('.x-site-bar');
  if (bar) {
    function updateBar() {
      bar.classList.toggle('is-scrolled', window.scrollY > 2);
    }
    window.addEventListener('scroll', updateBar, { passive: true });
    window.addEventListener('pageshow', updateBar);
    updateBar();
  }

  const button = document.querySelector('.x-menu-toggle');
  const drawer = document.getElementById('site-drawer');
  if (!button || !drawer || typeof drawer.showModal !== 'function') return;

  const narrow = window.matchMedia('(max-width: 760px)');
  button.closest('.x-top').classList.add('x-top-has-drawer');
  button.hidden = false;

  button.addEventListener('click', function () {
    drawer.showModal();
    button.setAttribute('aria-expanded', 'true');
  });
  drawer.querySelector('.x-menu-close').addEventListener('click', function () {
    drawer.close();
  });
  drawer.addEventListener('close', function () {
    button.setAttribute('aria-expanded', 'false');
  });
  drawer.addEventListener('click', function (event) {
    if (event.target.closest('a')) {
      drawer.close();
      return;
    }
    if (event.target !== drawer) return;
    const bounds = drawer.getBoundingClientRect();
    if (event.clientX < bounds.left || event.clientX > bounds.right ||
        event.clientY < bounds.top || event.clientY > bounds.bottom) {
      drawer.close();
    }
  });
  narrow.addEventListener('change', function (event) {
    if (!event.matches && drawer.open) drawer.close();
  });
})();

// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only
(() => {
  // The index, headings and content work without JavaScript.
  const outline = document.getElementById('guide-outline');
  const sidebar = matchMedia('(min-width: 821px)');
  const arrange = () => { outline.open = sidebar.matches; };
  arrange();
  sidebar.addEventListener('change', arrange);
  const items = new Map();
  for (const link of outline.querySelectorAll('a[href^="#"]')) {
    const heading = document.getElementById(link.hash.slice(1));
    if (heading) items.set(heading, link);
    link.addEventListener('click', event => {
      if (sidebar.matches || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      outline.open = false;
    });
  }

  const track = entries => {
    for (const entry of entries) if (entry.isIntersecting) {
      for (const [heading, link] of items) {
        if (heading === entry.target) link.setAttribute('aria-current', 'location');
        else link.removeAttribute('aria-current');
      }
    }
  };
  const observer = new IntersectionObserver(track, {rootMargin:'-64px 0px -70% 0px'});
  for (const heading of items.keys()) observer.observe(heading);
})();

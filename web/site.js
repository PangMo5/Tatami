// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only
(() => {
  document.querySelectorAll('[data-language-picker]').forEach(picker => {
    picker.addEventListener('change', () => {
      const target = new URL(picker.value, location.href);
      target.hash = location.hash;
      location.assign(target);
    });
  });
  document.querySelectorAll('[data-language-link]').forEach(link => link.addEventListener('click', () => {
    const target = new URL(link.href);
    target.hash = location.hash;
    link.href = target.href;
  }));
  document.querySelectorAll('[data-copy-command]').forEach(button => {
    const label = button.textContent;
    let restore;
    let revision = 0;
    button.addEventListener('click', async () => {
      const current = ++revision;
      clearTimeout(restore);
      let copied = false;
      try {
        await navigator.clipboard.writeText(button.dataset.copyCommand);
        copied = true;
      } catch {
        if (current !== revision) return;
        const command = button.parentElement.querySelector('code');
        const selection = window.getSelection();
        const range = document.createRange();
        range.selectNodeContents(command);
        selection.removeAllRanges();
        selection.addRange(range);
      }
      if (current !== revision) return;
      button.textContent = copied ? button.dataset.copiedLabel : button.dataset.copyError;
      button.classList.toggle('copy-error', !copied);
      restore = setTimeout(() => {
        button.textContent = label;
        button.classList.remove('copy-error');
      }, copied ? 1800 : 6000);
    });
  });

  document.documentElement.classList.add('site-ready');
  const toggle = document.getElementById('nav-toggle');
  if (!toggle) return;
  document.querySelectorAll('.nav-links a').forEach(link => {
    link.addEventListener('click', () => { toggle.checked = false; });
  });
  document.addEventListener('keydown', event => {
    if (event.key === 'Escape' && toggle.checked) {
      toggle.checked = false;
      toggle.focus({preventScroll:true});
    }
  });
})();

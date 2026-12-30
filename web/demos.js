// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

(() => {
  const videos = [...document.querySelectorAll('video')];
  const panels = new Map();
  const seeks = new WeakMap();
  const failedAt = new WeakMap();
  const transcripts = new WeakMap();
  let intent = 0;

  function cancelSeek(video) {
    seeks.get(video)?.controller.abort();
    seeks.delete(video);
  }

  function stop(video) {
    cancelSeek(video);
    if (!video.paused) video.pause();
  }

  // Cancel pending metadata callbacks too. A slow response from the previous
  // tab must never seek or pause the video the viewer has just selected.
  function pauseOthers(video) {
    for (const other of videos) if (other !== video) stop(other);
  }

  function play(video, time, onFailure) {
    const request = ++intent;
    pauseOthers(video);
    cancelSeek(video);
    if (failedAt.has(video)) {
      // A failed <source> can leave WebKit in NETWORK_NO_SOURCE. Only a
      // new user action should restart resource selection.
      time ??= failedAt.get(video);
      failedAt.delete(video);
      video.load();
    }
    if (time !== undefined) {
      const seek = () => {
        if (intent === request && Number.isFinite(video.duration)) {
          const target = Math.min(video.duration, Math.max(0, time));
          video.currentTime = target;
          // The first presented frame can precede both seeked and timeupdate.
          transcripts.get(video)?.(target);
        }
        cancelSeek(video);
      };
      if (video.readyState >= HTMLMediaElement.HAVE_METADATA) {
        seek();
      } else {
        const controller = new AbortController();
        seeks.set(video, {controller, time});
        video.addEventListener('loadedmetadata', seek, {signal: controller.signal, once: true});
      }
    }
    // Keep play in the original click, including on browsers that defer loading.
    video.play().catch(error => {
      if (request !== intent || error.name === 'AbortError' || failedAt.has(video)) return;
      cancelSeek(video);
      video.controls = true;
      onFailure?.();
    });
  }

  const tour = document.getElementById('tour-video');
  const toggle = document.querySelector('.tour-play');
  if (tour && toggle) {
    const start = document.createElement('button');
    start.type = 'button';
    start.className = 'tour-start';
    start.setAttribute('aria-controls', tour.id);
    start.setAttribute('aria-label', toggle.querySelector('.play-label').textContent);
    start.setAttribute('aria-describedby', tour.getAttribute('aria-describedby'));
    const controls = () => {
      tour.controls = true;
      if (document.activeElement === start) tour.focus({preventScroll: true});
      start.remove();
    };
    const update = () => {
      const paused = tour.paused || tour.ended;
      toggle.classList.toggle('is-playing', !paused);
      toggle.querySelector('.play-label').hidden = !paused;
      toggle.querySelector('.pause-label').hidden = paused;
    };
    toggle.addEventListener('click', () => {
      if (tour.paused) play(tour, undefined, controls);
      else stop(tour);
    });
    start.addEventListener('click', () => play(tour, undefined, controls));
    tour.addEventListener('play', controls, {once: true});
    tour.addEventListener('error', controls, {capture: true, once: true});
    for (const event of ['play', 'pause', 'ended']) tour.addEventListener(event, update);
    tour.after(start);
    tour.controls = false;
    toggle.hidden = false;
    update();
  }

  // At phone widths the filmed caption can be under 10px. Use the same
  // timestamp and text as the transcript, keeping the synopsis in the layout.
  const compact = matchMedia('(max-width: 650px)');
  for (const video of videos) {
    video.addEventListener('play', () => {
      // WebKit clears the poster before it has a frame. Keep that same
      // image behind the player if the viewer immediately pauses or leaves.
      if (video.poster) video.style.backgroundImage = 'url(' + JSON.stringify(video.poster) + ')';
      if (!video.paused) pauseOthers(video);
    });
    const container = video.closest('.demo-slide, .tour');
    if (!container) continue;
    const steps = [...container.querySelectorAll('.demo-step')];
    if (!steps.length) continue;
    const walkthrough = container.querySelector('.demo-walkthrough');
    const problem = container.querySelector('.demo-problem');
    const retry = problem.querySelector('.demo-retry');
    // Each film has one MP4. Its source error does not bubble, and play()
    // may never reject, so listen during capture as well as on the video.
    video.addEventListener('error', () => {
      if (failedAt.has(video)) return;
      failedAt.set(video, seeks.get(video)?.time ?? video.currentTime);
      stop(video);
      problem.hidden = false;
      walkthrough.open = true;
    }, {capture: true});
    retry.addEventListener('click', () => {
      play(video);
      video.scrollIntoView({block: 'nearest'});
    });
    video.addEventListener('playing', () => {
      if (document.activeElement === retry) video.focus({preventScroll: true});
      problem.hidden = true;
      failedAt.delete(video);
    });
    const description = container.querySelector('.demo-description, .demo-caption');
    const caption = document.createElement('span');
    caption.className = 'demo-current';
    caption.setAttribute('aria-hidden', 'true');
    const synopsis = document.createElement('span');
    synopsis.className = 'demo-synopsis';
    synopsis.append(...description.childNodes);
    description.append(synopsis, caption);
    // WebKit can report 6.0199999 just after a seek to 6.02. Compare the
    // clock and the authored cues on the same millisecond timeline.
    const starts = steps.map(item => Math.round(Number(item.dataset.time) * 1000));
    let displayed, selected;
    const showStep = seconds => {
      const now = Math.round(seconds * 1000);
      let current = null;
      if (now > 0 && !video.ended && !video.error) {
        for (let i = 0; i < starts.length && starts[i] <= now; i++) current = steps[i];
      }
      if (selected !== current) {
        selected?.removeAttribute('aria-current');
        current?.setAttribute('aria-current', 'step');
        selected = current;
      }
      const line = compact.matches && !walkthrough.open ? current : null;
      if (displayed !== line) {
        displayed = line;
        caption.replaceChildren();
        if (line) {
          caption.append(line.querySelector('.step-time').cloneNode(true), line.querySelector('.step-text').cloneNode(true));
        }
      }
    };
    transcripts.set(video, showStep);
    const update = () => showStep(video.currentTime);
    compact.addEventListener('change', update);
    walkthrough.addEventListener('toggle', update);
    for (const name of ['seeking', 'seeked', 'timeupdate', 'ended', 'error', 'emptied']) video.addEventListener(name, update);
    for (const item of steps) {
      item.addEventListener('click', event => {
        if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || event.button !== 0) return;
        event.preventDefault();
        play(video, Number(item.dataset.time));
        video.scrollIntoView({block: 'nearest'});
      });
    }
  }

  // preload="none" still requests every video poster, even on hidden tabs.
  // Share the playlist image when its player approaches the viewport.
  const covers = new IntersectionObserver(entries => {
    for (const {target, isIntersecting} of entries) {
      if (isIntersecting) loadCover(target);
    }
  }, {rootMargin: '480px 0px'});

  function loadCover(slide) {
    const video = slide.querySelector('video');
    if (!video.poster) {
      const tab = document.getElementById(slide.getAttribute('aria-labelledby'));
      video.poster = tab.querySelector('img').src;
    }
    covers.unobserve(slide);
  }

  document.querySelectorAll('.demo-gallery').forEach(gallery => {
    const slides = [...gallery.querySelectorAll('.demo-slide')];
    const tabs = [...gallery.querySelectorAll('.demo-tab')];
    const count = gallery.querySelector('.demo-count');
    const tablist = gallery.querySelector('.demo-tabs');
    const narrow = matchMedia('(max-width: 900px)');
    const orient = () => tablist.setAttribute('aria-orientation', narrow.matches ? 'horizontal' : 'vertical');
    orient();
    narrow.addEventListener('change', orient);
    const previous = gallery.querySelector('.demo-prev');
    const next = gallery.querySelector('.demo-next');
    let selected = 0;
    function select(index, {focus = false, watch = false, time, updateURL = false} = {}) {
      selected = Math.max(0, Math.min(index, slides.length - 1));
      slides.forEach((slide, i) => {
        const active = i === selected;
        slide.hidden = !active;
        slide.setAttribute('role', 'tabpanel');
        tabs[i].setAttribute('aria-selected', String(active));
        tabs[i].tabIndex = active ? 0 : -1;
        if (!active) stop(slide.querySelector('video'));
      });
      count.textContent = (selected + 1) + ' / ' + slides.length;
      previous.disabled = selected === 0;
      next.disabled = selected === slides.length - 1;
      const tab = tabs[selected];
      if (focus) tab.focus({preventScroll:true});
      // Reveal the active choice within this list, leaving the page in place.
      const listRect = tablist.getBoundingClientRect();
      const tabRect = tab.getBoundingClientRect();
      if (narrow.matches) {
        if (tabRect.left < listRect.left) tablist.scrollLeft += tabRect.left - listRect.left - 5;
        else if (tabRect.right > listRect.right) tablist.scrollLeft += tabRect.right - listRect.right + 5;
      } else {
        if (tabRect.top < listRect.top) tablist.scrollTop += tabRect.top - listRect.top - 5;
        else if (tabRect.bottom > listRect.bottom) tablist.scrollTop += tabRect.bottom - listRect.bottom + 5;
      }
      const active = slides[selected];
      if (focus || watch || location.hash === '#' + active.id) loadCover(active);
      if (updateURL && location.hash !== '#' + active.id) history.replaceState(null, '', '#' + active.id);
      if (watch) {
        const video = active.querySelector('video');
        play(video, time, () => { count.textContent += ' · ' + gallery.dataset.playHint; });
        video.scrollIntoView({block: 'nearest'});
      }
    }
    tabs.forEach((tab, index) => {
      panels.set(slides[index].id, options => select(index, options));
      tab.addEventListener('click', () => select(index, {watch: true, updateURL: true}));
      tab.addEventListener('keydown', event => {
        const target = {ArrowLeft:selected-1, ArrowUp:selected-1, ArrowRight:selected+1, ArrowDown:selected+1, Home:0, End:slides.length-1}[event.key];
        if (target === undefined) return;
        event.preventDefault();
        select(target, {focus: true, updateURL: true});
      });
    });
    const move = delta => select(selected + delta, {
      watch: !slides[selected].querySelector('video').paused,
      updateURL: true,
    });
    previous.addEventListener('click', () => move(-1));
    next.addEventListener('click', () => move(1));
    gallery.classList.add('demo-gallery-ready');
    select(0);
    slides.forEach(slide => covers.observe(slide));
  });

  // Link to recorded actions, never register or simulate a system hotkey.
  const keyLinks = [...document.querySelectorAll('.key-actions a[data-step-index]')];
  for (const link of keyLinks) {
    const id = link.hash.slice(1);
    const steps = document.getElementById(id)?.querySelectorAll('.demo-step');
    const cue = steps?.[Number(link.dataset.stepIndex)];
    if (!cue || !panels.has(id)) continue;
    link.closest('.key-lab').querySelector('.key-instructions').hidden = false;
    link.addEventListener('click', event => {
      if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || event.button !== 0) return;
      event.preventDefault();
      panels.get(id)({watch: true, time: Number(cue.dataset.time), updateURL: true});
    });
  }

  function reveal() {
    const id = location.hash.slice(1);
    if (!panels.has(id)) return;
    panels.get(id)();
    requestAnimationFrame(() => {
      if (location.hash === '#' + id) document.getElementById(id).closest('.demo-gallery')
        .scrollIntoView({block: 'start', behavior: 'instant'});
    });
  }
  reveal();
  addEventListener('hashchange', reveal);
})();

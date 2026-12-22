// The page reads whole without this script: the story then shows its four steps still, and the 16mm stays the
// featured Camera. It adds the scroll story (only while the reader has not asked for reduced motion and the window holds it), the Camera
// picker and the Darkroom's toners. It makes no request of its own and stores nothing.
(() => {
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];

  // Each Camera as the app describes it (PRD 2.1 sections 6.1 and 6.2), never by a maker or film name.
  const CAMERAS = {
    disposable: { name: 'Disposable', spoken: 'Disposable', picture: 'introduction-disposable', size: [800, 1200],
      look: '1990s disposable camera. Borderless 3:2 picture with warm, saturated color, heavy grain, harsh flash and soft edges.',
      chips: ['Point and shoot', 'Flash', '27 exposures'], caption: 'Disposable print', what: 'a Disposable print' },
    instant: { name: 'Instant', spoken: 'Instant', picture: 'introduction-instant', size: [987, 1200],
      look: '1970s instant camera. Warm, faded color, soft contrast and soft detail, on a white card. Each print develops at the camera.',
      chips: ['Flash', 'Prints at the camera', '10 exposures'], caption: 'Instant print', what: 'an Instant print on its white card' },
    '6x6': { name: '6×6', spoken: '6 by 6', picture: 'introduction-6x6-color', size: [1200, 1200],
      look: 'Borderless square picture. Color: natural, warm color with very fine grain. Black and white: high contrast and distinct grain.',
      chips: ['Manual focus', 'Exposure', 'Color or black and white', '12 exposures'], caption: '6×6 print, color', what: 'a 6 by 6 print in color' },
    super8: { name: 'Super 8', spoken: 'Super 8', picture: 'introduction-super-8', size: [1200, 900],
      look: '1960s home-movie camera. Muted color, a warm glow, fine grain, an unsteady frame, flicker, dust and hair.',
      chips: ['18 frames a second', 'Sound', '3:20 of film'], caption: 'Super 8, one frame', what: 'one frame of a Super 8 Movie' },
    '16mm': { name: '16mm', spoken: '16mm', picture: 'introduction-16mm-color', size: [1200, 900],
      look: 'Visible grain and soft dark edges. A red highlight glow in Color, a neutral one in black and white, with minor jitter and weave.',
      chips: ['24 frames a second', 'Color or black and white', '2:47 of film'], caption: '16mm, one frame', what: 'one frame of a 16mm Movie in color' },
  };

  const picker = $('.opts');
  if (picker) {
    picker.addEventListener('click', (event) => {
      const button = event.target.closest('[data-cam]');
      const camera = button && CAMERAS[button.dataset.cam];
      if (!camera) return;
      $$('[data-cam]', picker).forEach((b) => b.setAttribute('aria-pressed', String(b === button)));
      const img = $('[data-cam-img]');
      img.src = `/pictures/${camera.picture}.webp`;
      [img.width, img.height] = camera.size;
      img.alt = `The practice picture, a small stone statue in a red knitted hat and scarf, as ${camera.what}`;
      $('[data-cam-cap]').textContent = camera.caption;
      $('[data-cam-look]').textContent = camera.look;
      const chips = $('[data-cam-chips]');
      chips.replaceChildren(...camera.chips.map((text) => Object.assign(document.createElement('li'), { textContent: text })));
    });
  }

  const tones = $('.tones');
  if (tones) {
    tones.addEventListener('click', (event) => {
      const button = event.target.closest('[data-tone]');
      if (!button) return;
      $$('[data-tone]', tones).forEach((b) => b.setAttribute('aria-pressed', String(b === button)));
      const print = $('[data-print]');
      print.classList.remove('tone-sepia', 'tone-selenium');
      if (button.dataset.tone !== 'none') print.classList.add(`tone-${button.dataset.tone}`);
    });
  }

  // The scroll story. The 16mm holds 167 seconds of film; the count runs down across the second quarter.
  const story = $('[data-story]');
  if (!story) return;
  const CAPACITY = 167;
  const screens = $$('.story-phones .phone', story);
  const steps = $$('.step', story);
  const count = $('[data-count]', story);
  const countArc = $('[data-count-arc]', story);
  const develop = $('[data-phase="3"]', story);
  const developLabel = $('[data-dev-lab]', story);
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
  const clock = (seconds) => `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
  let phase = -1;
  let queued = false;

  function show(next) {
    if (next === phase) return;
    phase = next;
    screens.forEach((s) => s.classList.toggle('on', Number(s.dataset.phase) === next));
    steps.forEach((s, i) => s.classList.toggle('on', i === next));
  }

  function update() {
    queued = false;
    const box = story.getBoundingClientRect();
    const travel = story.offsetHeight - window.innerHeight;
    const progress = Math.min(1, Math.max(0, -box.top / Math.max(1, travel)));
    show(Math.min(3, Math.floor(progress * 4)));
    const left = Math.round(CAPACITY * (1 - Math.min(1, Math.max(0, (progress - 0.25) / 0.23))));
    count.textContent = clock(left);
    countArc.setAttribute('stroke-dashoffset', String(100 * (1 - Math.max(0.001, left / CAPACITY))));
    const developed = progress > 0.88;
    develop.classList.toggle('done-dev', developed);
    developLabel.textContent = developed ? 'Developed · 16mm' : 'Developing · 16mm';
  }

  function onScroll() {
    if (!queued) { queued = true; requestAnimationFrame(update); }
  }

  // The still layout: every screen and step shows, the count where the design draws it.
  function still() {
    story.classList.remove('play');
    screens.forEach((s) => s.classList.add('on'));
    steps.forEach((s) => s.classList.add('on'));
    count.textContent = '1:10';
    countArc.setAttribute('stroke-dashoffset', '58');
    develop.classList.add('done-dev');
    developLabel.textContent = 'Developed · 16mm';
    phase = -1;
  }

  // The pinned story needs its words and the iPhone on one screen at once, beside or above each other. A short
  // window or a large text size leaves too little room, and the words would run under the iPhone, so the story
  // stays still there. Every step is tried, since the longest decides.
  function fits() {
    const pin = $('.story-pin', story).getBoundingClientRect();
    const copy = $('.story-copy', story);
    const phoneBox = $('.story-phones', story);
    return steps.every((_, i) => {
      show(i);
      const words = copy.getBoundingClientRect();
      const phones = phoneBox.getBoundingClientRect();
      const apart = words.bottom <= phones.top + 1 || words.right <= phones.left + 1;
      return apart && words.top >= pin.top - 1 && words.bottom <= pin.bottom + 1 && phones.bottom <= pin.bottom + 1;
    });
  }

  let size = [0, 0];
  function arrange() {
    size = [window.innerWidth, window.innerHeight];
    phase = -1;
    story.classList.add('play');
    if (reduced.matches || !fits()) {
      still();
      window.removeEventListener('scroll', onScroll);
      return;
    }
    phase = -1;
    window.addEventListener('scroll', onScroll, { passive: true });
    update();
  }

  // A phone's toolbars grow and shrink the window by less than this as the reader scrolls; the pinned story is
  // sized to the smallest window, so only a real resize, which may change what fits, arranges it again.
  let arranging = false;
  window.addEventListener('resize', () => {
    if (arranging) return;
    arranging = true;
    requestAnimationFrame(() => {
      arranging = false;
      if (window.innerWidth !== size[0] || Math.abs(window.innerHeight - size[1]) > 160) arrange();
      else if (story.classList.contains('play')) onScroll();
    });
  }, { passive: true });
  reduced.addEventListener('change', arrange);
  arrange();
  // The first arrangement usually runs before Manrope has loaded, with the fallback face's line breaks.
  document.fonts.ready.then(arrange);
})();

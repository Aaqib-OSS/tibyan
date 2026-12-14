const copyCommand = document.querySelector('[data-copy-command]');
const apiCommand = document.getElementById('tech-api-command');

if (copyCommand && apiCommand && navigator.clipboard) {
  copyCommand.hidden = false;
  copyCommand.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(apiCommand.textContent);
      copyCommand.textContent = copyCommand.dataset.copied;
    } catch {
      const selection = window.getSelection();
      selection?.selectAllChildren(apiCommand);
    }
  });
}

async function startTimingDemo(demo) {
  const audio = demo.querySelector('audio');
  const display = demo.querySelector('[data-tech-verse]');
  const canvas = demo.querySelector('[data-tech-wave]');
  let sample;
  try {
    const response = await fetch(demo.dataset.sample);
    if (!response.ok) throw new Error('Timing sample unavailable');
    sample = await response.json();
  } catch {
    demo.querySelector('[data-tech-unavailable]').hidden = false;
    return;
  }

  const ctx = canvas.getContext('2d');
  let verseNumber;
  let spans = [];
  let frame;

  function draw() {
    const ms = audio.currentTime * 1000;
    const verse = sample.verses.find(([, start, end]) => ms >= start && ms < end);
    const visible = verse ?? sample.verses.find(([, start]) => ms < start) ?? sample.verses.at(-1);
    if (visible[0] !== verseNumber) {
      verseNumber = visible[0];
      spans = visible[3].map(([text]) => {
        const span = document.createElement('mark');
        span.textContent = text;
        return span;
      });
      display.replaceChildren(...spans.flatMap((span, i) => i ? [' ', span] : [span]));
    }
    spans.forEach((span, i) => {
      const [, start, end] = visible[3][i];
      span.classList.toggle('is-current', Boolean(verse) && ms >= start && ms < end);
    });

    const width = canvas.clientWidth;
    const height = canvas.clientHeight;
    const ratio = window.devicePixelRatio || 1;
    if (canvas.width !== Math.round(width * ratio) || canvas.height !== Math.round(height * ratio)) {
      canvas.width = Math.round(width * ratio);
      canvas.height = Math.round(height * ratio);
    }
    ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
    ctx.clearRect(0, 0, width, height);
    const step = width / sample.peaks.length;
    sample.peaks.forEach((peak, i) => {
      const bar = Math.max(2, (peak / 255) * height);
      ctx.fillStyle = i * 250 <= ms ? '#0c5b53' : '#a6a294';
      ctx.fillRect(i * step, (height - bar) / 2, Math.max(1, step - 1), bar);
    });
  }

  function animate() {
    draw();
    if (!audio.paused && !audio.ended) frame = requestAnimationFrame(animate);
  }
  audio.addEventListener('play', () => {
    cancelAnimationFrame(frame);
    animate();
  });
  for (const event of ['pause', 'seeked', 'ended']) audio.addEventListener(event, draw);
  new ResizeObserver(draw).observe(canvas);
  draw();
}

const timingDemo = document.querySelector('[data-tech-demo]');
if (timingDemo) startTimingDemo(timingDemo);

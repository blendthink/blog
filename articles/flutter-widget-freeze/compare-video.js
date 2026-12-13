const comparison = document.querySelector('[data-video-comparison]');
const launch = comparison.querySelector('[data-video-start]');
const player = comparison.querySelector('[data-video-player]');
const video = player.querySelector('video');
const play = player.querySelector('[data-video-play]');
const scrubber = player.querySelector('input[type=range]');
const status = comparison.querySelector('[data-video-status]');
const sides = [...player.querySelectorAll('[data-video-select]')];
const marker = player.querySelector('[data-video-marker]');

function seek(time) {
  if (!Number.isFinite(video.duration)) return;
  video.currentTime = Math.min(time, video.duration);
  scrubber.value = video.currentTime;
}

async function startPlayback() {
  try {
    await video.play();
  } catch {
    status.textContent = '再生できませんでした。もう一度再生するか、映像ファイルを開けます。';
  }
}

launch.addEventListener('click', async (event) => {
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  if (launch.getAttribute('aria-disabled') === 'true') return;
  launch.setAttribute('aria-disabled', 'true');
  status.textContent = '比較映像を読み込んでいます。';
  try {
    const response = await fetch(launch.href);
    if (!response.ok) throw new Error('Could not fetch the comparison video.');
    video.src = URL.createObjectURL(await response.blob());
  } catch {
    status.textContent = '比較映像を読み込めませんでした。もう一度試せます。';
    return;
  } finally {
    launch.removeAttribute('aria-disabled');
  }
  player.hidden = false;
  launch.hidden = true;
  status.textContent = '';
  play.focus({ preventScroll: true });
  void startPlayback();
});

play.addEventListener('click', () => {
  if (video.ended) seek(0);
  if (video.paused) void startPlayback();
  else video.pause();
});

video.addEventListener('play', () => {
  play.textContent = '一時停止';
  status.textContent = '';
});
video.addEventListener('pause', () => { play.textContent = '再生'; });
video.addEventListener('error', () => {
  status.textContent = '比較映像を読み込めませんでした。映像ファイルを開けます。';
});
video.addEventListener('loadedmetadata', () => {
  scrubber.max = video.duration;
  scrubber.disabled = false;
  marker.disabled = false;
  scrubber.parentElement.style.setProperty(
    '--marker-position',
    `${Number(marker.dataset.time) / video.duration * 100}%`,
  );
});
video.addEventListener('timeupdate', () => { scrubber.value = video.currentTime; });
scrubber.addEventListener('input', () => seek(Number(scrubber.value)));

marker.addEventListener('click', () => {
  video.pause();
  seek(Number(marker.dataset.time));
});

for (const side of sides) {
  side.addEventListener('click', () => {
    player.dataset.videoPlayer = side.dataset.videoSelect;
    for (const option of sides) {
      option.setAttribute('aria-pressed', String(option === side));
    }
  });
}

const comparison = document.querySelector('[data-video-comparison]');
const file = comparison.querySelector('[data-video-file]');
const player = comparison.querySelector('[data-video-player]');
const video = player.querySelector('video');
const play = player.querySelector('[data-video-play]');
const scrubber = player.querySelector('input[type=range]');
const status = comparison.querySelector('[data-video-status]');
const sides = [...player.querySelectorAll('[data-video-select]')];
const marker = player.querySelector('[data-video-marker]');
let loading = false;
let videoUrl;

player.querySelector('.video-controls').hidden = false;
player.querySelector('.video-side-controls').hidden = false;

function seek(time) {
  if (!Number.isFinite(video.duration)) return;
  video.currentTime = Math.min(time, video.duration);
  scrubber.value = video.currentTime;
}

function setVideoSource(url) {
  return new Promise((resolve, reject) => {
    const listener = new AbortController();
    const options = { signal: listener.signal };
    video.addEventListener('loadedmetadata', () => {
      listener.abort();
      resolve();
    }, options);
    video.addEventListener('error', () => {
      listener.abort();
      reject(video.error);
    }, options);
    video.src = url;
  });
}

async function loadVideo() {
  if (loading) return false;
  if (video.readyState >= HTMLMediaElement.HAVE_METADATA && !video.error) return true;

  loading = true;
  status.textContent = '比較映像を読み込んでいます。';
  try {
    const response = await fetch(file.href);
    if (!response.ok) throw new Error('Could not fetch the comparison video.');
    if (videoUrl) URL.revokeObjectURL(videoUrl);
    videoUrl = URL.createObjectURL(await response.blob());
    await setVideoSource(videoUrl);
    status.textContent = '';
    return true;
  } catch {
    video.removeAttribute('src');
    video.load();
    scrubber.disabled = true;
    status.textContent = '比較映像を読み込めませんでした。もう一度試せます。';
    return false;
  } finally {
    loading = false;
  }
}

play.addEventListener('click', async () => {
  if (!video.paused) {
    video.pause();
    return;
  }
  if (!await loadVideo()) return;
  if (video.ended) seek(0);
  try {
    await video.play();
  } catch {
    status.textContent = '再生できませんでした。もう一度再生するか、映像ファイルを開けます。';
  }
});

video.addEventListener('play', () => {
  play.textContent = '一時停止';
  status.textContent = '';
});
video.addEventListener('pause', () => { play.textContent = '再生'; });
video.addEventListener('error', () => {
  status.textContent = '比較映像を読み込めませんでした。もう一度試せます。';
});
video.addEventListener('loadedmetadata', () => {
  scrubber.max = video.duration;
  scrubber.disabled = false;
  scrubber.parentElement.style.setProperty(
    '--marker-position',
    `${Number(marker.dataset.time) / video.duration * 100}%`,
  );
});
video.addEventListener('timeupdate', () => { scrubber.value = video.currentTime; });
scrubber.addEventListener('input', () => seek(Number(scrubber.value)));

marker.addEventListener('click', async () => {
  if (!await loadVideo()) return;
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

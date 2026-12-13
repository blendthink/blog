const comparison = document.querySelector('[data-video-comparison]');
const video = comparison.querySelector('video');
const play = comparison.querySelector('[data-video-play]');
const scrubber = comparison.querySelector('input[type=range]');
const status = comparison.querySelector('[data-video-status]');
const marker = comparison.querySelector('[data-video-marker]');
const loadTimeoutMs = 25000;
const playbackTimeoutMs = 8000;
let loading = false;
let videoUrl;

comparison.querySelector('.video-controls').hidden = false;
video.muted = true;

function seek(time) {
  if (!Number.isFinite(video.duration)) return;
  video.currentTime = Math.min(time, video.duration);
  scrubber.value = video.currentTime;
}

function setVideoSource(url, signal) {
  return new Promise((resolve, reject) => {
    if (signal.aborted) {
      reject(signal.reason);
      return;
    }
    const options = { signal, once: true };
    video.addEventListener('loadedmetadata', resolve, options);
    video.addEventListener('error', () => reject(video.error), options);
    signal.addEventListener('abort', () => reject(signal.reason), { once: true });
    video.src = url;
    video.load();
  });
}

function hasMetadata() {
  return video.readyState >= HTMLMediaElement.HAVE_METADATA && !video.error;
}

async function loadVideo() {
  if (loading) return false;
  if (hasMetadata()) return true;

  loading = true;
  const request = new AbortController();
  const timeout = setTimeout(() => request.abort(), loadTimeoutMs);
  status.textContent = '比較映像を読み込んでいます。';
  try {
    const response = await fetch(video.dataset.src, { signal: request.signal });
    if (!response.ok) throw new Error('Could not fetch the comparison video.');
    const blob = await response.blob();
    if (videoUrl) URL.revokeObjectURL(videoUrl);
    videoUrl = URL.createObjectURL(blob);
    await setVideoSource(videoUrl, request.signal);
    status.textContent = '';
    return true;
  } catch {
    request.abort();
    video.removeAttribute('src');
    video.load();
    if (videoUrl) URL.revokeObjectURL(videoUrl);
    videoUrl = undefined;
    scrubber.disabled = true;
    status.textContent = '比較映像を読み込めませんでした。もう一度試せます。';
    return false;
  } finally {
    clearTimeout(timeout);
    request.abort();
    loading = false;
  }
}

async function playVideo() {
  if (video.ended) seek(0);
  const timeout = setTimeout(() => {
    video.pause();
    status.textContent = '再生を開始できませんでした。もう一度お試しください。';
  }, playbackTimeoutMs);
  try {
    await video.play();
  } catch (error) {
    if (error.name === 'NotAllowedError') {
      status.textContent = '映像の準備ができました。再生ボタンをもう一度押してください。';
    } else if (error.name !== 'AbortError') {
      status.textContent = '再生できませんでした。もう一度お試しください。';
    }
  } finally {
    clearTimeout(timeout);
  }
}

play.addEventListener('click', () => {
  if (!video.paused) {
    video.pause();
  } else if (hasMetadata()) {
    void playVideo();
  } else {
    void loadVideo().then(ready => {
      if (ready) return playVideo();
    });
  }
});

function updatePlaybackButton() {
  const playing = !video.paused && !video.ended;
  play.classList.toggle('is-playing', playing);
  play.setAttribute('aria-label', playing ? '一時停止' : '再生');
}

video.addEventListener('play', () => {
  updatePlaybackButton();
  status.textContent = '';
});
video.addEventListener('pause', updatePlaybackButton);
video.addEventListener('ended', updatePlaybackButton);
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

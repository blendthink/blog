// Flutter 3.50 emits this after the first frame's rendering step.
window.addEventListener('flutter-first-frame', () => {
  if (window.parent !== window) {
    window.parent.postMessage('blog-demo-first-frame', window.location.origin);
  }
}, { once: true });

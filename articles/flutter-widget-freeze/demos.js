const timeoutMs = 20000;
let active;

requestAnimationFrame(() => requestAnimationFrame(() => performance.mark('article-visible')));

function setLabel(demo, label) {
  demo.button.textContent = label;
  demo.button.setAttribute('aria-label', `${label}（${demo.title}）`);
}

function close(session, message = '', label = 'デモを起動') {
  active = undefined;
  session.listener.abort();
  clearTimeout(session.timeout);
  session.frame.remove();
  session.demo.status.textContent = message;
  session.demo.button.setAttribute('aria-expanded', 'false');
  setLabel(session.demo, label);
}

function open(demo) {
  if (active) close(active);

  const frame = document.createElement('iframe');
  frame.title = demo.title;
  frame.src = demo.link.href;

  const listener = new AbortController();
  const session = { demo, frame, listener };
  active = session;
  session.timeout = setTimeout(() => {
    close(session, 'デモを表示できませんでした。再試行するか、別タブで開けます。', '再試行');
  }, timeoutMs);

  window.addEventListener('message', (event) => {
    if (event.origin !== location.origin ||
        event.source !== frame.contentWindow ||
        event.data !== 'blog-demo-first-frame') return;
    listener.abort();
    clearTimeout(session.timeout);
    performance.mark('demo-first-frame', { detail: { id: demo.id } });
    demo.status.textContent = 'デモを表示しました。';
  }, { signal: listener.signal });

  demo.status.textContent = 'デモを読み込んでいます。';
  demo.button.setAttribute('aria-expanded', 'true');
  setLabel(demo, 'デモを閉じる');
  performance.mark('demo-requested', { detail: { id: demo.id } });
  demo.mount.append(frame);
}

for (const section of document.querySelectorAll('[data-demo]')) {
  const demo = {
    id: section.dataset.demo,
    title: section.querySelector('h3').textContent,
    button: section.querySelector('.demo-button'),
    link: section.querySelector('.demo-direct'),
    status: section.querySelector('.demo-status'),
    mount: section.querySelector('.demo-mount'),
  };
  demo.mount.id = `frame-${demo.id}`;
  demo.button.setAttribute('aria-controls', demo.mount.id);
  demo.button.setAttribute('aria-expanded', 'false');
  setLabel(demo, 'デモを起動');
  demo.button.hidden = false;
  demo.button.addEventListener('click', () => {
    if (active?.demo === demo) close(active);
    else open(demo);
  });
}

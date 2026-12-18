const menu = document.querySelector('.mobile-toc');
if (menu) initializeToc(menu);

function initializeToc(menu) {
  const menuButton = menu.querySelector('summary');
  const links = [...document.querySelectorAll('[data-toc-links] a')];
  const sections = [...new Set(links.map(link => link.hash))]
    .map(hash => document.getElementById(hash.slice(1)));
  let activeId;
  let scheduled = false;

  function updateCurrentSection() {
    scheduled = false;
    const cutoff = menuButton.getBoundingClientRect().bottom + 48;
    let current = sections[0];
    for (const section of sections) {
      if (section.getBoundingClientRect().top > cutoff) break;
      current = section;
    }
    if (window.scrollY + window.innerHeight >= document.documentElement.scrollHeight - 2) {
      current = sections.at(-1);
    }
    if (current.id === activeId) return;
    activeId = current.id;
    for (const link of links) {
      if (link.hash === '#' + activeId) link.setAttribute('aria-current', 'location');
      else link.removeAttribute('aria-current');
    }
  }

  function scheduleSectionUpdate() {
    if (scheduled) return;
    scheduled = true;
    requestAnimationFrame(updateCurrentSection);
  }

  window.addEventListener('scroll', scheduleSectionUpdate, { passive: true });
  window.addEventListener('resize', scheduleSectionUpdate);
  window.addEventListener('hashchange', scheduleSectionUpdate);
  new ResizeObserver(scheduleSectionUpdate).observe(document.querySelector('main'));
  scheduleSectionUpdate();

  menu.addEventListener('click', event => {
    if (event.target.closest('a')) menu.open = false;
  });
  document.addEventListener('click', event => {
    if (menu.open && !menu.contains(event.target)) menu.open = false;
  });
  document.addEventListener('keydown', event => {
    if (!menu.open || event.key !== 'Escape') return;
    menu.open = false;
    menuButton.focus();
  });
}

const shareUrl = new URL(location.pathname, location.origin);
const shareTitle = document.querySelector('meta[property="og:title"]').content;
const shareLink = document.querySelector('[data-share-x]');
const intent = new URL(shareLink.href);
intent.searchParams.set('url', shareUrl.href);
intent.searchParams.set('text', shareTitle);
shareLink.href = intent.href;

const copyButton = document.querySelector('[data-copy-url]');
const shareStatus = document.querySelector('[data-share-status]');
const manualUrl = document.querySelector('[data-share-url]');
copyButton.hidden = false;

copyButton.addEventListener('click', async () => {
  try {
    await navigator.clipboard.writeText(shareUrl.href);
    manualUrl.parentElement.hidden = true;
    shareStatus.textContent = 'URL をコピーしました。';
  } catch {
    manualUrl.value = shareUrl.href;
    manualUrl.parentElement.hidden = false;
    manualUrl.focus();
    manualUrl.select();
    shareStatus.textContent = 'この欄の URL をコピーしてください。';
  }
});

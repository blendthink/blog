(() => {
  const navigationKeys = new Set([
    'ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown',
    'Home', 'End', 'PageUp', 'PageDown',
  ]);

  // Flutter 3.50 reads selection from the document's selectionchange listener.
  // On Chrome the textarea already has the new caret at keyup, before a later
  // selectionchange can arrive with the previous Flutter selection.
  document.addEventListener('keyup', (event) => {
    const [editor] = event.composedPath();
    if (!(editor instanceof HTMLTextAreaElement) ||
        !editor.classList.contains('flt-text-editing') ||
        !editor.matches(':focus') ||
        event.isComposing) {
      return;
    }

    const selectAll = (event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'a';
    if (navigationKeys.has(event.key) || selectAll) {
      document.dispatchEvent(new Event('selectionchange'));
    }
  }, true);
})();

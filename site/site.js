// The site and its manuals remain navigable without JavaScript.
const copy = document.querySelector(".terminal button");
if (copy) {
  const code = document.querySelector(".terminal code");
  const label = copy.querySelector("span");
  const initial = label.textContent;
  let timeout;
  copy.hidden = false;
  copy.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(code.textContent);
      label.textContent = copy.dataset.success;
    } catch {
      const selection = window.getSelection();
      selection.selectAllChildren(code);
      label.textContent = copy.dataset.error;
    }
    clearTimeout(timeout);
    timeout = setTimeout(() => { label.textContent = initial; }, 3000);
  });
}

const contents = document.querySelector(".contents");
if (contents) {
  const compact = window.matchMedia("(max-width: 850px)");
  const resize = () => { contents.open = !compact.matches; };
  compact.addEventListener("change", resize);
  resize();
  contents.addEventListener("click", event => {
    if (compact.matches && event.target.closest("a")) contents.open = false;
  });

  // Preserve the chapter when switching between matching manuals.
  const language = document.querySelector(".languages a:not([aria-current])");
  const target = language.href;
  function updateLanguageLink() {
    // A deferred script can run before the browser applies :target.
    const chapter = location.hash.match(/^#(\d+)-/);
    const heading = chapter && document.querySelector(`article h2[id^="${chapter[1]}-"]`);
    language.href = heading?.dataset.alternate || target;
  }
  window.addEventListener("hashchange", updateLanguageLink);
  updateLanguageLink();
}

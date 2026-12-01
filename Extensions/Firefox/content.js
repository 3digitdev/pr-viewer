(() => {
  if (window.top !== window) return;
  let previous = '';
  async function changed() {
    if (previous === location.href) return;
    previous = location.href;
    const pr = PRViewerPolicy.parse(previous);
    if (!pr) return;
    const key = `prviewer.browser.${pr.canonical}`;
    if (pr.bypass) {
      sessionStorage.setItem(key, '1');
      history.replaceState(history.state, '', pr.clean); previous = location.href;
      return;
    }
    if (!pr.explicit && sessionStorage.getItem(key)) return;
    if (pr.explicit) {
      sessionStorage.removeItem(key);
      history.replaceState(history.state, '', pr.clean); previous = location.href;
    }
    const result = await browser.runtime.sendMessage({type: 'openPR', url: previous, explicit: pr.explicit});
    if (result?.reason === 'host-unavailable' && pr.explicit) {
      console.warn('PR Viewer: install the Firefox bridge using the provided setup instructions.');
    }
  }
  changed();
  addEventListener('popstate', changed);
  addEventListener('turbo:load', changed);
  new MutationObserver(changed).observe(document, {childList: true, subtree: true});
})();

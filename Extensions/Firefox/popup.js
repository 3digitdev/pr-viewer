(async () => {
  const automatic = document.querySelector('#automatic');
  automatic.checked = (await browser.storage.local.get({autoOpen: true})).autoOpen;
  automatic.addEventListener('change', () => browser.storage.local.set({autoOpen: automatic.checked}));
  document.querySelector('#open').addEventListener('click', async () => {
    document.querySelector('#status').textContent = 'Opening…';
    const [tab] = await browser.tabs.query({active: true, currentWindow: true});
    const result = await browser.runtime.sendMessage({type: 'openPR', url: tab?.url, explicit: true});
    document.querySelector('#status').textContent = result?.opened ? 'Opened in PR Viewer' : result?.reason === 'repository-not-enabled' ? 'Open this repository in PR Viewer first.' : result?.reason === 'not-a-pr' ? 'This tab is not a GitHub pull request.' : 'Install the PR Viewer Firefox bridge first.';
  });
})();

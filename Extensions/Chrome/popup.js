(async () => {
  const automatic = document.querySelector('#automatic');
  try {
    const connection = await chrome.runtime.sendNativeMessage('local.prviewer', {operation: 'ping'});
    document.querySelector('#status').textContent = connection?.connected ? 'Connected to PR Viewer' : 'Finish setup in PR Viewer → Browser Extensions…';
  } catch { document.querySelector('#status').textContent = 'Finish setup in PR Viewer → Browser Extensions…'; }
  automatic.checked = (await chrome.storage.local.get({autoOpen: true})).autoOpen;
  automatic.addEventListener('change', () => chrome.storage.local.set({autoOpen: automatic.checked}));
  document.querySelector('#open').addEventListener('click', async () => {
    document.querySelector('#status').textContent = 'Opening…';
    const [tab] = await chrome.tabs.query({active: true, currentWindow: true});
    const result = await chrome.runtime.sendMessage({type: 'openPR', url: tab?.url, explicit: true});
    document.querySelector('#status').textContent = result?.opened ? 'Opened in PR Viewer' : result?.reason === 'repository-not-enabled' ? 'Open this repository in PR Viewer first.' : result?.reason === 'not-a-pr' ? 'This tab is not a GitHub pull request.' : 'Install the PR Viewer Chrome bridge first.';
  });
})();

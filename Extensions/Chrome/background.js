importScripts('policy.js');

async function handleMessage(message, sender) {
  if (message?.type !== 'openPR') return undefined;
  const parsed = PRViewerPolicy.parse(message.url);
  if (!parsed) return {opened: false, reason: 'not-a-pr'};
  if (sender.tab && PRViewerPolicy.parse(sender.url)?.canonical !== parsed.canonical) return {opened: false, reason: 'invalid-source'};
  const {autoOpen = true} = await chrome.storage.local.get('autoOpen');
  if (!message.explicit && (!autoOpen || parsed.bypass)) return {opened: false, reason: 'paused'};
  try {
    console.info('PR Viewer: sending local handoff');
    const result = await chrome.runtime.sendNativeMessage('local.prviewer', {operation: 'open', url: parsed.canonical});
    if (result?.opened && sender.tab?.id != null) {
      try {
        // A handoff can finish after the user navigates elsewhere. Never close that page.
        const current = PRViewerPolicy.parse((await chrome.tabs.get(sender.tab.id)).url);
        if (current?.canonical === parsed.canonical && !current.bypass) {
          await chrome.tabs.remove(sender.tab.id);
        }
      } catch (error) {
        // Closing a tab is best effort; the successful app handoff still stands.
        console.info('PR Viewer: routed tab left open', error.message);
      }
    }
    return result;
  } catch (error) {
    console.warn('PR Viewer: native bridge unavailable', error.message);
    return {opened: false, reason: 'host-unavailable'};
  }
}

// Keep the response channel alive on Chrome versions without Promise listeners.
chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message?.type !== 'openPR') return false;
  handleMessage(message, sender).then(sendResponse, () => sendResponse({opened: false, reason: 'host-unavailable'}));
  return true;
});

// Let PR Viewer confirm that this approved browser extension can reach its bridge.
function announceConnection() {
  chrome.runtime.sendNativeMessage('local.prviewer', {operation: 'ping'})
    .catch(() => console.info('PR Viewer bridge is not configured yet.'));
}
chrome.runtime.onInstalled?.addListener(announceConnection);
chrome.runtime.onStartup?.addListener(announceConnection);

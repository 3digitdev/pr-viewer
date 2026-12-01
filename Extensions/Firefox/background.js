browser.runtime.onMessage.addListener(async (message, sender) => {
  if (message?.type !== 'openPR') return undefined;
  const parsed = PRViewerPolicy.parse(message.url);
  if (!parsed) return {opened: false, reason: 'not-a-pr'};
  if (sender.tab && PRViewerPolicy.parse(sender.url)?.canonical !== parsed.canonical) return {opened: false, reason: 'invalid-source'};
  const {autoOpen = true} = await browser.storage.local.get('autoOpen');
  if (!message.explicit && (!autoOpen || parsed.bypass)) return {opened: false, reason: 'paused'};
  try {
    console.info('PR Viewer: sending local handoff');
    const result = await browser.runtime.sendNativeMessage('local.prviewer', {operation: 'open', url: parsed.canonical});
    if (result?.opened && sender.tab?.id != null) {
      try {
        // A handoff can finish after the user navigates elsewhere. Never close that page.
        const current = PRViewerPolicy.parse((await browser.tabs.get(sender.tab.id)).url);
        if (current?.canonical === parsed.canonical && !current.bypass) {
          await browser.tabs.remove(sender.tab.id);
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
});

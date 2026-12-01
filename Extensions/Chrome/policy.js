/* Pure URL policy, also exercised by policy.test.js. */
globalThis.PRViewerPolicy = {
  parse(value) {
    let url;
    try { url = new URL(value); } catch { return null; }
    if (url.protocol !== 'https:' || url.hostname !== 'github.com' || url.port || url.username || url.password) return null;
    const match = url.pathname.match(/^\/([A-Za-z0-9][A-Za-z0-9-]*)\/([A-Za-z0-9_.-]+)\/pull\/([1-9][0-9]*)(?:\/.*)?$/);
    if (!match || ['.', '..'].includes(match[2]) || !Number.isSafeInteger(Number(match[3]))) return null;
    const repository = `${match[1]}/${match[2]}`;
    const result = {repository, canonical: `https://github.com/${repository}/pull/${match[3]}`,
      bypass: url.searchParams.get('prviewer_browser') === '1', explicit: url.searchParams.get('prviewer_open') === '1'};
    url.searchParams.delete('prviewer_browser'); url.searchParams.delete('prviewer_open');
    return {...result, clean: url.href};
  }
};

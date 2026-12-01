"""Pure Slack unfurl construction. No credentials, networking, or GitHub access."""
from urllib.parse import urlsplit, urlunsplit, parse_qsl, urlencode
import re

def parse_pr(value):
    try:
        url = urlsplit(value)
        if url.scheme != 'https' or url.netloc.lower() != 'github.com': return None
        match = re.fullmatch(r'/([A-Za-z0-9][A-Za-z0-9-]*)/([A-Za-z0-9_.-]+)/pull/([1-9][0-9]*)(?:/.*)?', url.path)
        if not match or match[2] in ('.', '..'): return None
        return f'{match[1]}/{match[2]}', match[3]
    except (ValueError, TypeError): return None

def build_unfurls(event, repositories):
    allowed = {repo.lower() for repo in repositories}
    unfurls = {}
    for link in event.get('links', [])[:100]:
        original = link.get('url', '')
        parsed = parse_pr(original)
        if not parsed or parsed[0].lower() not in allowed: continue
        repo, number = parsed
        url = urlsplit(original)
        query = [(k,v) for k,v in parse_qsl(url.query, keep_blank_values=True) if k not in ('prviewer_open','prviewer_browser')]
        query.append(('prviewer_open','1'))
        launch = urlunsplit((url.scheme, url.netloc, url.path, urlencode(query), url.fragment))
        unfurls[original] = {'blocks':[{'type':'section','text':{'type':'plain_text','text':f'{repo} #{number}'},'accessory':{'type':'button','text':{'type':'plain_text','text':'Open in PR Viewer'},'action_id':'open_pr_viewer','url':launch}}]}
    return unfurls

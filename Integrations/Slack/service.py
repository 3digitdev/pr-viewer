#!/usr/bin/env python3
"""Internal Socket Mode unfurler. No public HTTP endpoint or GitHub credentials."""
import os, logging, time
from threading import Event
from concurrent.futures import ThreadPoolExecutor
from core import build_unfurls

def main():
    from slack_sdk.web import WebClient
    from slack_sdk.socket_mode import SocketModeClient
    from slack_sdk.socket_mode.response import SocketModeResponse
    app_token = os.environ['SLACK_APP_TOKEN']
    bot_token = os.environ['SLACK_BOT_TOKEN']
    repositories = os.environ['PR_VIEWER_REPOSITORIES'].split(',')
    repositories = [repo.strip() for repo in repositories if repo.strip()]
    expected_team = os.environ.get('SLACK_TEAM_ID', '')
    client = SocketModeClient(app_token=app_token, web_client=WebClient(token=bot_token))
    workers = ThreadPoolExecutor(max_workers=2)
    seen = {}
    def unfurl(payload):
        event = payload.get('event', {})
        if event.get('type') != 'link_shared': return
        if expected_team and payload.get('team_id') != expected_team: return
        identity = payload.get('event_id')
        now = time.monotonic()
        for key, age in list(seen.items()):
            if now - age > 300: seen.pop(key, None)
        if identity and identity in seen: return
        values = build_unfurls(event, repositories)
        if not values: return
        try:
            if event.get('unfurl_id') and event.get('source'):
                client.web_client.chat_unfurl(unfurl_id=event['unfurl_id'], source=event['source'], unfurls=values)
            else:
                client.web_client.chat_unfurl(channel=event['channel'], ts=event['message_ts'], unfurls=values)
            if identity: seen[identity] = now
        except Exception as error:
            # Do not log tokens, URLs, event payloads or channel/message contents.
            logging.error('Slack unfurl failed (%s); check app scopes and channel access', type(error).__name__)
    def process(socket, request):
        socket.send_socket_mode_response(SocketModeResponse(envelope_id=request.envelope_id))
        if request.type == 'events_api': workers.submit(unfurl, request.payload)
        # URL button interactions need acknowledgement only; the browser opens the URL.
    client.socket_mode_request_listeners.append(process)
    client.connect()
    logging.info('PR Viewer Slack service connected')
    try: Event().wait()
    except KeyboardInterrupt: pass
    finally: client.close(); workers.shutdown(wait=True)

if __name__ == '__main__':
    logging.basicConfig(level=logging.INFO, format='%(levelname)s %(message)s')
    main()

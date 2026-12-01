# Internal Slack integration — prepared, not installed

This adds **Open in PR Viewer** beneath matching GitHub PR links. It uses Slack Socket Mode, so the service can initially run on a Mac with outbound internet access; no public web server or launch-page hosting is required. The button is a GitHub HTTPS URL with `prviewer_open=1`. The Firefox extension opens it in the local app; teammates without the extension simply reach GitHub. PR Viewer and its Firefox bridge must be installed on each participating Mac.

## Slack setup

1. Obtain permission to install an internal Slack app. In https://api.slack.com/apps choose **Create New App → From a manifest**, select your company workspace, and paste `manifest.json` from this directory.
2. Review the two bot scopes before installing: **links:read** receives shared GitHub link metadata; **links:write** adds link previews. The app requests no message-history scopes and no GitHub token. Slack registers domains, not individual repositories, so it delivers GitHub links to the service; the service only unfurls the explicit repository allowlist.
3. Install to the workspace after the appropriate approval. Record its bot token (`xoxb-...`) securely. Under Basic Information create an app-level token with **connections:write** (`xapp-...`) for Socket Mode.
4. Keep Socket Mode, `link_shared`, interactivity, and the `github.com` unfurl domain enabled. Invite the app only to channels where the preview is wanted if workspace policies require membership. Test private-channel behavior with your workspace’s policy; unfurl availability is governed by Slack permissions and client settings.

## Run the service

Python 3.10+ is required. From this directory:

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
export SLACK_APP_TOKEN='your-app-level-token'
export SLACK_BOT_TOKEN='your-bot-token'
export SLACK_TEAM_ID='your-workspace-id'
export PR_VIEWER_REPOSITORIES='example/project'
.venv/bin/python service.py
```

Use your team’s secret manager for deployment; never commit tokens or put them in screenshots/logs. The service must remain running for new previews. For company hosting, run the same process under your existing process supervisor with those environment variables. No GitHub repository contents are sent to this service.

The allowlist is intentionally separate from each Mac’s locally opened repositories: only an administrator should expand the company service’s scope. Add more exact `owner/repo` names as a comma-separated list. Broad organization wildcards are unsupported. The macOS router can stay disabled, and Firefox remains the default browser.

## Verification

Run `python3 -m unittest discover -s Integrations/Slack -v` from the repository root; these tests use no Slack credentials and publish nothing. For a live test after installation, share a permitted PR URL in a designated test channel and verify its preview button. Check that unrelated repository URLs receive no PR Viewer preview, that the button opens the app with automatic Firefox opening paused, and that the app’s GitHub button stays in Firefox. Posting the live test message is deliberately left to the installing user.

Official references: https://docs.slack.dev/messaging/unfurling-links-in-messages/ ; https://docs.slack.dev/tools/python-slack-sdk/socket-mode/index.html ; https://docs.slack.dev/reference/block-kit/block-elements/button-element/ .

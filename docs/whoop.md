# Turning on WHOOP

WHOOP's client secret isn't allowed inside an app, so sign-in goes through the two small functions in `whoop-server`. They store nothing.

1. Deploy `whoop-server` (written for Vercel). Its address is `<server>` below.
2. Create an app in the WHOOP Developer Dashboard (https://developer-dashboard.whoop.com) with the scope `read:recovery` and the redirect URI `<server>/api/callback`.
3. Set `WHOOP_CLIENT_ID`, `WHOOP_CLIENT_SECRET` and `WHOOP_REDIRECT_URI` (the same redirect URI) in the server's environment, then redeploy.
4. Put the client ID and `<server>` in `WhoopConfig` in `Headroom/Whoop.swift`.

The app then shows Connect WHOOP in Settings. It asks for `read:recovery offline` and reads `/v2/recovery` directly. Tokens stay in the phone's keychain.

The score fills in Energy in the check-in: red (33 or lower) is Low, yellow is Normal, green (67 or higher) is High. The lifter can override it. It never changes a muscle's limit directly, because the score covers the whole body. Low-energy days count half as much when limits are estimated.

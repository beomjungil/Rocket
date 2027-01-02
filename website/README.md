# Rocket website

The bilingual static site lives in `public/`. Serve it locally with
`python3 -m http.server 7529 --bind 127.0.0.1 --directory public` from this directory.
The videos are silent excerpts from the 1.5.1 review recording.

## Release checklist

- After publishing a notarized GitHub release, update the DMG URL and both version labels in `public/index.html`. Verify the asset downloads before deploying.
- Check the language switch, both videos, installation steps and download link on desktop and mobile.
- From this directory, run `npx wrangler@4.177.0 deploy --dry-run` and then `npx wrangler@4.177.0 deploy` with the Cloudflare account that owns `rocket-launcher-site`.
- Verify the public site and both video URLs. The site deploys separately from the macOS app and Sparkle feed.

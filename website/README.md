# Rocket website

The bilingual static site lives in `public/`. Serve it locally with
`python3 -m http.server 7529 --bind 127.0.0.1 --directory public` from this directory.
The videos are silent excerpts from the 1.5.1 review recording.

## Release checklist

- After publishing a notarized GitHub release, update the DMG URL and the release link in `public/index.html`. Verify the asset downloads before deploying.
- Check the language switch, both videos, installation steps and download link on desktop and mobile.
- From this directory, run `npx wrangler@4.177.0 deploy --dry-run` and then `npx wrangler@4.177.0 deploy` with the Cloudflare account that owns `rocket-launcher-site`.
- Verify https://tryrocket.app/ and both video URLs. The site deploys separately from the macOS app and Sparkle feed.

## Sponsorships

The repository uses `.github/FUNDING.yml`. The landing page asks its own Worker for `/sponsors.json`. When the public GitHub Sponsors URL returns HTTP 200 without redirecting, the navigation and footer show the link. Redirects, errors and timeouts hide it. The result is cached for ten minutes. No visitor details are forwarded to GitHub. The developer must complete GitHub Sponsors enrollment separately.

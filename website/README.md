# Rocket website

The multilingual static site lives in `public/`. Serve it locally with
`python3 -m http.server 7529 --bind 127.0.0.1 --directory public` from this directory.
The silent demos loop in view, starting with Full Screen. Reduced motion requires manual playback. Compact shows the Rocket panel above a staged Dock to keep personal apps and badges private.

## Release checklist

- After publishing a notarized GitHub release, update the DMG URL and the release link in `public/index.html`. Verify the asset downloads before deploying.
- Record both modes with a separate demo bundle and a fixed catalog of built-in macOS apps. Disable installed-app discovery, saved layouts, launch history and cloud sync. Use a staged Dock and a clean desktop. Review both pages, folders, search results, transitions and poster frames before publishing.
- Check the language switch, both videos, installation steps and download link on desktop and mobile.
- From this directory, run `npx wrangler@4.177.0 deploy --dry-run` and then `npx wrangler@4.177.0 deploy` with the Cloudflare account that owns `rocket-launcher-site`.
- Verify https://tryrocket.app/ and both video URLs. The site deploys separately from the macOS app and Sparkle feed.

## Sponsorships

The repository uses `.github/FUNDING.yml`. The landing page asks its own Worker for `/sponsors.json`. When the public GitHub Sponsors URL returns HTTP 200 without redirecting, the navigation and footer show the link. Redirects, errors and timeouts hide it. The result is cached for ten minutes. No visitor details are forwarded to GitHub. The developer must complete GitHub Sponsors enrollment separately.

## Localization

Edit the UTF-8 pipe-delimited rows in `copy.txt`. Run `python3 generate-locales.py` from this directory after changing the copy or the app's localization files. Commit the generated `public/locales.js` with the source. The builder checks that every app locale has a translation and reuses Rocket's mode names and settings labels.

The browser follows the visitor's ordered language preferences, falling back to English. The globe menu stores an explicit override locally. Selecting Automatic clears it. Both demo recordings use English.

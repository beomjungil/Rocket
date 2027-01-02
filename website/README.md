# Rocket website

Run `python3 generate-locales.py` and `python3 check-search.py` from this directory. Preview with
`python3 -m http.server 7529 --bind 127.0.0.1 --directory dist`.
The silent demos loop in view, starting with Full Screen. Reduced motion requires manual playback. Compact shows the Rocket panel above a staged Dock to keep personal apps and badges private.

## Release checklist

- After publishing a notarized GitHub release, update the DMG URL and the release link in `public/index.html`. Verify the asset downloads before deploying.
- Record both modes with a separate demo bundle and a fixed catalog of built-in macOS apps. Disable installed-app discovery, saved layouts, launch history and cloud sync. Use a staged Dock and a clean desktop. Review both pages, folders, search results, transitions and poster frames before publishing.
- Check the language switch, both videos, installation steps and download link on desktop and mobile.
- From this directory, run `npx wrangler@4.177.0 deploy --dry-run` and then `npx wrangler@4.177.0 deploy` with the Cloudflare account that owns `rocket-launcher-site`.
- Verify https://tryrocket.app/ and both video URLs. The site deploys separately from the macOS app and Sparkle feed.

## Sponsorships

The repository uses `.github/FUNDING.yml`. The landing page asks its own Worker for `/sponsors.json`. When the public GitHub Sponsors URL returns HTTP 200 without redirecting, the navigation and footer show the link. Redirects, errors and timeouts hide it. The result is cached for ten minutes. No visitor details are forwarded to GitHub. The developer must complete GitHub Sponsors enrollment separately.

## Localization and search

Edit the template in `public/index.html` and the translations in `copy.txt` and `search.txt`. Wrangler builds `dist/` before each deployment. Keep both public verification tags in the template. Update video dates and durations in the generator when replacing footage.

The root follows saved preferences or browser language. Direct locale URLs keep the requested language. The globe menu stores an override locally. Automatic clears it. Both demo recordings use English.

Run `python3 check-search.py --live` after deployment to compare every localized page with the build. Google Search Console and Bing Webmaster Tools use https://tryrocket.app/sitemap.xml.

Workers Logs records an event named `rocket_referral` with a known search or AI provider name on the existing sponsorship request. The client skips attribution for Global Privacy Control or Do Not Track. Referrals depend on referrer availability and are estimates. They do not measure citations without clicks. Use the search consoles for crawl and impression reports.

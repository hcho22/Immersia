# Immersia's product site

The site served at `immersiacamera.app`: a landing page, support, the privacy policy and the terms of use, static pages in `public/` in the app's Orbit look (`taste/immersia-app` holds its values and rules).
It is plain HTML, CSS and one small script, with no framework or package of its own.
Its one build step puts the support address into those last three ("Deploying" below).
Cloudflare serves it as a Worker with static assets and no code of its own (`wrangler.example.jsonc`).

## What it holds

- `public/index.html`, `public/styles.css` and `public/main.js`: the page.
  It reads whole without the script; the script adds the scroll story, the Camera picker and the Darkroom's toners.
- The scroll story in "How a Film works" plays as the reader scrolls.
  With Reduce Motion, without the script, or where a short window or a large text size cannot hold its words and the iPhone on one screen, it shows its four steps as four still iPhones.
- `public/fonts/`: Manrope, made from the app's own font files (`App/Immersia/Sources/Resources/Fonts/`) as WOFF2, with its SIL Open Font License in `OFL.txt`.
- `public/pictures/`: the introduction's practice picture as each Camera develops it, from `App/Immersia/Sources/Resources/Introduction/`, as WebP; `LICENSE.txt` gives its CC0 source.
  The app icon is `AppIcon.png` from the app's asset catalog, made smaller.
- `public/_headers`: a Content-Security-Policy that lets the page load only its own files, no referrer, and `no-transform`, which keeps Cloudflare from adding its analytics script to the page.
  It also keeps Cloudflare from compressing, so `styles.css` and `main.js` go without it.
- Seven of the nine pictures below the first screen are `loading="lazy"`, so a first visit sends about half the page.
  The other two are the 16mm's in color, which the scroll story also shows: made lazy, it was sent again on later visits in Safari's engine ([record 142](../Evidence/NativeApp/site-first-visit-142.md)).
- The three places for a download link (the top bar, the first screen and the end) say "Coming soon to the App Store" and link nowhere until the App Store page exists ("When the App Store page exists" below).
- `public/privacy.html` and `public/terms.html`: the privacy policy at `/privacy` and the terms of use at `/terms`, which the app links to.
  They say what [`Privacy/README.md`](../Privacy/README.md) lists, so change that list first, and change the "Last updated" date with the words.
- `public/support.html`: how to reach support, at `/support`, the App Store page's support address.
  Its times are the terms' and the privacy policy's: a report looked at within 48 hours, a privacy request answered within 45 days.
- Those three pages hold `{{SUPPORT_ADDRESS}}` where the support address goes.
- `public/404.html`: the page for an address the site does not have.

No page shows a price or a maker or film name, and the landing page shows nothing Immersia v1 does not do (no Group Films).
It sets no cookie, runs no analytics and asks nothing of any other site.
`sh Scripts/verify-web.sh` checks those rules and runs in validation's documents part.

## Changing it

Open `public/index.html` through a local server, since its addresses start at `/`, for example `python3 -m http.server -d Web/public 8000`.
`npx wrangler dev` from this folder (with `wrangler.jsonc` copied from the example) serves it as Cloudflare does, with the headers.
After a change, look at it at 1440 and 390 points wide, with Reduce Motion on, and with the browser's text size doubled.

A pull request that changes only `Web/` and documents runs validation's documents part alone, on no Mac (`Scripts/validation-scope.sh`).

## Deploying

1. Copy `wrangler.example.jsonc` to `wrangler.jsonc` (git ignores it).
2. Set `IMMERSIA_SUPPORT_ADDRESS` in `App/Immersia/Config/Server.local.xcconfig`, once mail to that address reaches an inbox.
3. Log in to the Cloudflare account that holds `immersiacamera.app` with `npx wrangler login`.
4. From the repository's root:

```sh
sh Scripts/build-web.sh && (cd Web && npx wrangler deploy)
```

`build-web.sh` runs `verify-web.sh --deploy`, then makes `dist/` (git ignores it), the copy of `public/` with the support address that Cloudflare serves.
It refuses to build without the address.

`wrangler` is not a dependency of the repository.
The first deploy also makes the address's DNS record and certificate, so it can take a few minutes to answer.

Only the live site shows what Cloudflare does to the files, so look once it is up:

```sh
curl -s -o /dev/null -D - -H 'Accept-Encoding: br' https://immersiacamera.app/styles.css | grep -i content-encoding
curl -s -H 'User-Agent: Mozilla/5.0' https://immersiacamera.app/ | cmp - Web/dist/index.html
curl -s -H 'User-Agent: Mozilla/5.0' https://immersiacamera.app/privacy | cmp - Web/dist/privacy.html
curl -s -H 'User-Agent: Mozilla/5.0' https://immersiacamera.app/terms | cmp - Web/dist/terms.html
curl -s -H 'User-Agent: Mozilla/5.0' https://immersiacamera.app/support | cmp - Web/dist/support.html
```

The first answers `content-encoding: br`, and the others nothing: Cloudflare compresses the style and has added no script to a page.

## When the App Store page exists

1. Add `public/_redirects` with one line, `/app https://apps.apple.com/app/id<digits> 302`, using the app's App Store id.
2. In `public/index.html`, turn each of the three `<span class="... soon">` labels into a link to `/app`: `<a class="pill press" href="/app">Get the app</a>` in the top bar, `<a class="main press" href="/app">Get it on the App Store</a>` on the first screen and `<a class="round press-round" href="/app">Get the app</a>` at the end.
3. Remove the `.soon` rules from `public/styles.css`, then deploy as above.

`verify-web.sh --deploy` refuses a site that links to the App Store without that redirect, or that has both a link and the "Coming soon" words.

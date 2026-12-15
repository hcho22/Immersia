# Immersia's product site

The landing page served at `immersiacamera.app`: one static page in `public/`, in the app's Orbit look (`taste/immersia-app` holds its values and rules).
It is plain HTML, CSS and one small script, with no framework, build step or package of its own.
Cloudflare serves it as a Worker with static assets and no code of its own (`wrangler.example.jsonc`).

## What it holds

- `public/index.html`, `public/styles.css` and `public/main.js`: the page.
  It reads whole without the script; the script adds the scroll story, the Camera picker and the Darkroom's toners.
- The scroll story in "How a Film works" plays as the reader scrolls.
  With Reduce Motion, without the script, or where a short window or a large text size cannot hold its words and the iPhone on one screen, it shows its four steps as four still iPhones.
- `public/fonts/`: Manrope, made from the app's own font files (`App/Immersia/Sources/Resources/Fonts/`) as WOFF2, with its SIL Open Font License in `OFL.txt`.
- `public/pictures/`: the introduction's practice picture as each Camera develops it, from `App/Immersia/Sources/Resources/Introduction/`, as WebP; `LICENSE.txt` gives its CC0 source.
  The app icon is `AppIcon.png` from the app's asset catalog, made smaller.
- `public/_headers`: a Content-Security-Policy that lets the page load only its own files, and no referrer.
- `public/_redirects`: `/app`, which every "Get the app" link opens, goes to the App Store page.
- `public/404.html`: the page for an address the site does not have.

The page shows no price, no maker or film name, and nothing Immersia v1 does not do (no Group Films).
It sets no cookie, runs no analytics and asks nothing of any other site.
`sh Scripts/verify-web.sh` checks those rules and runs in validation's packages part.

## Changing it

Open `public/index.html` through a local server, since its addresses start at `/`, for example `python3 -m http.server -d Web/public 8000`.
`npx wrangler dev` from this folder (with `wrangler.jsonc` copied from the example) serves it as Cloudflare does, with the headers and the `/app` redirect.
After a change, look at it at 1440 and 390 points wide, with Reduce Motion on, and with the browser's text size doubled.

A pull request that changes only `Web/` and Markdown runs validation's packages part alone (`Scripts/validation-scope.sh`).

## Deploying

Deploy once the app's App Store page exists.

1. Put the app's App Store id (digits only) in place of `APP_STORE_ID` in `public/_redirects`, and commit it.
2. Copy `wrangler.example.jsonc` to `wrangler.jsonc` (git ignores it).
3. Log in to the Cloudflare account that holds `immersiacamera.app` with `npx wrangler login`.
4. From the repository's root:

```sh
sh Scripts/verify-web.sh --deploy && (cd Web && npx wrangler deploy)
```

The check refuses to pass while `public/_redirects` still holds the placeholder.
`wrangler` is not a dependency of the repository.

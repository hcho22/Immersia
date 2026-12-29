# The Product Site's First Visit 142

A first visit to the product site now sends less than half of what it did: 466,662 bytes instead of 990,425 in Chrome, and 460,659 instead of 985,229 in Safari's engine.
The first text and the first screen's picture show sooner in both.
Visitors see it once the site is deployed again, which is done by hand (`Web/README.md`).

## What was sent for nothing

- None of the nine introduction pictures below the first screen was lazy, so all of them loaded beside the first screen's own picture, also for a visitor who never scrolled.
- `no-transform` keeps Cloudflare from adding its analytics script to the page, but it was sent with every file, and it also keeps Cloudflare from compressing.
  On the live site `styles.css` arrived as 25,755 bytes and `main.js` as 8,017 whatever encoding was asked for, while `fonts/OFL.txt`, whose rule leaves `no-transform` out, arrived compressed.

## The change

- Seven of the nine pictures are `loading="lazy"`.
- `/styles.css` and `/main.js` have rules of their own in `Web/public/_headers` that remove the joined `Cache-Control` and set it again without `no-transform`, as `/fonts/*` already did.
  They are still asked about on every visit (`max-age=0, must-revalidate`), and the page and the pictures keep `no-transform`.
- `Scripts/verify-web.sh` refuses a site that loses either half.

### Why seven and not nine

The other two show the 16mm's picture in color, which the scroll story also shows as a background.
With all nine lazy, Safari's engine sent that picture whole again (70,666 bytes) on all 8 return visits measured after the page had been scrolled through, where the site before sent nothing.
Making only one of the two lazy was tried both ways: with the one in the Camera picker loading at once it was still sent again, and with the one among the seven looks it was not.
Both load at once, so the outcome does not hang on which comes first in the page.
In Chrome that costs nothing, since it fetched the picture on a first visit even when it was lazy.
In Safari's engine a first visit is 70,636 bytes larger than with nine, on a fast connection.

## How it was measured

The site before is `main` at e885179a, and the site after is this change on top of it.
Both ran side by side under `wrangler dev` 4.177.0, Cloudflare's own local server for these files, which reads `_headers` as the live one does.
It does not compress as the live one does, so a small server in front of it compressed text that lacked `no-transform`, counted every answer's body, and for the times shared out one slow connection over HTTP/2.
Its compression came within 21 bytes of the live site's for `fonts/OFL.txt` (zstd 2,031 against 2,052, Brotli 1,846 against 1,854).
The live site's page, style and script were byte for byte those of the site before.
The browsers were Chrome 159 and Playwright's WebKit 27.2, the engine of Safari and not Safari itself.

Counts, the same at 390 and 1440 points wide:

| Visit | Chrome before | Chrome after | Safari's engine before | Safari's engine after |
| --- | --- | --- | --- | --- |
| First, not scrolled | 17 requests, 990,425 B | 13 requests, 466,662 B | 16 requests, 985,229 B | 12 requests, 460,659 B |
| First, then scrolled to the end | 17 requests, 990,425 B | 17 requests, 966,620 B | 16 requests, 985,229 B | 16 requests, 960,617 B |
| Second, not scrolled | 13 requests, 0 B | 13 requests, 0 B | 12 requests, 0 B | 12 requests, 0 B |
| Third, scrolled to the end | 13 requests, 0 B | 13 requests, 0 B | 12 requests, 0 B | 13 requests, 0 B |
| First, script switched off | 16 requests, 982,408 B | 16 requests, 963,544 B | 15 requests, 977,212 B | 15 requests, 957,643 B |

`styles.css` went from 25,755 to 6,786 bytes and `main.js` from 8,017 to 3,076 in Chrome (zstd); over plain HTTP Safari's engine took gzip, 6,081 and 2,974.
The page itself is 105 bytes longer.

Times in milliseconds, the median with the lowest and highest in brackets, old and new in turn, after one load of each that was thrown away.
There were five loads each at 10 Mbit/s with 60 ms and three each at 1.6 Mbit/s with 150 ms, 390 points wide.

| Connection | What | Chrome before | Chrome after | Safari's engine before | Safari's engine after |
| --- | --- | --- | --- | --- | --- |
| 1.6 Mbit/s | First text | 1,732 (1,732-1,756) | 624 (592-624) | 836 (833-840) | 492 (487-508) |
| 1.6 Mbit/s | First screen's picture | 5,057 (5,055-5,061) | 2,579 (2,574-2,579) | 2,286 (2,284-2,289) | 2,045 (2,041-2,046) |
| 1.6 Mbit/s | The seven looks, jumped to at the first text | 5,199 (5,193-5,209) | 5,082 (5,075-5,085) | 5,338 (5,326-5,354) | 5,138 (5,130-5,155) |
| 10 Mbit/s | First text | 388 (384-396) | 248 (240-248) | 251 (250-254) | 215 (212-230) |
| 10 Mbit/s | First screen's picture | 898 (898-901) | 497 (497-502) | 497 (493-506) | 433 (429-445) |
| 10 Mbit/s | The seven looks, jumped to at the first text | 922 (918-925) | 905 (900-910) | 992 (980-995) | 952 (939-955) |

In Chrome at 1.6 Mbit/s, 3.8 seconds after the visit began, the site before still showed an empty iPhone on the first screen, and the site after showed its picture.

The server in front sends files in the order they were asked for, while Cloudflare puts the style ahead of the pictures, so expect a smaller gain in the first text on the live site.
An earlier trial with all nine pictures lazy on the live site found the first text 40 to 60 ms sooner in Chrome, before any compression, and the seven looks up to 0.3 s later for a visitor who jumps straight to them.

## What was checked

- Every picture was drawn (11 of 11) once the page was scrolled through, in both engines and at both widths, and Chrome's layout shift was no larger than before (at most 0.0003).
- A link to `#cameras` or `#darkroom` ends exactly on its section, with every picture in sight drawn.
- Each of the five Cameras was picked: no new request in Chrome, and one, the Super 8's picture, in Safari's engine at 390 points wide, when that picture had not come near yet.
- Chrome's screenshots of the first screen, before and after, are the same in every pixel.
  Those of Safari's engine differ only inside the first screen's picture, by as much as two of the site before do.
- With the Camera picture, the seven looks and the Darkroom's print on a screen 390 points wide, nothing has moved.
  In Safari's engine every pixel is the same, and in Chrome at most 0.2% of them differ, by at most 8 of 255 levels.
- Without the script the browsers load every picture at once, as they are meant to.
- The page, `404.html`'s answer and the pictures keep `no-transform` and the Content-Security-Policy, and every file asked about with its tag answers 304 with no body, a compressed one too.
- `sh Scripts/verify-web.sh` passes with and without `--deploy`.
- Three tests in `Scripts/Tests/test_verify_web.py` plant each fault in a copy of the site: a picture made eager, the 16mm's picture made lazy, and a rule missing, joined or with `no-transform`.
  All three fail against the script before, two of them and four tests that expect a sound site to pass fail against the site before, and the whole file passed ten rounds in a row.
- CI runs the check on Linux: it and its tests also pass here with `dash` as the shell and `mawk` 1.3.4 as awk.

## What was not

- The change is not live, so what Cloudflare sends for it is not yet seen; `Web/README.md` gives the two commands to run after a deploy.
- Safari on an iPhone was not used.
- Firefox was not used.

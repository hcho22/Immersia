# The Web Album Keeps the Pictures It Has Shown 150

A viewer who goes back to the web album, taps a picture in it or opens its link again no longer downloads the pictures their browser has already shown.
The browser keeps each viewing copy and asks before it shows it again, and the server still decides every time.

## What it cost

- Every picture was answered `private, no-store`, so the browser kept none.
- The album's grid and a picture's own page show the same viewing copy of about 0.4 MB.
- Each return to the album therefore sent every picture on and near the screen again, and the Worker read each from R2 again.
- The bytes were always the same: a stored picture never takes other files (`reserveUpload` in `Backend/convex/pictures.ts`).

## The change

All of it is in the picture route of `Backend/worker/src/index.ts`.

- A viewing copy that a page asks for (`Sec-Fetch-Dest: image`) is answered with the picture's id as its `ETag` and `Cache-Control: private, no-cache`.
  The browser may keep it, and must ask before each use.
- When the browser asks with that tag, the Worker first asks Convex for the grant, as for any picture, and only then answers 304, before it reads R2.
  An album switched off or a picture removed is refused as before.
- To every browser but WebKit those answers also carry `Vary: *`.
  `no-cache` alone does not hold on a page reached by going back: there Chrome and Firefox show each kept picture the viewer scrolls to without asking, for as long as the page is open.
  WebKit asks without it, and with it would never offer the copy it kept.
- Everything else stays `private, no-store`: a picture opened by its own address, the full file, the ZIP, and a browser that sends no `Sec-Fetch-Dest`.
  The pages stay `no-store` too, which is what makes a return ask again.
- Every other picture answer carries `Vary: Sec-Fetch-Dest`, so a copy kept for a page never answers for its address.

These simpler forms were not enough:

- `no-cache` without `Vary: *`, `no-cache, must-revalidate`, and `max-age=0, must-revalidate`.
  With each, a viewer who had scrolled through the album, gone to another site and come back could scroll through it once more after it was switched off: Chrome showed 78 pictures and Firefox 70, and neither asked for one.
- Keeping the copy for every request: with its page memory off, Chrome's Back showed a picture at its own address from its disk after the album was switched off, and asked nobody.
- Making the pages themselves cacheable would let a return show an album that is no longer shared.

If a picture can ever take a new file under the same address, its tag must change with it.

## How it was measured

On 2026-12-28 the Worker at commit 599e0241 and the changed one ran in turn in workerd, three rounds with the order reversed in the second, behind a local server that stands in for Convex and R2 and counts what each step asks.
The album holds 675 pictures, each viewing copy a real JPEG padded to 400,000 bytes, over HTTP/2 at 10 Mbit/s with 60 ms added to each request.
The link models neither TCP slow start nor loss, and the pages are sent uncompressed, which is most of what is left after the change.
The browsers were Chrome 159, a browser built on Firefox 162 and the WebKit of macOS, each 390 points wide with an empty store at the start.
Chrome was measured with its page memory on, as people have it, and with it off, as when Chrome has let a page go.
Times are medians, on an Apple silicon Mac that other work shared.
In the rows below the old Worker's times moved by up to 2.4 times between rounds and the changed one's by at most 1.3; every count was the same in all three.

| Browser | Step | Pictures sent whole, and R2 reads | Sent | First screen drawn |
| --- | --- | --- | --- | --- |
| Chrome | A picture tapped | 1, now 0 | 0.407 MB, now 0.007 MB | 529 ms, now 191 ms |
| Chrome | Back by the page's link, after a minute | 22, now 0 | 8.991 MB, now 0.189 MB | 5,724 ms, now 276 ms |
| Chrome | The link opened again | 22, now 0 | 8.991 MB, now 0.189 MB | 3,750 ms, now 228 ms |
| Chrome | The link opened after the browser was closed | 22, now 0 | 8.991 MB, now 0.189 MB | 4,061 ms, now 221 ms |
| Firefox | A picture tapped | 1, now 0 | 0.407 MB, now 0.007 MB | 477 ms, now 154 ms |
| Firefox | Back by the page's link | 14, now 0 | 5.789 MB, now 0.188 MB | 4,386 ms, now 228 ms |
| Firefox | The browser's own Back | 14, now 0 | 5.789 MB, now 0.188 MB | 4,378 ms, now 253 ms |
| Firefox | The link opened again | 14, now 0 | 5.789 MB, now 0.188 MB | 2,781 ms, now 223 ms |
| WebKit | A picture tapped | 1, now 0 | 0.407 MB, now 0.007 MB | 463 ms, now 141 ms |
| WebKit | Back by the page's link | 16, now 0 | 6.590 MB, now 0.188 MB | 2,790 ms, now 221 ms |
| WebKit | The browser's own Back | 16, now 0 | 6.590 MB, now 0.187 MB | 2,781 ms, now 222 ms |
| WebKit | The link opened again | 16, now 0 | 6.590 MB, now 0.188 MB | 2,784 ms, now 224 ms |

**Chrome's own way back within a minute was already quick, and is not quicker now.**
Chrome holds the album it left in memory and draws it in under 0.1 s with no request.
With its page memory off it asks for the page alone and draws it in 0.22 to 0.26 s, before and after.
In one of three rounds the old Worker sent 21 pictures again there and took 3.5 s.

The first opening costs what it did: 22, 14 and 16 pictures, and 8.99, 5.79 and 6.59 MB.

A picture tapped while the album was still arriving never left a half-kept file behind: every one of the album's pictures that reported its size was whole.
WebKit reports no size for a picture it shows from its store, so there the check was that none was missing from the screen.

### What it does to the bill

Almost nothing.
Convex is asked as often as before, except on the browser's own Back in WebKit, where the pictures are shown again under a page that was itself asked for and granted.
Were each of 1,000 usual events a month opened again 100 times, Chrome's 22 reads each would be 2.2 million R2 reads, $0.79 at $0.36 a million, and nothing within R2's 10 million free reads.
The gain is the viewer's wait and mobile data.

### Slower than before

A picture opened by its own address replaces the kept copy.
The next page that shows it gets that one picture whole again, as before the change.

## After the Host switches the album off, or a picture is removed

Each browser went through ten ways of returning, or nine without Chrome's wait of a minute, twice with the old Worker and twice with the new.
They were the page's link, Back and Forward, the album opened anew, a picture's page and its own address, each before and after the browser was closed; a removed picture; and an album scrolled through, left, returned to, switched off and scrolled through again.
What the viewer saw was the same with both Workers in every case.
The album said it was not shared, every address was refused, and a removed picture was gone.
A page the browser itself had held when the viewer returned kept the pictures already on it, before the change and after it, and scrolling further showed no other.

What the browser's own folder held after the album was looked at and the browser was closed:

| Browser | Before | After |
| --- | --- | --- |
| Chrome | No picture | 22 pictures, 8.83 MB |
| Firefox | No picture | 14 pictures, 5.65 MB |
| WebKit | No picture | 17 pictures, 6.80 MB |

The viewing copies a page showed now rest there until the browser clears them, each beside its address, which holds the Join Code.
Chrome's and Firefox's own files held that code before too.
No page shows a copy without a new yes from the server.
A viewer could already save each of these pictures while the album was shared.

## Tests

"a picture the browser kept is not sent again, and is shown again only once the server grants it" (`Backend/tests/join-page.test.ts`) counts the Worker's questions to Convex and its reads from storage for each request.

| Broken on purpose | How it failed |
| --- | --- |
| The Worker before the change | 200 with every byte and 1 storage read, where 304 with none was due |
| 304 answered before the grant | 0 questions to Convex, where 1 was due |
| Any tag accepted | 304, where a picture with another tag was due whole |
| A tag marked weak refused | 200 with every byte, where 304 was due |
| Every request for a viewing copy kept | The address opened by itself answered 304, where 200 was due |
| No `Vary: *` | Chrome on Android was told `sec-fetch-dest` |
| `Vary: *` for WebKit too | Safari was told `*` |

It passed ten times in a row.
The whole backend suite passed, 208 tests in 14 files, as did the typecheck and the run against Convex's local backend, 24 tests in 5 files.

## Not proven

- No iPhone, Android phone or hosted service was used.
  Safari itself was not run; the WebKit measured is the one macOS gives apps.
- Whether Cloudflare's network passes the tag and the 304 on as the local runtime does.
  It may mark a tag as weak, which the Worker accepts.
- Whether every other browser follows Chrome or Firefox with `Vary: *`.
  One that keeps nothing with it downloads the pictures as before.
  One that ignored it, and also skipped the question after going back, would show kept pictures the viewer had already seen there.
- A browser may clear its storage at any time, sooner on a full phone, and then downloads the pictures as before.
- Safari before 16.4 sends no `Sec-Fetch-Dest`, so it keeps nothing and works as before.

# Going Back to the Web Album 134

"Back to the album" on a picture's page now goes back in the browser's history when the picture was opened from the album before it in that tab and the browser holds that page.
Chrome then shows the album at once, where it was left, and downloads nothing.
The link goes back only for a minute after the server last showed that the album is shared, and only to an album with the same pictures.
In every other case, and always in Safari, it is the link it was.

## What was slow

- The link opened the album as a new page.
- Every page and picture of the web album is answered `no-store`, so the browser asked for the page and for every picture on the screen and just below it again.
- The new page started at its top, so a viewer who had scrolled down had to find the place again and wait for those pictures too.

## The change

`SCRIPT` in `Backend/worker/src/pages.ts`:

- A tap on a picture leaves a word as the state of the album's own history entry (`navigation.updateCurrentEntry`): the picture's id, and how many pictures the album showed out of how many places.
  The picture's page carries the same words for the album as the server had it when the picture was opened.
  The link goes back only when the two agree and the picture's page was asked for at most 60 seconds ago.
  Since [Web Picture Page 155](web-picture-page-155.md) both words give the album's version, as the server sends it, in place of the two counts.
- The album takes its word back when the browser says it does not hold the page (`pagehide` with `persisted` false), which Safari always says.
  Going back there would download the same pictures again, so the link stays the link it was.
- The album ends its own downloads as it is left.
  Chrome drops a page that is still downloading, or keeps it and lets it take its share of the connection from the picture that was opened.
- On the way back each picture that did not arrive is asked for again, those on the screen before the others, and those far from it when the viewer comes near them.
- A second tap on the link before the album is there follows the link, since a second step back would leave the album.
  A tap on the album within 0.3 seconds of its return, by the link or by Back, opens no picture, since it can be the second tap of a double tap on the link.
- The browser's own Back is held to the same minute and the same pictures on the two kinds of page that Chrome holds only since this change, and is left alone on every other.
  One is the page beside which Chrome asked for the site's icon: the first it opens on the site, whichever that is.
  The page finds the icon among its own requests (`performance.getEntriesByName`), where Chrome lists it from the moment it asked, also when the answer never came.
  The other is an album left before its pictures had arrived, which the album knows by the pictures it is missing.
- After a page that the server refused with a 404, Back asks for the page before it again.
  A page that has to load again is hidden until it has.

`Backend/worker/src/index.ts` answers `/favicon.ico` with a plain 404 without `no-store`.
Chrome asks for an icon beside the first page it opens on a site, and the join page's own 404 page, which carries `no-store`, kept Chrome from holding the album.

Nothing is written to storage or a cookie.
Three words are left as the state of history entries, which go with the tab's history: on the album's entry the opened picture's id and the two counts, on the picture's entry the same and the time it was asked for, and on a refused page's entry the word "refused".
None holds the Join Code, and the history already lists each page's address.

These simpler forms were not enough:

- `document.referrer` is empty, since the pages send `no-referrer`.
- `history.state` of the album cannot be read from the next page.
- A mark in `sessionStorage` stays behind after a tap that never opened its page, and then sends a later visit to the wrong page.
- A mark in the picture's address stays in the browser's history, and a later visit from there looks as if it came from the album.

## How it was measured

The Worker's own code at commit b2741ac7 of `main` and with the change ran in Cloudflare's local runtime, in turn, behind a local server that shapes the link and stands in for Convex and the bucket.
The link has a round trip of 50 ms at 25 Mbit/s and 100 ms at 5 and 1 Mbit/s; it models neither TCP slow start nor loss, so a real link is slower.
Phone-sized Chrome 159 and the Mac's own WebKit ran on an Apple silicon Mac that other work shared.
"Safari" in the tables is that WebKit, version 21624.5.1, the engine of the Mac's Safari, in a phone-sized view.
The pictures are developed from the repository's CC0 scene, with viewing copies of about 0.4 MB each.
Each number is in milliseconds: the median of five runs, or three where marked, with the lowest and highest in brackets.
A step ends when every picture on the screen has arrived.

A visit opens the album, opens a picture, taps "Back to the album", opens another picture and uses the browser's Back.
This is its "Back to the album" in Chrome, from the top of the album:

| Link | Pictures | Before | After |
| --- | --- | --- | --- |
| 25 Mbit/s | 81 | 3,516 (3,511-3,520) | 60 (49-62) |
| 25 Mbit/s | 675 | 3,577 (3,568-3,588) | 59 (52-77) |
| 25 Mbit/s | 5,400 | 3,935 (3,902-3,940) | 141 (97-149) |
| 5 Mbit/s | 81 | 16,637 (16,628-16,644) | 61 (59-64) |
| 5 Mbit/s | 675 | 16,713 (16,699-16,714) | 63 (52-75) |
| 5 Mbit/s | 5,400 | 17,059 (17,042-17,064) | 97 (94-128) |
| 1 Mbit/s | 81, 3 runs | 81,678 (81,674-81,690) | 49 (46-61) |
| 1 Mbit/s | 675, 3 runs | 81,849 (81,839-81,864) | 67 (66-70) |
| 1 Mbit/s | 5,400, 3 runs | 82,970 (82,965-82,976) | 132 (94-132) |

Counts do not depend on the machine's load: the step made 23 requests and downloaded 10.2 to 10.3 MB before, and makes 0 and downloads 0 now.

The whole visit in Chrome, as the sum of its five waits:

| Link | Pictures | Before | After | Downloaded |
| --- | --- | --- | --- | --- |
| 25 Mbit/s | 81 | 8,040 (7,978-8,058) | 4,547 (4,544-4,604) | 21.3 MB, now 11.1 MB |
| 25 Mbit/s | 675 | 8,202 (8,176-8,214) | 4,686 (4,639-4,692) | 21.3 MB, now 11.1 MB |
| 25 Mbit/s | 5,400 | 9,711 (9,662-9,718) | 5,933 (5,881-5,981) | 21.6 MB, now 11.3 MB |
| 5 Mbit/s | 81 | 35,773 (35,773-35,839) | 19,194 (19,150-19,241) | 21.3 MB, now 11.1 MB |
| 5 Mbit/s | 675 | 36,015 (35,993-36,042) | 19,350 (19,327-19,369) | 21.3 MB, now 11.1 MB |
| 5 Mbit/s | 5,400 | 37,501 (37,491-37,532) | 20,596 (20,566-20,618) | 21.6 MB, now 11.3 MB |
| 1 Mbit/s | 81, 3 runs | 172,033 (172,006-172,054) | 90,429 (90,428-90,436) | 21.3 MB, now 11.1 MB |
| 1 Mbit/s | 675, 3 runs | 172,429 (172,397-172,443) | 90,661 (90,613-90,682) | 21.3 MB, now 11.1 MB |
| 1 Mbit/s | 5,400, 3 runs | 175,512 (175,492-175,518) | 92,708 (92,696-92,716) | 21.6 MB, now 11.3 MB |

A viewer who had scrolled a third of the way down came back to the top before, and comes back to the same place now.
"Same place" is when the pictures left were on the screen again, which before took a scroll back to them.

| Link and pictures, Chrome | Before, album shown | Before, same place | After, same place | Picture requests |
| --- | --- | --- | --- | --- |
| 25 Mbit/s, 675 | 3,570 (3,566-3,582) | 7,869 (7,579-8,328) | 61 (48-75) | 60, now 0 to 2 |
| 5 Mbit/s, 675 | 16,703 (16,695-16,713) | 43,546 (42,637-44,857) | 70 (51-115) | 60, now 0 |
| 5 Mbit/s, 5,400, 3 runs | 17,055 (17,054-17,274) | 43,910 (43,517-44,639) | 179 (127-310) | 62, now 0 to 11 |

## Safari

Safari never holds a `no-store` page, so nothing changes in it: the link opens the album as before, with the same requests in the same time.

| Link | Album | Before | After | Picture requests |
| --- | --- | --- | --- | --- |
| 25 Mbit/s | 81, from the top, 3 runs | 2,600 (2,596-2,600) | 2,602 (2,592-2,603) | 16, now 16 |
| 25 Mbit/s | 675, from the top | 2,656 (2,651-2,670) | 2,645 (2,643-2,654) | 16, now 16 |
| 25 Mbit/s | 5,400, from the top | 3,145 (3,060-3,243) | 3,168 (3,087-3,235) | 16, now 16 |
| 5 Mbit/s | 81, from the top, 3 runs | 12,139 (12,135-12,165) | 12,151 (12,146-12,151) | 16, now 16 |
| 5 Mbit/s | 675, from the top | 12,206 (12,186-12,222) | 12,209 (12,153-12,221) | 16, now 16 |
| 5 Mbit/s | 5,400, from the top, 3 runs | 12,575 (12,519-12,582) | 12,566 (12,518-12,577) | 16, now 16 |
| 1 Mbit/s | 675, from the top, 3 runs | 59,470 (58,796-59,543) | 59,356 (58,959-59,541) | 16, now 16 |
| 25 Mbit/s | 675, scrolled a third in | 2,647 (2,645-2,660) | 2,656 (2,650-2,660) | 46, now 46 |
| 5 Mbit/s | 675, scrolled a third in, 3 runs | 12,215 (12,213-12,216) | 12,213 (12,212-12,218) | 46, now 46 |

An earlier form of this change went back in Safari too.
It kept the place, and it showed its first full screen later than the link did where the viewer had scrolled in (3,269 ms against 2,669 ms at 25 Mbit/s, and 24,484 ms against 12,572 ms at 5 Mbit/s with 5,400 pictures), so it is not made.
WebKit has the pictures in memory, but each carries `loading="lazy"`, and WebKit asks again for a picture it holds when the page defers it (`CachedResourceLoader::determineRevalidationPolicy` in its source).
With the opened picture's number in the album's own address, and the pictures around it without `loading="lazy"`, the same place came back in 186 ms (177-196) at 25 Mbit/s and 257 ms (254-259, 3 runs) at 5 Mbit/s.
The number would show in the address bar and in a link copied from it, so that is a choice of its own.

Playwright's WebKit 26.0 is no stand-in for Safari here: it took the pictures from memory in spite of the attribute.
Measure this page in the Mac's own WebKit or on a simulator.

## The icon's answer

Chrome holds a page for going back only where nothing beside it was answered `no-store` in a way it counts, and the icon was.
Without the icon's answer Chrome loads the album page again in its place.
In four of five runs at 5 Mbit/s with 675 pictures it then asked for the page and 21 pictures again and took 16.0 seconds, and in one it still had the pictures in memory and took 0.3 seconds.
Anything added to the album page that Chrome counts the same way, such as a script's own request answered `no-store`, would bring that back.

## Bad conditions

In Chrome with 675 pictures, scrolled into the album, unless said.

| Condition | Before, album shown | After, album shown | Before, same place | After, same place |
| --- | --- | --- | --- | --- |
| Processor slowed six times, 25 Mbit/s | 3,705 (3,660-4,339) | 185 (135-305) | 8,368 (7,630-8,905) | 189 (138-317) |
| A picture tapped before the album's pictures arrived, 25 Mbit/s | 3,591 (3,586-3,609) | 1,676 (1,667-1,985) | 9,335 (9,315-9,717) | 1,679 (1,668-1,988) |
| A picture tapped before the album's pictures arrived, 5 Mbit/s | 16,719 (16,712-16,725) | 7,657 (7,628-7,754) | 44,821 (36,142-44,889) | 7,659 (7,629-7,755) |
| A picture tapped before the album's pictures arrived, 1 Mbit/s, 3 runs | 81,909 (81,842-81,995) | 37,326 (37,277-37,411) | 170,000 (170,000-170,000) | 37,328 (37,278-37,412) |
| The same in a second tab, 5 Mbit/s | 16,704 (16,694-16,719) | 7,651 (7,620-7,663) | 44,815 (44,718-44,859) | 7,652 (7,620-7,664) |
| A picture looked at for 62 s, 5 Mbit/s, 3 runs | 16,727 (16,722-16,729) | 16,725 (16,722-16,751) | 44,882 (44,703-44,885) | 43,591 (43,555-44,868) |
| Chrome has let the album go, 5 Mbit/s | 16,728 (16,691-16,734) | 279 (274-17,469) | 43,546 (40,588-44,904) | 279 (274-17,470) |

- The connection dropped while the picture is open, then the link: Chrome's error page before, the album as it was left now.
- Pictures that failed in a dropout while the album loaded: all 8 on the screen are shown after the link, before and now, in three runs of three.
- "Save this picture" and then the link at 5 Mbit/s: the picture is saved whole, and in 3.5 seconds instead of 19.8, since the album no longer takes its share of the connection.
- 170,000 ms is where the measurement stops waiting.
- The slowed processor stands in for an older phone and is not a measurement of one.

A picture opened one second after the album, before the album's own pictures had arrived, opens as soon as before:

| Link | Before | After |
| --- | --- | --- |
| 5 Mbit/s | 1,230 (1,191-1,855) | 1,225 (1,216-1,253) |
| 1 Mbit/s | 4,710 (4,670-4,753) | 4,730 (4,669-4,808) |
| 5 Mbit/s from a host that shares the link evenly between answers | 1,234 (1,216-1,255) | 1,221 (1,202-1,253) |

## What got slower

- The browser's Back, more than a minute after the picture was opened, to an album that was left while its pictures were still arriving loads it again.
  Before, Chrome let such a page go where many pictures were on their way, and could keep it where only the last few were.
  Where it would have kept it, Back is now slower by a whole load of the album.
  Where it had let it go, Back loaded the album before too, and showed the screen about two seconds sooner than it does now.
  Chrome asks for the same 37 pictures both ways, and a page that loads itself again also asks for the picture that was opened, which going back took from memory.
  It asks for that one first, and the local server finished it last, so the screen was full only when all 38 had arrived.
  A server that answers in another order would show another difference; what the change adds is one picture of 0.4 MB.
- The browser's Back to the first page Chrome opened on the site, after that minute, loads the album again as before, in about the same time, and asks for one picture more.
- Back to any other page is what it was, such as the album in a second tab once its pictures have arrived.

| Back at 25 Mbit/s with 675 pictures, scrolled in | Before | After | Requests |
| --- | --- | --- | --- |
| The first page, within a minute | 172 (170-183) | 38 (24-50) | 1, now 0 |
| The first page, after 65 seconds | 4,121 (3,719-5,733) | 3,877 (2,573-4,647) | 38, now 39 |
| A second tab left with many pictures on their way, after 65 seconds, 3 runs | 3,839 (3,712-4,713) | 5,915 (5,912-5,934) | 38, now 39 |
| A second tab left with the last few on their way, after 65 seconds | 51 (17-3,723) | 55 (37-4,986) | 0 to 38, now 0 to 39 |
| A second tab with every picture there, after 65 seconds, 3 runs | 39 (35-49) | 46 (30-50) | 0, now 0 |

- Leaving an album of 5,400 pictures costs the opened picture a little on the first album page of a visit, since Chrome now keeps that page.
  At 25 Mbit/s the picture took 841 ms (835-891) against 804 ms (788-852), and 1,269 ms (1,230-1,315) against 1,073 ms (1,067-1,122) with the processor slowed six times.
  The icon's answer alone costs the same (832 ms (813-850) and 1,266 ms (1,166-1,297)), and opening a picture from a later album page took as long before as it does now.
  With 675 pictures and the slowed processor it took 517 ms (497-544) against 495 ms (481-581).
- Where Chrome has let the album go, it loads the page again in its place.
  In four of five runs it still had the pictures in memory and showed the place in 0.3 seconds.
  In one it asked for 37 pictures again and showed the place after 17.5 seconds, where the link had shown the album's top after 16.7 seconds and the place after 43.5 seconds.
- Pictures of the event that arrive while a picture is open are not in the album that the link shows within the minute, where they were before.
  They are there the next time the album loads.

## What a viewer sees after the Host switches the album off

The album is switched off while the picture's page is open.

| | Before | Now |
| --- | --- | --- |
| The link, within a minute of opening the picture, Chrome | The page says the pictures are not shared | The album as it was left |
| The link after that minute, and always in Safari | The page says the pictures are not shared | The same |
| Chrome's Back to the first page it opened on the site, within that minute | The page says the pictures are not shared | The album as it was left |
| The same, after that minute | The page says the pictures are not shared | The same |
| Chrome's Back to an album left while its pictures were arriving, within that minute | Either, by how much was on its way | The album as it was left |
| The same, after that minute | Either, by how much was on its way | The page says the pictures are not shared |
| Chrome's Back to any other album page | The album as it was left | The same |
| Chrome's Back from a picture that was refused | The first page asks again, any other is the album as it was left | The page says the pictures are not shared |
| Safari's Back | The page says the pictures are not shared | The same |

- The album as it was left comes from the browser's memory and shows only pictures that this viewer's browser had already loaded.
- V2-FR-47 gives the switch a minute.
  The link and Back to the pages that Chrome holds only since this change keep to it, counted from the server's last answer and not from the last return, so coming back again and again does not lengthen it.
  The same holds where the first page is a picture's own, and where the album was left for another site.
- Chrome's own Back to any other page has no such limit, as before: Chrome holds a page for about three minutes and counts from each time it is left.
- Every request is still refused: the next picture's page says the pictures are not shared, and a picture's address answers 404, as before.
- A picture removed, or arrived, before the opened one was asked for makes the link, and Back to the pages held to the minute, ask for the album again.
  One removed while the picture is open is in the album as it was left for the same minute.
- Back from a picture that was itself removed asks for the album again also on such a page, where Chrome showed it from memory before.
  It costs what the link cost and takes the removed picture out.

## Tests

`Backend/tests/join-page.test.ts` runs the page's own script in a stand-in for one browser tab (`Backend/tests/support/tab.ts`) and counts what it asks the Worker for.
The stand-in reads the page's elements as the Worker sent them, so a tap reaches the picture or the link that was tapped and what is around it.
It asks for the icon as Chrome does, and holds no page beside an icon that may not be stored, or one that goes on downloading.
Each test failed against at least one deliberate break of the change, 43 in all.

- The link goes back and asks for no page and no picture, also after the browser's Forward, after Back and another picture, and after the picture's page is loaded again.
- Where the browser does not hold the album the link opens it, and where the browser let it go it loads again in its own place in the history.
- A second tap neither leaves the album nor stays on the picture, and the second tap of a double tap opens no picture.
- Seven other ways to a picture's page follow the link, and a tap with a key held is left to the browser.
- Saving a picture saves it and stays on its page.
- What the pages leave in the history holds no Join Code.
- The link shows the album from memory for a minute after the server last shared it, and after that asks.
- The browser's Back keeps to that minute on the page beside which the icon was asked for, whichever page it is, and on an album left before its pictures arrived, and to nothing on any other.
- After a refused picture Back asks for the album again, and after a page that only failed to answer it does not.
- An album that has changed loads again, by the link and by Back.
- Pictures that failed are asked for again, those on the screen first and those far from it later.
- Opening a picture ends the album's own downloads.
- The missing icon's answer carries no `no-store`, and the album still does.

## Not proven

- No iPhone, Android phone or hosted service was used.
  A phone short of memory may let the page go sooner, and a header or script that the hosted service adds could keep Chrome from holding it; the album then loads again as described above.
- The Navigation API came with Chrome 102, Safari 26.2 and Firefox 147.
  An older browser keeps the link as it was.
- Firefox was not run: the build at hand was version 144, which has no Navigation API.

# The Introduction (089)

On 2026-12-13 the captain chose what Immersia shows on a first launch, from three clickable previews: "One slow frame".
One practice picture of a sample scene is taken, sealed, developed for 6 seconds and shown as each Camera makes it.
PRD 2.1 FR-02 states the behavior, and FR-03 the shorter Camera descriptions he asked for on Choose a Camera the same day ("too wordy").

## What he chose

- The Camera of the practice picture: the 6×6.
- The opening line: "Your journal begins here."
- The development wait: 6 seconds.
- One short line for every Camera on Choose a Camera, the 6×6's "Borderless square picture", with nothing about when pictures show.
  Load Film keeps each Camera's full text.

## The sample pictures

The introduction's eight pictures are made from one photograph, "Smallest Jizo, a stone wearing a red hat and bib, Kanmangafuchi abyss, Nikko, 2016", by DimiTalen.
Its author released it under CC0 1.0 on Wikimedia Commons: https://commons.wikimedia.org/wiki/File:Smallest_Jiz%C5%8D,_a_stone_wearing_a_red_hat_and_bib,_Kanmangafuchi_abyss,_Nikko,_2016.jpg
It shows a stone statue and no person.

- `introduction-scene.jpg` is the photograph cut square, undeveloped.
- The other seven are the photograph developed by the app's own renderer with today's looks (`film-look-5`), one for each Camera and Film Stock, through `Probes/LookReviewBoards`, then made smaller for the app (at most 1,200 pixels a side).
- The Super 8's and the 16mm's are single frames.
- They are under `App/Immersia/Sources/Resources/Introduction`, about 2.2 MB together, with the source and the whole CC0 text in `introduction-license.txt`.

Since 2026-12-22 the Disposable's picture, here and on the product site, is developed with `film-look-6`, its brighter print ([098](disposable-daylight-098.md)); the other six looks are the same in both versions.

DEC-05's rule is that the app ships only the captain's own material.
The preview he approved said that its pictures came from a CC0 photograph and that his own can replace them later with no code change, so they are an exception for the introduction only.
They have a purpose of their own in the Media Catalog, `introduction`, so they never show as Camera samples, which stay empty until he supplies his shots.

Since 2026-12-31 they have one more place, by the captain's choice: each Camera's Preview on a Group Film's Load Film screen.
It listed Camera samples only, so a TestFlight tester saw it open empty for every Camera (V2-FR-10).
It now shows the introduction's pictures of that Camera, never the undeveloped scene, until the catalog holds a sample of that Camera, which then takes their place with no code change (`CameraSamplesView.pictures`).
Load Film for a personal Film is as it was, with no samples button.

To replace them, put the new files under the same names and update their hashes and rights in `MediaCatalog.json`.

## How it behaves

- The decision is made once, after launch recovery and before the Journal draws, and recorded on the iPhone at that moment (`Introduction.launched`).
  A first launch closed partway, with Films already there or opened from a join link is therefore also the last chance, and nothing shows later by surprise.
- Where the Films cannot be read, nothing shows and the next launch decides.
- A join link that arrives while the introduction shows closes it.
- A Film Stock look leads to its Camera on Choose a Camera, and Load Film keeps its own default Film Stock, since Load Film was not to change.
- The App Clip has neither the introduction nor its pictures, and has an empty catalog of its own.


## What the checks found

`IntroductionUITests` holds the first launch, leaving, the second launch, an iPhone that already has a Film, a launch from a join link, the Settings row, the practice picture up to Choose a Camera, and Xcode's accessibility audit of four of the steps.
`ContentSizeTests` draws every step at all 12 text sizes and reads its words back from the picture.
Both were run on an iPhone SE (3rd generation) and an iPhone 17 Pro simulator, and the screenshots were looked at from the smallest size to the largest.
They found these faults, all corrected:

- On the iPhone SE at the largest size the shutter covered the practice screen's words.
  The Viewfinder area now gives up height to them.
- "Processing" was wider than its disc at the accessibility sizes, and the looks' captions ran into each other.
- The opening was a few points taller than the iPhone SE's screen, so it scrolled.
  Its drawing now gives up that height.
- The Settings row's icon kept one size and was taller than its words at the smaller sizes, so the row did not grow with them.
  The icon now grows with the text.
- Choose a Camera's and Settings' size sweeps are scrolled by held drags.
  With one more row in Settings, a drag began on the Subscription row and opened it on iOS 27.2, as a drag on a catalog row did before.
  The sweep now begins its drags beside those rows.
  In landscape `XCUICoordinate.screenPoint` stays in portrait coordinates, so the first version of that correction moved a drag that was already clear of the row, and the sweep stuck at the largest size here and on CI.
  It works out the start from the window's own size instead.

With the simulator's Reduce Motion on, the same screen tests passed and the development ring moved once a second in place of sweeping.

One local failure is not the introduction's.
On an iOS 27.2 simulator the local purchase test `testABoughtPackCarriesTheTokenIsCreditedOnceAndIsFinishedOnlyOnceTheServerHoldsIt` can stop at a "Sign in to Apple Account" prompt, because StoreKit asks Apple's sandbox for an account instead of using the local fixture.
The app before this change and the app with it behaved alike.
Each stopped in both of its runs made right after the app was removed from the simulator, and each passed all four of its runs of that one test with the app already there.
Runs of the whole class with the app already there passed, except one, of the app before this change.
Nothing was entered in the prompt.
The documented fixture gate stays iOS 26.2, which CI uses.

## What only an iPhone can show

Group G in `manual-validation.md` has the scenarios: a real first install, the practice picture with VoiceOver and Reduce Motion, and a join link opened on a first launch.

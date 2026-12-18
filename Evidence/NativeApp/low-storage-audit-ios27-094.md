# Low-Storage Audit on iOS 27 094

On an iOS 27.2 simulator `LowStorageUITests.testAuditStillReportsContrastFindingsOutsideItsExceptions` failed on `main` (`0104a9d`).
With the Load-low-storage exceptions withheld, the contrast audit reported "Disposable", the Camera's name, and not "Sealed until Development", the reveal chip, which the test required.
"Disposable" is one of that audit's two exceptions, so the audit itself still passed and nothing outside the exceptions was reported; only the test's choice of the element it expects failed.
This record measures what the auditor sees at that pose on iOS 27.2, says why the name and not the chip is flagged, and names what changed.

## What the auditor sees on iOS 27.2

Environment: Xcode 27.3 (27C47), an iPhone 17 Pro simulator (402 by 874 points) with iOS 27.2 (24B8117), and the one dark appearance Orbit has.

The pose is the end of the Load Film screen's Form, where the warning and Load Film are on screen together, the same pose as the audit it keeps narrow (`testLoadFilmWarnsJustUnderTwoGigabytes`).
Frames read from the audit's accessibility tree at that pose:

| Element | Frame (points, y) | Where it sits |
| --- | --- | --- |
| The navigation bar | 78 to 132, in a sheet whose top is at 62 | |
| The Camera's name, "Disposable" | 46.6 to 101.3 | Wholly behind the bar |
| The reveal chip, "Sealed until Development" | 122.3 to 140.3 | Its top 9.7 points behind the bar, the rest below the bar's bottom edge |

Scrolled, the bar draws a grey band with a hard bottom edge.
Behind the band the name is blurred and dim.
The band's edge cuts the chip, and the chip's lower half shows sharp below it.

Contrast was measured with `qa13-measurement-049/contrast.swift.txt` on each element's frame, in the screenshot of the pose and in the screenshot of the top of the Form, at rest:

| Element | At rest, at the top of the Form | At the low-storage pose |
| --- | --- | --- |
| The Camera's name | #FFFFFF on #000000, 21.00:1 | 1.64:1 over its frame, 1.35:1 over the part inside the sheet |
| The reveal chip | #D4D4D4 on #1A1A1A, 11.74:1 | 11.65:1 over its frame, 11.74:1 over the part below the bar |

So the auditor is right on iOS 27.2: the bar fades the name, and the part of the chip below the band keeps its contrast, while the band dims the top of its words.
Neither is a contrast defect at rest, where both measure as `orbit-083.md` found them.

On a 390-point iPhone 17e simulator with iOS 27.2 the same pose leaves the whole chip behind the band.
The bar is at 63 to 117 points in a sheet whose top is at 47, the name at 16.6 to 71.3 and the chip at 92.3 to 110.3, and the auditor flags both, the two entries and nothing else.

On iOS 26.5, which CI runs, the same pose puts the chip under the bar's soft scroll-edge blur, which fades it, and on a 390-point iPhone the name too (`orbit-083.md`).
This Mac has no iOS 26.5 simulator, so the iOS 26.5 side rests on CI's run of the changed test.

## What changed

- The test expects the element the bar fades on the iOS it runs on: the Camera's name from iOS 27, the reveal chip before it.
  It still requires the audit with the entries withheld to fail, and to report nothing outside them.
- Both entries stay, each measured at rest: the name's for iOS 27 and for a 390-point iPhone on iOS 26, the chip's for iOS 26 and for a 390-point iPhone on iOS 27.
  The comment above them in `App/Immersia/UITests/AuditExceptions.swift` says which iOS fades which.
- Once no gate runs the audit on iOS 26, the test's iOS 26 branch goes, and the chip's entry stays only while a 390-point iPhone on iOS 27 runs the audit.

## Runs

All on this Mac with Xcode 27.3 and iOS 27.2 simulators, from `test-without-building` with `-only-testing`, no reruns.

| Run | Simulator | Result |
| --- | --- | --- |
| The test before this change, on `main` (`0104a9d`) | iPhone 17 Pro, light | Failed at the chip assertion, reporting `["Disposable"]`; the audit it keeps narrow (`testLoadFilmWarnsJustUnderTwoGigabytes`) passed, accepting "Disposable" |
| `LowStorageUITests`, all 8 tests | iPhone 17 Pro, light | 8 passed |
| `LowStorageUITests`, all 8 tests | iPhone 17 Pro, dark, as the gate's second pass runs it | 8 passed |
| The changed test, `-test-iterations 10` | iPhone 17 Pro, light | 10 of 10 passed |
| The changed test with the name's entry taken out of `AuditException.accepted` | iPhone 17 Pro, light | Failed: "Only the withheld entries are reported: [\"Disposable\"]" |
| The changed test | iPhone 17e, light | Passed, reporting the name and the chip |
| `JournalFlowTests`, all 9 tests, which hold every other audit with an exception | iPhone 17 Pro, light | 9 passed |

The iOS 26.5 side, where the test expects the chip, is CI's run on its iPhone 17 Pro simulator.

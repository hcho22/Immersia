# Pictures That Stay 164

An event's page said "All your pictures are sent" beside the notice that one of them could not be developed and stays on the iPhone.
The page now counts the picture that stays.

## What was wrong

The page's line read two numbers: the pictures in the upload queue, and those sent since the app was opened.
A picture enters the queue only once it has developed, so one that cannot develop was in neither number.
With another picture sent and nothing queued, the page said that all were sent.
A guest who believed it could delete the app, and the picture with it.

The same words came up in two more cases with the same cause:

- During the minute in which Development tries a picture three times, before the notice comes.
- While a picture just taken has yet to develop.

The v2 PRD has a picture whose Development fails stay waiting while Development tries again (section 7's table of cases, V2-FR-33), and has the page say how many wait (V2-FR-35).

## What changed

- A picture counts as waiting from the moment it is saved until the server has it: while it has yet to develop, while Development tries it again, and in the queue.
  The app tells by the original, which goes only once the server has the picture (V2-FR-36).
- A picture that failed to develop three times counts as staying instead: "1 sent, 1 stays on this iPhone".
  The count changes before the notice comes, so the two never disagree.
- "All your pictures are sent" shows only when neither is left.
- The page counts again as the camera closes, so a picture just taken is in the line at once.
- The mini-app's request to keep it open follows the waiting count, so it now also shows while a picture has yet to develop.
  It does not show for a picture that only stays, since keeping the mini-app open would not send it.

Which pictures are sent, and which originals are deleted, is as before.


## What was shown

The app's own event page was run on an iPhone 17 simulator with iOS 27.2 against a stand-in server.
The guest took two pictures, and the original of the second was overwritten with zeros on the phone, so it can never develop.
The same steps ran on main and with the change.

| Moment | Page on main | Page with the change |
|---|---|---|
| One sent, the other tried again | "All your pictures are sent" | "1 waiting to send, 1 sent" |
| After 60 seconds, with the notice that one could not be developed | "All your pictures are sent" | "1 sent, 1 stays on this iPhone" |
| One sent, one just taken and still to develop | "All your pictures are sent" | "1 waiting to send, 1 sent" |

In both builds, the original of the sent picture was deleted and the other's was kept.
Counting a full Roll of 27 pictures took 2.6 ms.

## What holds it

- `testThePageNeverSaysAllAreSentWhileAPictureStaysOnTheIPhone` in `GroupFilmsTests` sends one picture, damages another and reads the page's words before each of the three tries and beside the notice.
- `testAPictureThatStaysWithACopyInTheQueueIsNotCountedAsWaiting` there has two Instant pictures whose copy in the queue and stored print are both damaged: they stay, and neither counts as waiting.
- `testAPictureSavedButNotYetDevelopedInTheMiniAppDevelopsAndGoesFromTheFullApp` in `MiniAppHandOffTests` holds that a saved picture waits before it develops.

With main's way of counting put back, all three fail.
`testDevelopmentWaitsWhileTheCameraIsOpenAndResumesWhenItCloses` told by the waiting count that nothing had developed.
It now reads the queue, and it fails when Development runs with the camera open.

## What stays as it was

- The count of pictures sent starts again at zero when the app is opened, and does not go down when a picture is withdrawn.
  With every sent picture withdrawn, the page still says "All your pictures are sent".
- A picture that stays is tried again after the app is next opened, and counts as waiting until it has failed three times again.
- The notice comes once and a later one can replace it; the count stays.

## What is not proven

No physical iPhone and no real server took part.

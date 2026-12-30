# Roll Balance 149

The Rolls sheet and Settings now ask for a Host's balance beside the packs on sale, instead of after them, and ask for it once.
A purchase is followed by one reading of the balance and the history instead of two of the balance and one of the history.
The balance after a purchase can no longer be replaced by an older answer that arrives late.

## What was slow

- `RollShop.refresh` asked for the catalog, waited for the App Store's prices, sent a subscription where there was one, and only then asked for the balance, and after it the history.
- `RollShop` then told Group Films that the balance may have changed, and Group Films asked the server for the same number again.
- The buttons of the Rolls sheet stay off until the last of these answers.

It was also wrong in one case.
With a balance answer held up on the way while a purchase was credited, the sheet showed 3 Rolls after a purchase that made them 8.

## The change

- `refresh` starts reading the balance and the history beside the catalog.
- `readBalance` asks for both at once, and hands the balance to Group Films (`GroupFilms.keepBalance`), which no longer asks for it.
- `RollShop` counts the server's answers to a credit, a purchase's or a subscription's.
  A balance or history asked for before such an answer is not kept, and both are read again after it.
  They are read for the Account signed in by then, which may not be the one that bought.
- An answer for an Account that has left is dropped, as before, and is not handed to Group Films either.

Nothing changed on the server or in what is sent to it, so an installed app and a newer server, or the reverse, meet as before.

## A purchase, step by step

How a purchase is reported, credited and finished with the App Store is unchanged in order and in condition.
Before and after, the app asks for the Account's token, buys with it, sends the signed transaction to the server, and finishes the transaction only when the server's answer says it credited or refunded it.
After every other answer, and after none, the transaction stays unfinished and is reported again later.
The change adds one count between that answer and the finish, and changes only which balance is read once both are done.

The steps were written down before and after the change for six answers (credited, refunded, no Account, not on sale, refused, unreachable), each with the purchase bought in the sheet, handed over later by the App Store, and left unfinished from an earlier run.
All 18 lists, and what the sheet said at the end of each, were the same before and after, in three of three runs.
A purchase the App Store handed over twice at once was reported once, before and after.

## How it was measured

The app's own `RollShop`, `HostingSession` and `GroupFilms` ran against a stand-in server that counts every question and answers each after 0.3 seconds, with a stand-in for the App Store.
They were built for Mac Catalyst without optimization, on an Apple silicon Mac that other work shared, from main at e885179a and from the change on it.
The two ran in turn for five rounds, changing places each round.
The counts were the same in every round; the times are medians, and no round was more than 0.02 seconds from its median.

| What the Host does | Requests | Balance shown | Last answer |
| --- | --- | --- | --- |
| Opens Rolls, prices at once | 4, now 3 | 0.61 s, now 0.31 s | 1.22 s, now 0.30 s |
| Opens Rolls, prices after 0.5 s | 4, now 3 | 1.12 s, now 0.31 s | 1.72 s, now 0.30 s |
| Opens Settings while signed in | 5, now 4 | 0.92 s, now 0.61 s | 1.54 s, now 0.61 s |
| Buys a pack | 5, now 4 | 0.61 s, now 0.61 s | 1.52 s, now 0.91 s |
| Opens Rolls with a subscription that brings its free Rolls | 5, now 6 | | 1.55 s, now 0.92 s |
| Opens Rolls with a subscription linked to another Account | 5, now 4 | | 1.55 s, now 0.62 s |

With a balance answer held up while a purchase was credited, the sheet showed 3 Rolls before and 8 now, in five of five rounds each.
A Rolls sheet opened a second time already shows the balance it read before, so the wait shows on the first opening after launch, and whenever the balance has changed.

The times count only the stand-in's 0.3 seconds an answer; a real server and the real App Store take their own.
In money it is next to nothing: a thousand openings and purchases save a thousand calls, a fifth of a cent at Convex's published price of $2.20 for a million.
The gain is the wait.

## What costs more

- A subscription's free Rolls come once ever for an Account, and that one opening asks 6 questions instead of 5.
- When the balance cannot be read, Group Films keeps the last one it had, where it showed 0 before.
  The screens that show it, Load Film and adding Rolls to an event, still ask for it themselves each time they open.
- A balance `RollShop` asked for before Rolls were set aside for an event, and answered only after, can show in Group Films until its next reading.
  Closing the Rolls sheet or Settings cancels their question, so this needs a purchase's own reading to be that late.
  The server still refuses more Rolls than the balance holds.

## Forms that were not kept

- Keeping only the newest question's answer lost the balance: with Settings open, a Rolls sheet closed before its answer left Settings with none, in five of five rounds.
- Reading again after every answer about a subscription asked 6 questions at each opening where the subscription is linked to another Account.
- Reading after a credit for the Account that bought, whoever is signed in by then, left the next Account's balance empty until its next opening, where it signed in before the answer.
- Taking the balance from the purchase's own reply and asking only for the history was tried earlier: one request fewer, the same 0.9 seconds, and more code to keep it right.

## Tests

`RollShopTests` in `App/Immersia/Tests/RollShopStoreKitTests.swift` holds the change, by the questions asked and never by a clock.

| Test | What it holds | What made it fail |
| --- | --- | --- |
| `testOpeningAndBuyingAskForTheBalanceOnceEachAndGroupFilmsShowIt` (new) | one reading of the balance and the history for an opening and for a purchase, shown by Group Films too | the code before the change |
| `testTheBalanceShowsBeforeWhatIsOnSale` (new) | the balance and its history show while the catalog's answer is still kept back | the code before the change |
| `testAnAnswerFromBeforeAPurchaseNeverHidesItsRolls` (new) | a late balance or history never replaces the one read after a purchase | the code before the change, and the change without its count of credits |
| `testACreditAnsweredAfterItsAccountLeftReadsTheBalanceOfTheOneSignedIn` (new) | an Account that signs in before a credit's answer sees its own balance and history | the code before the change, and the change with its reading for the Account that bought |
| `testAnActiveSubscriptionIsSentOnceForItsFreeRolls` (one check added) | the history shows a subscription's Rolls after they are credited | the change without the reading after a subscription's credit |

Each broken copy failed only the tests named for it, and the other tests of the class passed.
These copies ran on Mac Catalyst.

On an iPhone 17 simulator with iOS 27.2:

- `RollShopTests` ten times in a row, on main at e885179a with the change: 90 passed, none failed.
- `ImmersiaTests` without its two StoreKit suites, on main at 47746fcd with the change: 302 passed, none failed.
- `RollsUITests`, on the same: 4 passed, none failed.

## Not proven here

- The StoreKit suites, `RollShopStoreKitTests` and `StoreKitSubscriptionTests`, were not run: they need an iOS 26.2 simulator, which this Mac does not have.
  They compile, and CI's app part runs them; it must pass before this merges, since they buy through StoreKit's test session.
- Nothing was measured on an iPhone, against the real server or against the App Store, so the seconds above are those of the stand-ins; the counts do not depend on them.

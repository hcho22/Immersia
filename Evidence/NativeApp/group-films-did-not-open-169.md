# Group Films That Did Not Open 169

On 2027-01-01 a Host with 19 Rolls saw "0 Rolls. Buy Rolls" on Load Film, and **Load Film** stayed off, also after closing Immersia and opening it again.
The Rolls sheet over the same screen said 19.
The report took it for a reading of the balance that failed.
No reading was made: the Group Films had not opened in that launch, and the screen showed a balance it did not have as 0.

## The cause

The Host had loaded a Group Film the day before, taken a Roll in it and deleted the event, all in TestFlight builds, and deleted it after that day's last launch.

1. Deleting the event deletes its Roll, and `FilmRepository.deleteFilm` records each of the Roll's folders to delete, those that were never made among them.
2. The Group Films' store is in the folder the app shares with its mini-app, which iOS names `/private/var/mobile/Containers/Shared/AppGroup/...`.
   Foundation's `standardizedFileURL` and `resolvingSymlinksInPath()` take the `/private` off a path only when that path exists.
   The store's own folder exists and a folder that was never made does not, so the two were spelled differently and the folder read as outside the store.
3. The store refuses to delete anything outside itself, with `PersistenceError.invalidAssetPath`, and keeps the record of the deletion to try again.
4. Every launch tries again in `FilmRepository.recover()`, gets the same refusal and passes it on, so `GroupFilmsSetup.make` returned no Group Films, without a word in any log.
5. With no Group Films, Load Film asks no server function and the balance stays nil, which the screen wrote as 0.

Personal Films are not touched: their store is in the app's own container, which iOS names `/var/mobile/...`.
No test saw it, because a Mac's and a simulator's folders have no `/private` in front.

A guest is held the same way once an event they shot in is gone, and so is the mini-app, which shares the folder.

## What the evidence is

| What | Result |
| --- | --- |
| The server's log of the two launches on 2027-01-01 | The app asked for the Account and nothing else until the Rolls sheet opened, whose own readings all succeeded |
| The server's log of 2026-12-31 | The event, the Host's Roll in it and its deletion, in that order, with no launch after the deletion until the next morning |
| A store under `/private/var/...`, without the fix | Deleting a Film refused, and the store then refused to open, both with `invalidAssetPath` |
| Load, take a Roll, delete the event and launch again, in the iOS 27.2 simulator with the store under `/private`, without the fix | Group Films open while the event is there, and after Delete Event the next launch fails with `invalidAssetPath`, whether or not a picture was taken |
| The same with the fix | Group Films open at every launch, with and without a picture |

The refusal itself was never read on that iPhone: build 5 writes it nowhere, and reading the store there needs the Host's yes.
[GF07](manual-validation.md#gf07---group-films-after-a-deleted-event) confirmed the fix there on 2027-01-01: TestFlight build 6, installed over build 5, opened the Group Films again with the event and its 19 Rolls.

Ruled out on the way: a missing sign-in token, two readings that ask for a token at the same moment, an app that talks to the other server, and the changes that came with build 5.

## The fix

- `FilmRepository` takes one spelling of its folder when it opens, after making it, and builds every path from that one.
- A deletion whose item is confirmed missing is finished, whatever its path.
  The earlier builds recorded the missing folder of a deleted Film by its name alone, and this clears that record, so an iPhone that is already held opens its Group Films at the first launch of a fixed build, with nothing to delete or install again.
- An item that exists outside the store is still refused, and one that cannot be looked at keeps its record.
- `GroupFilmsSetup` and the mini-app write why Group Films did not open to the iPhone's log, under the category `GroupFilms`.

## What Load Film says of a balance it does not have

A reading that fails is a separate fault with the same look: it was made once, when the screen opened, and its failure was written as 0 Rolls too.

- While the balance is being read, or could not be read, Load Film says so, never 0, and asks nobody to buy Rolls.
  Load Film is off only for as long.
- It is read again after 1, 2, 4 s and so on, at most every 30 s, until the server answers, for as long as the screen is open.
  The event page's Add Rolls does the same.
- A failed reading keeps the balance known before it, for the event page, where it used to clear it.
- A balance that a purchase brings back reaches Load Film at once, where it used to wait for a further reading.
- Where Group Films did not open, the screen says that, and what to do.

Debug builds fail the first readings with `-ImmersiaDebugFailedBalanceReads <count>`, which the screen test uses.

## Checks

In the iOS 27.2 simulator and on the Mac, with Xcode 27.3:

| Test | Without the fix | With it |
| --- | --- | --- |
| `testADeletedFilmLeavesAStoreThatOpensWhereTheIPhoneSpellsItsFolderWithPrivate` | Fails with `invalidAssetPath` | 10 rounds of 10 |
| `testADeletionAnEarlierBuildCouldNotFinishEndsAtTheNextLaunch` | Fails with `invalidAssetPath` | 10 rounds of 10 |
| `testTheRollBalanceIsReadAgainUntilTheServerAnswersAndNeverShownAs0` | With a single reading, fails: the balance is never asked for again | 10 rounds of 10 |
| `testBoughtRollsReachGroupFilmsWhereTheBalanceCannotBeReadAfterThePurchase` | With the purchase's own balance kept from Group Films, fails: it stays at 3 where 8 are held | 10 rounds of 10 |
| `testLoadFilmComesOnByItselfAfterTheBalanceCouldNotBeRead` (screen) | **Load Film** still off after 15 s | 3 rounds of 3 |

The packages `FilmPersistence` and `FilmRuntime`, the 317 hosted tests that need no StoreKit server, and the 15 screen tests of Group Films and Rolls pass.

Not covered: Group Films that did not open are tried again only at the next launch.

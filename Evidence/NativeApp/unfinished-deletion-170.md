# A Deletion That Cannot Be Finished 170

One deleted picture that could not be removed from the iPhone kept a whole store of Films from opening, at every launch.
Personal Films then showed "Journal unavailable", and Group Films were gone from the app.
[Record 169](group-films-did-not-open-169.md) ended the one cause known to have done it; this ends what any such deletion could do.

## What happened

Deleting a Film or a picture first takes it out of the store and records what is to be removed, and then removes the files.
A removal that fails keeps its record, and every launch tries it again, in `FilmRepository.recover()`.
`JournalModel` opens both stores, and it took a failure there as a reason not to open.

Two more steps of a launch let one Film hold back the others:

- Whether a save still waits is asked of each Film, and one Film whose staged files could not be looked at marked them all as still saving.
- A capture's staged copy is removed once the capture is saved, and one that could not be removed ended the recovery of every Film after it, so their waiting captures stayed unsaved.

## The fix

- `FilmRepository.removeLeftovers()` does what `recover()` does and returns what it could not remove.
  It throws only where the store cannot be read, and then the store still does not open.
  `recover()` stays as it was for its other callers.
- `JournalModel` opens with every other Film, and writes the failure to the iPhone's log under the category `Journal`.
  Nothing is said on the screen: the person was told when the deletion failed.
- The deletion keeps its record and is tried again at each launch.
- The two steps above now hold back their own Film alone.

The deleted pictures do not come back.
The Film or the capture leaves the store before any file is removed, and every screen, export and upload reads the store.
A staged copy of a capture already saved is known by its receipt and is never saved twice.

## What can cause it on an iPhone

| Condition | Can it cause this? | How it is known |
| --- | --- | --- |
| A folder that iOS spells in two ways, with and without `/private` | Yes, for Group Films. It is the only cause known to have happened, and record 169 ended it | Record 169 |
| A full iPhone | No. Either the deletion is finished, or the store does not open at all, also with nothing to delete | An 80 MB APFS volume on a Mac, filled and then given back 0 to 512 KB |
| The app and the mini-app at work in the shared folder at the same moment | In principle, for Group Films: a folder that gains a file while it is being removed, or a store the other holds for more than five seconds. The next launch finishes it | Reasoning, not seen |
| Files that iOS refuses to remove: a damaged file system, or permissions changed by a faulty restore | In principle, for both, and for as long as the damage lasts | Reasoning, not seen. The app itself never changes a file's permissions |
| A locked iPhone | No. The app's files can be used from the first unlock after a restart, and before it the store itself cannot be read | iOS's default file protection, which the app keeps for its Films. Not tried |

The tests and the pictures take the fourth: a folder without permission to change what is in it.

## Checks

In the iOS 27.2 simulator and on the Mac, with Xcode 27.3:

| Test | Without the fix | With it |
| --- | --- | --- |
| `testADeletionThatCannotBeFinishedKeepsNoOtherFilmFromOpening` (personal Films) | The Journal does not open | Passes, 10 rounds of 10 |
| `testADeletedEventsPictureThatCannotBeRemovedKeepsNoOtherGroupFilmFromOpening` | Group Films do not open | Passes, 10 rounds of 10 |
| `testAStagedCopyThatCannotBeRemovedHoldsBackNoOtherFilm` | The other Film's waiting capture stays unsaved | Passes, 10 rounds of 10 |
| `testADeletionTheStoreCannotRecordLeavesItReadableAndIsTriedAgain` | With the store's refusal passed on, fails | Passes, 10 rounds of 10 |

The first two also open the store a second time with the deletion still held, and a third time once the folder can be changed, when the deletion is finished.

In the app itself, with one Film loaded and a deleted Film's folder that cannot be removed, the build before shows "Journal unavailable" and the fixed one the Film Journal with its Film.
Once the folder can be changed, the next launch removes it, and no deletion is left.
The failure was read in the simulator's log, under `Journal`.

FilmPersistence passes with 51 tests and FilmRuntime with 131, and so do the app's 320 hosted tests, all but the two StoreKit suites, which were not run.

Not covered: no iPhone has shown such a deletion, so none of this was seen on one.
A deletion is tried again at a launch, not when the app comes back to the screen.

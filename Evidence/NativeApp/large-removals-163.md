# Large Removals 163

Delete Account, the clean-up after Clerk's notice that a user is gone, and Delete Guest Identity now finish however many Group Films and pictures a person has.
Before, all three stopped at their first step for a person with a full Disposable Roll in 64 Group Films, 1,728 pictures, and stopped there again each time they were asked.

## What failed

On Convex's local backend, with every picture stored with its viewing copy, all three answered:

> Too many reads in a single function execution (limit: 4096).

| Asked for | Answer | What was left |
| --- | --- | --- |
| Delete Account | The error, and again when asked a second time | Every picture and name, and the Clerk user, whom the server never asked Clerk to delete |
| Clerk's signed `user.deleted` notice | HTTP 500 | Every picture and name |
| Delete Guest Identity | The error | Every picture and name, and the guest's access |

After the failed Delete Account the server answered `accountDeleted` to everything else the person asked, so the app would sign them out at its next refresh, and they could not ask again.

A step counted its rows, 64 of each kind, and not what they cost.
One membership holds up to 27 pictures, and one picture with its viewing copy takes up to five of the 4,096 reads that Convex allows a mutation.

## The change

- A step stops once it has used an eighth of any limit Convex sets on one mutation, which Convex tells the mutation as it runs, and the next step goes on from there (`stepIsFull` in `Backend/convex/deletion.ts`).
- The steps run from Convex's scheduler, each scheduling the next.
  Clerk has its answer, and a guest theirs, after the first step.
  Delete Account's call still waits for the last one, as the app tells the person that the Account is deleted.
- Delete Guest Identity ends the guest's access in its first step: its secret and its tokens stop working before the rest is removed.
- A mutation that queues files to leave storage starts a drain of its own, and no longer looks at the files that wait from earlier ones.

The count alone was not enough, which only runs on the local backend showed:

- With the steps called one after another from an action, as before, 10 of 22 tries at a step were refused for a conflict with the job that empties the storage queue, since each step read the rows that job moves.
  Convex gives an action's mutation up after a few conflicts in a row.
  With the last change above, no step conflicted in any run since.
- Then 1 of 10 Delete Accounts ended halfway with "Too many writes per second. Your deployment is limited to 4 MiB bytes written per second."
  An action's mutation is not tried again after that answer, where a scheduled one is.

If the call for Delete Account is lost, the server still removes everything and asks Clerk to delete the user a minute after the last step.

## What it takes now

Each row is one removal on a server of its own, all pictures with their viewing copies:

| Full Rolls | Pictures | Steps | Delete Account, the whole wait | After Clerk's notice: its answer, then all gone | Delete Guest Identity: its answer, then all gone |
| --- | --- | --- | --- | --- | --- |
| 64 | 1,728 | 12 | 2.6 s | 0.15 s, 3.5 s | 0.02 s, 8.6 s |
| 150 | 4,050 | 28 | 13.2 s | 0.34 s, 12.8 s | 0.01 s, 7.0 s |
| 400 | 10,800 | not counted | 24.2 s | not run | not run |

The steps are those that succeeded; the server's log did not keep every one of the largest removal's.
Three of the first six removals met the limit on writes a second, and each went on to its end.
The largest step in any run read 743 documents and wrote 492.
Twenty more Delete Accounts, ten of each of the first two sizes one after another on one server, all finished with no conflict.
Their waits grew from run to run, from 2.6 to 6.2 seconds and from 17 to 36, since Convex keeps the index entries of deleted rows for four minutes and reads past them.

The times are from a Mac that was busy with other work.

## Tests

- The Backend tests now hold every function to Convex's own limits (`transactionLimits` in `newBackend`), so a function that reads or writes too much fails there too.
- Three tests remove a person with a full Roll in 40 or 70 Group Films by each of the three ways, and find nothing of theirs left and everyone else's pictures kept.
  All three fail on the code before with the limit's error.
- One test loses the call for Delete Account after its first step, and one has a mutation queue a file while an earlier one waits.
  Each fails with its part of the change taken out.

## What this does not show

- Nothing ran on Convex's cloud, where the limit on writes a second depends on the deployment.
- The app waits 60 seconds for an answer.
  A Delete Account that takes longer, which 400 full Rolls did not, tells the person that the server could not be reached, while the server goes on and finishes.
- Claim Guest Identity has a limit of its own, which this does not change: a guest with 200 Group Films could be claimed and one with 300 could not, since each place reads all of the guest's tokens again.

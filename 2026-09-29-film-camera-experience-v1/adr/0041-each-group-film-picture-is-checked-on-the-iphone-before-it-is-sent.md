# Each Group Film picture is checked on the iPhone before it is sent

ADR 0030 keeps every Group Film picture sealed until the reveal, its shooter's included, so nobody can look at a picture before everyone who joined sees it.
ADR 0029 left objectionable pictures to people: a report, the Host and support.
Apple's guideline 1.2 asks an app with user-generated content for a method of filtering objectionable material from being posted, and the app had none that runs by itself.
On 2026-12-31 the captain approved a check on the iPhone, and chose how strict it is.

**The check runs on the iPhone that took the picture.**
It runs right after Development and before the picture can be sent, in the full app and in the mini-app alike.
It needs no connection, costs nothing for each picture, and sends no picture, score or count to the server or to another company.
So the promise of no tracking stands, and nothing new is collected.

**The model is Yahoo's open_nsfw.**
It takes 6 MB, which fits the mini-app within the project's own limit of 12 MB, and its license, BSD 2-Clause, allows its use and asks only that its notice is shown.
It finds nudity and sexual scenes, and nothing else.

**A picture that leans to nudity is held back.**
The model gives a number from 0 to 1, and the check takes the average of the original's and the developed picture's.
At 0.5 or more the picture is held back.
Measured at that cutoff, it finds 72 of 100 pictures of nudity or sex.
It wrongly holds back 3 in 1,000 party pictures, about 4 at an event of 50 guests with full Disposable Rolls, and 7 in 100 pictures of swimwear and beaches.

**Only the person who took it is told.**
The Host, the other members and support learn nothing, since a wrong hold would otherwise accuse a guest.
The note says that the check can be wrong.
After the reveal the person sees the picture, and can save or delete it.

**Nobody can send it anyway.**
A way around the check would leave it without effect.
The exposure stays used, as it does for a picture that is withdrawn, and the Host's own pictures pass the same check.

**A picture that could not be checked is not sent.**
The iPhone tries three times, then keeps the picture and says so.
Each picture waiting to be sent carries the version of the check it passed, and a picture from before the check, or from an older one, is checked first.

The alternatives considered were cutoffs of 0.7, which finds fewer, and 0.2, which wrongly holds 22 in 100 swimwear pictures; other open models, which were too large for the mini-app, could not clearly be used in a paid app or held back more innocent pictures; and no check, with the sealed design explained to App Review.
The accepted costs are that some innocent pictures never reach an album; that more than a quarter of the pictures of nudity or sex pass; that violence, hate, text, age and known illegal pictures are not looked for; that a picture already in an album, or sent by an older version of the app, is not checked; and that the app and the mini-app each grow by 6 MB.

Decided by the captain on 2026-12-31.

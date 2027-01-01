# A block covers the iPhone its person used

Apple asks an app that carries people's pictures for a way to block abusive users from the service.
Until now a Host could only remove a guest from one Group Film.
Support can now block a person from every Group Film (V2-FR-58), and the open question was how to recognize one who comes back.

A Host has an Account, which a block closes.
A guest has none: Immersia knows a guest by a random number the iPhone keeps, and removing the App Clip may be enough to get a new one.
Blocking the number alone would stop only a person who does not try.

**A block covers the iPhone too.**
When support blocks someone, the iPhone they used is marked the next time it opens a Group Film.
After that, whoever joins or makes an Account on that iPhone is blocked under the same block number, as a new guest and as a new Account.

**Apple keeps the mark, and Immersia keeps nothing of the iPhone.**
The mark is one yes or no that Apple's DeviceCheck service holds for the iPhone and this developer.
It stays when the app is removed or the iPhone is erased, and it never says which iPhone it is.
The app sends a one-time code from Apple when someone joins a Group Film or makes an Account, and the server passes it on and forgets it.

**Lifting a block frees the iPhone at its next visit.**
Only a request from that iPhone can change its mark, so support lifts the block at once, and the mark goes the next time the app there opens a Group Film.

**When Apple does not answer, the person is let in.**
A party's guests are never stopped by an outage at Apple, and a block on a person holds without the mark.

The alternative considered was the guest number or the Account alone, which keeps nothing new anywhere and blocks nobody but that person, and which a new number gets past.
Keeping an identifier of the iPhone on Immersia's server was ruled out: section 8 of the v2 PRD says a guest identity is never a device identifier.
The accepted costs are that other people who use a blocked person's iPhone are blocked too, and so is its next owner, until they write to support; that the service needs one more key from Apple; and that a person with another iPhone and another sign-in is still a new person.

Decided by the captain on 2026-12-31.

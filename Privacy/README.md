# What Immersia collects

The one list of what the app, the App Clip, the website and the server collect, keep and share.
The privacy policy, the terms, the two privacy manifests and the App Store's privacy label all say what this list says.

- Privacy policy and terms: [`Web/public/privacy.html`](../Web/public/privacy.html) and [`Web/public/terms.html`](../Web/public/terms.html), served at `immersiacamera.app/privacy` and `/terms`.
- Privacy manifests: [`App/Immersia/Sources/PrivacyInfo.xcprivacy`](../App/Immersia/Sources/PrivacyInfo.xcprivacy) for the app and [`App/Immersia/Clip/Resources/PrivacyInfo.xcprivacy`](../App/Immersia/Clip/Resources/PrivacyInfo.xcprivacy) for the App Clip.
- App Store privacy label: the second table below, entered by hand in App Store Connect.

When the app, the server or a service it uses starts to collect, keep or share something else, change this list first, then the pages and the manifests.
`python3 Scripts/verify-privacy.py` fails when a manifest and the label's table disagree, and when the app links to a page the site does not have.
Nothing checks the pages' words, so read them against the first table.

## What is collected

Nothing here comes from a personal Film.
Personal Films, the Trial record and an Account holder's birth month and year stay on the iPhone.
The tables named here are the server's, in [`Backend/convex/schema.ts`](../Backend/convex/schema.ts).

| What | From | Kept by | Why | Until |
| --- | --- | --- | --- | --- |
| Display name (`accounts`): the first name from Apple or Google, or without one the part of the email address before the @ | App | Convex | Show who hosts, to everyone who opens the Group Film's link | Delete Account |
| Account number, age 16 confirmation with its time and method (`accounts`) | App | Convex | Know the Account, hold to the age rule | Delete Account |
| Email address and sign-in method | App | Clerk | Find the Account, send a code to a Host who signs in by email; for a blocked person, keep the block | Delete Account; for a blocked person, when support lifts the block if that is later |
| Name from Apple or Google | App | Clerk | Make the display name | Delete Account; for a blocked person, when support lifts the block if that is later |
| Profile picture from Apple or Google, and the address of Google's own copy | App | Clerk | Nothing: Immersia does not use or show it | Delete Account; for a blocked person, when support lifts the block if that is later; a cached copy can last about 30 days longer |
| Sign-in records: IP address, its rough area, iPhone model, app version | App | Clerk | Keep the Account safe | Delete Account; for a blocked person, when support lifts the block if that is later |
| Event: title, Host, Camera, times, settings (`events`) | App | Convex | Run the Group Film | 12 months after the reveal; its Roll records stay for the Host's balance, without the title |
| Guest's name, exposures used, times of joining and leaving (`memberships`) | App, App Clip | Convex | Run the Group Film, show who took a picture | 12 months after the reveal |
| Developed picture, its smaller copy, number and capture time (`pictures`) | App, App Clip | Cloudflare R2, Convex | The shared album | Its shooter or the Host removes it, or 12 months after the reveal; a removed picture's number and time stay until then |
| Guest identity: a random number and a secret's verifier (`guestIdentities`, `guestSessions`) | App, App Clip | Convex | Give a guest their place back | Delete Guest Identity, or 12 months after the last album ends |
| Notification address and a random number for the installation (`pushTokens`) | App | Convex, Apple | Say that an album has revealed | Sign out, Delete Account, Delete Guest Identity, or Apple says the address no longer works |
| Report: picture, reason from a fixed list, time, reporter (`reports`) | App, App Clip | Convex | Act on objectionable pictures | 90 days after it is settled, or the album's end if sooner |
| Block: the sign-in's or the guest identity's number, the time, a block number, and whether it is only for the iPhone used (`blocks`, `liftedBlocks`) | Support | Convex | Keep an abusive person out of Group Films | Support lifts it, also after Delete Account or Delete Guest Identity; a lifted block's number stays and names nobody |
| The mark of a blocked iPhone: one yes or no, in Apple's DeviceCheck | App, App Clip | Apple, which never says which iPhone it is | Recognize a blocked person's iPhone | The next time that iPhone opens a Group Film after the block is lifted |
| One-time code from Apple for reading the mark | App, App Clip | Nobody: the server passes it to Apple | Recognize a blocked person's iPhone | Not kept |
| The email about a report: Group Film title, reason, time and random numbers, with no picture and no guest's name | Convex | Cloudflare sends it, the support mailbox's provider keeps it | Tell support | No longer needed |
| Roll purchase: Apple's transaction number, pack, time, refund (`purchases`, `rollLedger`) | App | Apple, Convex | Keep the Roll balance right | Kept for accounting; Delete Account removes the link to the Account |
| Subscription's original transaction number, for an Account (`subscriptionLinks`) | App | Apple, Convex | Add a subscriber's Rolls once | Kept without the Account after Delete Account |
| Request and error logs: IP address, kind of device or browser, time | App, App Clip, a Group Film's web page, website | Convex, Cloudflare | Fix faults, stop misuse | Each company's own schedule |
| Mail to support: address and message | Mail | Cloudflare forwards it, the support mailbox's provider keeps it | Answer it | No longer needed, or the writer asks |

The app makes the display name itself when the Account is created, and has no screen to change it.
Clerk stores its own copy of the profile picture, and Immersia's server receives neither the picture nor its address.
In a test with a real Google sign-in, deleting the Account removed that copy within seconds.
Clerk's image network still served a cached one afterwards, with headers that allow about 30 days, and when it ends has not been seen.
The cached copy opens only at its exact address, which holds a random id and which Immersia never shows.
A picture's file can hold the camera model and exposure that the iPhone writes into it, and never a location, since the app never asks for one.
The website and a Group Film's web page set no cookie and run no analytics.
Immersia has no advertising, no analytics and no tracking, and sells nothing it collects.
The mark and the one-time code change no answer of the label below: Immersia learns only a yes or a no about the iPhone that asks, keeps neither, and lists the block itself under User ID.
Google receives what a person gives it when they choose to sign in with Google.
Apple gives crash reports and totals only for people who chose in iPhone Settings to share them, which is Apple's collection and not the app's.

## The App Store privacy label

In App Store Connect, open the app, then App Privacy.

1. Privacy policy URL: `https://immersiacamera.app/privacy`. Leave the privacy choices URL empty.
2. "Do you or your third-party partners collect data from this app?": Yes.
3. Choose the data types in the table.
4. For every one of them: used for App Functionality alone, linked to the person's identity, and not used for tracking.

The label covers the app and the App Clip together, and also what the sign-in service collects through the app.
The last column says which manifest declares the type: the app's, the App Clip's, or the one inside Clerk's own SDK, which Xcode adds to the app's privacy report.

| Apple's data type | What it is in Immersia | Manifest |
| --- | --- | --- |
| Name | Display name, guest's name, name from Apple or Google | App, App Clip |
| Email Address | A Host's sign-in | App |
| Coarse Location | The rough area of a sign-in's IP address | Clerk |
| Photos or Videos | Group Film pictures, profile picture | App, App Clip |
| Other User Content | Group Film titles, reports | App, App Clip |
| User ID | Account number, guest identity | App, App Clip |
| Device ID | Notification address, installation number | App |
| Purchase History | Roll packs, the subscription's transaction number | App |
| Other Diagnostic Data | Request and error logs, a sign-in's iPhone model and app version | Clerk |
| Other Data Types | Age 16 confirmation, times of joining and leaving, exposures used | App, App Clip |

Leave every other type unchosen.
Those that may look as if they apply:

- Phone Number: Clerk's SDK declares it, but Immersia offers no sign-in by phone.
- Audio Data: sound is recorded only for a personal Film's Movie and stays on the iPhone.
- Precise Location: the app never asks for it.
- Payment Info: Apple takes every payment.
- Customer Support: mail to support is written outside the app.
- Sensitive Info: each Group Film picture is checked for nudity on the iPhone, and neither the result nor a picture held back is sent.
- Crash Data and Product Interaction: the app sends neither.

# Public services 167

Immersia's App Store release has its own services, set up on 2026-12-31 beside the development ones that the TestFlight beta goes on using.
They were proven from sign-up to a deleted Account with made-up people, at no cost and without a purchase.
Nothing was submitted for review, and real purchases stay off: `APPLE_ENVIRONMENTS` is `Sandbox`.

This record leaves out the services' addresses, the support inbox and every key id on purpose.

## What was set up

| Where | What | State |
| --- | --- | --- |
| Clerk | A production instance on Immersia's own domain | Email code, Apple and Google on, password off, webhook for deleted users |
| Google Cloud | A project for Immersia alone with one web client | The sign-in works for its one test user; the consent screen is not published |
| Convex | The production deployment of the beta's project | The functions of this change, and every value of step 5 |
| Cloudflare | A private R2 bucket with a token for it alone | Answers unsigned requests with 400 |
| Cloudflare | The join page's Worker, the report relay and the review codes Worker | Deployed |
| Cloudflare | Email Routing for the support address | Forwards to the support inbox |
| Apple | A push key for production and this app alone | Accepted by APNs |

Nothing was moved from the beta, by the captain's choice: it held one Account, two ended events and no pictures, and its Rolls were test purchases.

## What was proven on the public server

| Check | Result |
| --- | --- |
| Sign up with an emailed code, make an Account | Made; the token's issuer and audience are the ones the server asks for |
| Host an event of 3 Rolls with the free ones | 5 free Rolls became 2 |
| Open the join page with no app, join as a guest without an Account | The page names the event; joined |
| Send two pictures | Stored; the album was refused before the reveal and whole after it |
| Open the web album | Shows both pictures |
| Report a picture | The relay's email was delivered to the support inbox, by Cloudflare's own log |
| Sign in again as the reviewer, from the review codes page | Works |
| Make the open event of SETUP.md's steps, then delete it | 7 days long; its page offers to join, and answers 404 once deleted |
| Sign in with Google, through Immersia's own client | An Account was made; Google asks only for the name, email address and profile picture |
| Delete an Account as the app does | The Account and its sign-in at Clerk are gone |
| Delete a user at Clerk | The webhook removed the Account |
| Send a test alert to made-up devices | APNs answers `BadDeviceToken` for production, so it accepts the key, and `BadEnvironmentKeyInToken` for the sandbox, which the key does not cover |

The test Accounts, their events and pictures, and their mail rules were deleted afterwards.
Two made-up Accounts and the revealed event "Review album", with four pictures of nobody, stay for App Review by the captain's choice.

## The Google profile picture

Clerk copies it at sign-in and keeps the name and email address beside it; Immersia's server receives none of it, and the session token carries none.
Deleting the Account removes Clerk's stored picture: a fresh request answered 404 within seconds, and the plain address did within the hour its cache allows.
Clerk's image network still served its cached copy ten minutes later, and its headers allow about 30 days.
When that copy ends was not seen.

## Found on the way

- Clerk refuses Apple's identity token without the nonce it was asked with, so the app now sends one.
- A code sent before a new mail rule works bounces, and Clerk's mail service then sends nothing more to that address.
- The review codes Worker first bounced Clerk's other mail, such as "New device signed in", which risked the same; it now takes and drops it.
- Google shows a client's secret once, and Google Cloud refuses a Google account without 2-step verification.

## Left open

- Publish Google's consent screen once the privacy policy is online, with an address of Immersia's own as its contact. Until then only the test user can sign in with Google.
- Sign in with Apple against the production instance needs a signed build on an iPhone.
- Whether the report emails land in the inbox or in its spam folder can be seen only there.

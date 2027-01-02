# Setting up the real services for v2 Stages 1 to 4

This is the list of what the captain creates, in the order to create it, before Stages 1 to 4 can be proved on iPhones and the real services ([the v2 PRD](../2026-09-29-film-camera-experience-v1/2026-11-22-film-camera-experience-v2-prd.md), section 12).
Services set up before the rename are carried over by the guided script ([rename PRD](../2026-09-29-film-camera-experience-v1/2026-12-01-immersia-rename-prd.md), sections 4.3 and 4.4).
Every value below goes into the Convex deployment's environment or an untracked `App/Immersia/Config/Server.*.xcconfig`, never into the repository.
**Steps 1 to 10 set up the development services, which the TestFlight beta runs on; step 11 sets up the public services beside them, which the App Store release runs on.**
`Backend/.env.example`, `App/Immersia/Config/Server.local.xcconfig.example`, `Backend/worker/wrangler.example.jsonc`, `Backend/relay/wrangler.example.jsonc` and `Backend/review-codes/wrangler.example.jsonc` hold no key or secret, only placeholders for them; the first also names the four Roll Packs and the server's defaults, commented out.
Stage 3 adds steps 1a (the App Clip's identifiers), 4a (the join page's Worker), the Worker's secret in step 5, the mini-app's lines in step 7 and step 9 (the App Clip experience); Stages 1 and 2 can be proved without them.
Stage 4 adds step 10 (App Store Connect: the Roll packs, the In-App Purchase key and the server notifications) and its values in step 5.
**Step 10 is for the beta until the public sale opens ([ADR 0039](../2026-09-29-film-camera-experience-v1/adr/0039-rolls-are-sold-in-four-packs-and-free-to-testers-until-the-prices-are-confirmed.md))**: the four Roll Packs sell in TestFlight alone, where Apple charges nothing, and what the public sale changes is at the end of the step.
A subscriber's free Rolls wait for the v1 subscription's price (DEC-02).

Each step names the values it produces and where they go.
Where a vendor's dashboard has moved since 2026-11-22, the vendor's own page linked in the step is the authority.

## The guided script

`bash Scripts/setup-v2-services.sh`, run from the repository's root on the Mac that builds for the iPhones, walks through steps 1, 1a, 2, 3, 4, 4a, 5, 5a, 6 and 7 in that order.
It does itself what Convex's and Cloudflare's command-line tools can do once the captain has logged in to them in the browser (the Convex project, its development deployment, its environment and the push; the R2 bucket and the join page's Worker; every generated secret), and pauses with the exact dashboard steps, links and values to copy where only the captain's own login can act (Apple Developer, Clerk, Google Cloud, Cloudflare's R2 token and the join host's domain).
It writes `Backend/worker/wrangler.jsonc`, `App/Immersia/Config/Server.local.xcconfig` and `Backend/.env.local` (which Convex's CLI writes to select the deployment), refusing to start unless git ignores all three.
Secrets are read with hidden prompts or from the push key's own `.p8` file and go only to the Convex deployment's environment and the Worker's secrets, never to the terminal, a log or a file.
Progress, stage marks and public values only, is kept outside the repository, in `~/.local/state/immersia/setup-v2-services.state` (or under `$XDG_STATE_HOME`): a run stopped anywhere resumes at the stage it stopped in, a finished stage is skipped, `--list` shows each stage and whether it is done, and `--redo <stage>` runs one again.
It ends with a check: the deployment answers with the functions pushed and has every value of step 5, the configuration file sets every key of step 7 and the app's own rule (`ServerConfiguration` in `Packages/ImmersiaServer`, compiled from its source) accepts it, publishable key included, and the join host serves Apple's association file.
Step 8 (after the Host signs up), step 9 (after a build of the **ImmersiaWithClip** scheme is uploaded) and step 10 (the Roll Packs) are left for later, and the script says so when it ends, as it does for the DeviceCheck key of steps 1 and 5.
`Scripts/Tests/test_setup_v2_services.py` runs it end to end against stand-ins for the vendors' tools.

## Before you start

1. **Clerk's plan: the free Hobby plan (open check OC-8, the captain's decision of 2026-11-23).**
   Clerk's Hobby plan fixes a session's maximum lifetime at seven days "regardless of activity", and its iOS SDK cannot extend that by refreshing.
   **On the free plan, a Host can be asked to sign in again during an event that runs past seven days from their sign-in** (an event of seven days plus a 24-hour reveal delay always does), so V2-FR-08 and success measure M-4 are not met for such events.
   The PRD's requirements are unchanged; this is a known gap of the chosen plan.
   The lifetime is a setting of the Clerk instance, not of the app or the server: the app never assumes it, and Clerk's SDK keeps refreshing the session while the app is in use.
   Moving to Clerk Pro later ($25 a month, or $20 billed yearly, as read on 2026-11-22), which sets a native session lifetime from 5 minutes to 10 years, is a change in Clerk's dashboard alone, with no code change; a lifetime of 30 days would cover every event.
   Manual check V03 shows the free plan's behavior at eight days.
2. **What Stage 4 sells is decided, and the captain confirmed its prices on 2026-12-31 (OC-5, [ADR 0039](../2026-09-29-film-camera-experience-v1/adr/0039-rolls-are-sold-in-four-packs-and-free-to-testers-until-the-prices-are-confirmed.md)).**
   There are four Roll Packs, of 10, 25, 50 and 100 Rolls, and everyone gets five free Rolls once, the server's default.
   One Account can add at most 200 Rolls through test purchases.
   A subscriber's larger free amount is still open with the subscription's price (DEC-02), so the server gives none.
   Until step 10 is done on a deployment, that deployment sells nothing (`purchases:catalog` lists no pack, and the app says Rolls are not on sale yet), and Stage 4's sandbox and App Review proofs (section K of `Evidence/NativeApp/manual-validation.md`) cannot run against it.
   For the beta's development deployment, items 1 and 3 to 5 were done on 2026-12-30 (`Evidence/NativeApp/roll-packs-at-apple-166.md`), so it sells the packs in the sandbox.
   Still to do there: item 2, which waits for DEC-02, item 6, the sandbox testers, and item 7, with a submission to App Review.
3. **The App ID's capabilities.**
   The v2 build adds four capabilities to the existing App ID `app.immersiacamera.FilmJournal`: Sign in with Apple, Push Notifications, Declared Age Range and Associated Domains.
   A build without the local configuration file signs with none of them, so v1 builds are unaffected until the configuration file is added on a Mac.

## 1. Apple Developer: capabilities and the push key

1. In Certificates, Identifiers & Profiles, open the App ID `app.immersiacamera.FilmJournal` and enable **Sign in with Apple** (as a primary App ID), **Push Notifications**, **Declared Age Range** and **Associated Domains**.
   The app's v2 entitlements are in `App/Immersia/Config/ImmersiaV2.entitlements`.
2. Under Keys, create one key with **Apple Push Notifications service (APNs)** enabled and download its `.p8` file once.
   It produces `APNS_KEY_ID` (the key's id), `APNS_PRIVATE_KEY` (the `.p8` file's text) and, from the membership page, `APNS_TEAM_ID`.
   `APNS_TOPIC` is the bundle identifier, `app.immersiacamera.FilmJournal`.
   Keep the `.p8` file out of the repository and every shared folder.
3. Create a second key with **DeviceCheck** enabled, for recognizing a blocked person's iPhone (V2-FR-58, [ADR 0040](../2026-09-29-film-camera-experience-v1/adr/0040-a-block-covers-the-iphone-its-person-used.md)), and download its `.p8` file once.
   It produces `DEVICECHECK_KEY_ID` and `DEVICECHECK_PRIVATE_KEY`; `DEVICECHECK_TEAM_ID` is the same team id.
   DeviceCheck needs no capability on either App ID.
   Apple keeps two yes-or-no marks for each iPhone and developer team, which every app of the team shares; Immersia uses the first, `bit0`, and leaves the second as it finds it, so no other app of the team may use the first.
4. Associated Domains carry a Group Film's link, `https://<join host>/j/<code>`, into the full app (V2-FR-15, V2-FR-19).
   The entitlement claims `applinks:<join host>` from the build setting `IMMERSIA_JOIN_HOST` (step 7), and the join host serves Apple's association file (step 4, item 6).

## 1a. Apple Developer: the App Clip and the App Group (Stage 3)

The mini-app is an App Clip of the full app (V2-FR-19).
It needs identifiers of its own, which only the account's owner can create; nothing in the repository creates them.

1. Register an **App Group**, such as `group.<the operator's reverse domain>.immersia`; it is `IMMERSIA_APP_GROUP`.
   The full app and the App Clip keep Group Films in its container, so a mini-app guest's place, Roll and pictures are there when the full app is installed.
2. Register the App Clip's App ID, `app.immersiacamera.FilmJournal.Clip`, as an App Clip of `app.immersiacamera.FilmJournal`, with **On Demand Install Capable** (Xcode's name for the App Clip capability), **Associated Domains** and **App Groups**, and add the App Group to it.
3. On the full app's App ID `app.immersiacamera.FilmJournal`, enable **App Groups** and add the same group.
4. The entitlements are in the repository: `App/Immersia/Config/ImmersiaClip.entitlements` for the App Clip (`appclips:<join host>`, the App Group, and its parent application), and `App/Immersia/Config/ImmersiaV2WithClip.entitlements` for the full app when the App Clip is inside it (Stage 1 and 2's entitlements, `appclips:<join host>` beside `applinks:<join host>`, the App Group, and the App Clip it is associated with).
   The association between the two is what lets the full app read the guest identity the App Clip kept in the Keychain ([Apple: sharing data between your App Clip and your full app](https://developer.apple.com/documentation/appclip/sharing-data-between-your-app-clip-and-your-full-app)).
5. The App Clip links no sign-in SDK, asks for no notifications and has no in-app purchase; its Info.plist asks only for the camera.
6. Build the **ImmersiaWithClip** scheme for the app with the App Clip inside it, which is what is archived for TestFlight and the App Store; the **Immersia** scheme stays the app alone, and the **ImmersiaClip** scheme runs the App Clip by itself from Xcode with a link in `_XCAppClipURL`.
7. Before the first submission, read the App Clip's size from Xcode's App Thinning Size Report on a signed export (manual scenario J10); `Scripts/verify-app-clip-size.sh` holds the unsigned figure under its budget in CI.

## 2. Convex: the project and its deployment

1. Create a Convex account and a project for Immersia (https://www.convex.dev).
2. Note the development deployment's address, `https://<name>.convex.cloud`, which the app needs as `IMMERSIA_CONVEX_URL`, and its site address, `https://<name>.convex.site`, which receives Clerk's webhook.
3. Create a deploy key for the deployment (Settings, Deploy Keys); it lets a Mac push the functions with `npx convex deploy` from `Backend/`.
   It is a secret: keep it in the Mac's environment as `CONVEX_DEPLOY_KEY`.
   The guided script needs none: it creates the deployment with `npx convex deployment create --type dev --default --select`, which records it in the git-ignored `Backend/.env.local`, and sets the environment and pushes with the captain's Convex login.
4. The functions are pushed in step 6, after the environment is set, because `auth.config.ts` reads `CLERK_JWT_ISSUER_DOMAIN` at push time.

## 3. Clerk: the application, its sign-in methods and the link to Convex

1. Create a Clerk account and an application for Immersia (https://clerk.com), on the free Hobby plan.
2. Under sign-in options, turn on **Email** with **Email verification code**, **Apple** and **Google**, and nothing else.
   Leave passwords off: the app signs in with codes only.
   Keep Clerk's automatic account linking on, so Apple and then Google with the same verified email reach the same Account (V2-FR-01).
3. Under Native applications, enable the Native API and register the iOS app with the Team ID and the bundle identifier `app.immersiacamera.FilmJournal`, then add `app.immersiacamera.FilmJournal://callback` to the allowlist for mobile SSO redirects, which Google's sign-in returns to ([Clerk's iOS quickstart](https://clerk.com/docs/ios/getting-started/quickstart)).
4. For Apple, follow [Clerk's Sign in with Apple guide for iOS](https://clerk.com/docs/ios/guides/configure/auth-strategies/sign-in-with-apple): the app sends Apple's identity token to Clerk, so the native flow needs the bundle identifier registered for Apple in Clerk.
5. For Google, Clerk's shared credentials work on a development instance, and a production instance needs its own ([Clerk's Google page](https://clerk.com/docs/guides/configure/auth-strategies/social-connections/google)).
   In Google Cloud, create an OAuth client of the type **Web application**, not iOS, because the app signs in through Clerk's own web page; give it the Authorized Redirect URI Clerk's Google connection shows, and put its client id and secret in that connection.
6. Under Sessions, leave the maximum session lifetime at the free plan's seven days ("Before you start", step 1); on Clerk Pro, this is where a longer native lifetime would be set.
7. Activate Clerk's **Convex integration** ([Convex's Clerk page](https://docs.convex.dev/auth/clerk)), which puts the `convex` audience on session tokens.
   It produces the issuer, the Frontend API URL such as `https://<instance>.clerk.accounts.dev`, which is `CLERK_JWT_ISSUER_DOMAIN`.
8. Copy the **publishable key** (`pk_test_...` or `pk_live_...`), which the app needs as `IMMERSIA_CLERK_PUBLISHABLE_KEY`, and the **secret key** (`sk_...`), which is `CLERK_SECRET_KEY`.
   The secret key lets the server delete Clerk users during Delete Account; keep it only in the Convex environment.
9. Under Webhooks, add the endpoint `https://<name>.convex.site/clerk/webhook`, subscribed to `user.deleted` alone, and copy its signing secret (`whsec_...`), which is `CLERK_WEBHOOK_SECRET`.
10. Write the privacy policy's and the App Store age rating's 16-or-over rule before App Review (V2-FR-03); Clerk itself does not ask for an age, and [its terms](https://clerk.com/legal/standard-terms) bar an end user under 16 without verifiable parental consent.

## 4. Cloudflare: the private R2 bucket

1. Create a Cloudflare account, enable R2, and create a bucket, `immersia-pictures` (https://developers.cloudflare.com/r2/).
2. Leave public access off: no `r2.dev` address and no custom domain for the bucket.
   Pictures are read only through addresses Convex signs after a reveal (section 9.4).
3. No CORS rule is needed: the iPhone app is not a browser.
4. Create an R2 API token with **Object Read & Write** on this bucket alone.
   It produces `R2_ACCESS_KEY_ID` and `R2_SECRET_ACCESS_KEY`; the account's S3 endpoint, `https://<account id>.r2.cloudflarestorage.com`, is `R2_ENDPOINT`.
   `R2_BUCKET` is `immersia-pictures` and `R2_REGION` is `auto`.
5. The join page and web album Worker are step 4a.
6. **The join host (Stage 2).** Choose the host a Group Film's link uses, a domain or subdomain the operator controls, such as `join.<the operator's domain>`; it is `IMMERSIA_JOIN_HOST`.
   Until the Worker of step 4a serves the join page there, the host serves only Apple's association file, at `https://<join host>/.well-known/apple-app-site-association`, as JSON over HTTPS with no redirect:

   ```json
   { "applinks": { "details": [ { "appIDs": ["<team id>.app.immersiacamera.FilmJournal"], "components": [ { "/": "/j/*" } ] } ] } }
   ```

   A Cloudflare Worker or Pages site on the operator's zone can serve it; Apple's CDN fetches it when the app is installed ([Apple: supporting associated domains](https://developer.apple.com/documentation/xcode/supporting-associated-domains)).
   Until step 4a, the link opened on a device without Immersia finds no page there; Stage 2's guests install the full app first.
   The guided script deploys step 4a's Worker at once, so it never makes this file by hand.

## 4a. Cloudflare: the join page and the web album (Stage 3)

The join host is served by one Worker, `Backend/worker` (V2-FR-15, V2-FR-18, V2-FR-47).
It shows what a link shows in a browser, the web album while the Host shares it, and Apple's association file, which it makes from its configuration and so replaces the hand-made file of step 4.
It holds no credential for the picture bucket: it asks the Convex deployment for every page and every picture, and Convex signs a one-minute read address for a picture only while its event is revealed and its web album is on.
The bucket of step 4 stays private, with no binding to the Worker.

1. Copy `Backend/worker/wrangler.example.jsonc` to `Backend/worker/wrangler.jsonc` (git ignores it) and fill it in: the join host as the route's custom domain, `CONVEX_SITE_URL` (the deployment's `https://<name>.convex.site` of step 2), `APPLE_TEAM_ID`, the two bundle identifiers, `SUPPORT_ADDRESS`, and `APP_STORE_ID` once the app has one (until then the page names no store and shows no App Clip card).
   While Immersia is a TestFlight beta, set `TESTFLIGHT_URL` to the beta's public link, `https://testflight.apple.com/join/<code>` (App Store Connect, TestFlight, an external group's Public Link).
   An App Clip card appears only for a version released on the App Store, so with `TESTFLIGHT_URL` set and `APP_STORE_ID` empty the page tells a guest on an iPhone to install TestFlight and the beta, and links the beta.
   With `APP_STORE_ID` set the page ignores `TESTFLIGHT_URL`; with neither it reads as with `APP_STORE_ID` empty, naming no way to get the app.
   The Worker leaves out a value that is not such a link.
2. Generate the secret the Worker and the deployment share, set it on the deployment in step 5 as `WEB_GATEWAY_SECRET`, and give the same value to the Worker: `npx wrangler secret put WEB_GATEWAY_SECRET` from `Backend/worker`.
   Without it on both sides the Worker shows no event and no picture.
3. `ALBUM_PART_PICTURES` is how many pictures one part of the album's download holds.
   The Worker makes two requests of its own for each picture, so keep it under half of the plan's limit on subrequests: 20 on the free plan, up to 400 on a paid one.
4. The rate limit (`ratelimits` in the file) allows 60 link openings a minute from one address, which is where a Join Code could be guessed at (V2-FR-15, risk RK-V2-10); check its binding's current form against [Cloudflare's rate limiting binding page](https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/).
5. Deploy from `Backend/worker` with `npx wrangler deploy`, logged in to the operator's Cloudflare account; `wrangler` is not a dependency of the repository.
6. Check `https://<join host>/.well-known/apple-app-site-association`: JSON, no redirect, naming `<team id>.app.immersiacamera.FilmJournal` under `applinks` and `<team id>.app.immersiacamera.FilmJournal.Clip` under `appclips`.
   Apple asks that the server allow the `AASA-Bot` and `CFNetwork` user agents; do not put a bot challenge on this path.
7. The page carries no preview image, because a link previews with the event's title only (V2-FR-15).
   Apple's page on [invocations from Messages](https://developer.apple.com/documentation/appclip/supporting-invocations-from-your-website-and-the-messages-app) asks for one before a link in Messages opens the App Clip directly; without it the link opens the join page, where the App Clip card shows.
   Adding a preview image would be the captain's choice, not a setting.

## 5. The Convex deployment's environment

From `Backend/`, with `CONVEX_DEPLOY_KEY` set, set every value from steps 1, 3 and 4:

```sh
npx convex env set CLERK_JWT_ISSUER_DOMAIN https://<instance>.clerk.accounts.dev
npx convex env set CLERK_SECRET_KEY <sk_...>
npx convex env set CLERK_WEBHOOK_SECRET <whsec_...>
npx convex env set R2_ENDPOINT https://<account id>.r2.cloudflarestorage.com
npx convex env set R2_BUCKET immersia-pictures
npx convex env set R2_ACCESS_KEY_ID <access key id>
npx convex env set R2_SECRET_ACCESS_KEY <secret access key>
npx convex env set R2_REGION auto
npx convex env set APNS_KEY_ID <key id>
npx convex env set APNS_TEAM_ID <team id>
npx convex env set APNS_TOPIC app.immersiacamera.FilmJournal
npx convex env set -- APNS_PRIVATE_KEY "$(cat <path to the .p8 file>)"
```

Blocking also by the iPhone needs the DeviceCheck key of step 1, which the guided script does not set:

```sh
npx convex env set DEVICECHECK_KEY_ID <key id>
npx convex env set DEVICECHECK_TEAM_ID <team id>
npx convex env set -- DEVICECHECK_PRIVATE_KEY "$(cat <path to the DeviceCheck key's .p8 file>)"
```

Until all three are set, a block holds on the person alone: someone blocked gets in again with a new guest identity or a new Account, and the deployment's log says "DeviceCheck is not configured" each time an iPhone asks.
Apple keeps an iPhone's marks at two DeviceCheck services apart, and the app says which one knows its tokens: the development one for a Debug build, the production one for a Release build, which TestFlight and the App Store get.
So a block on the development services marks no iPhone for the public ones (step 11), and the other way round.

Stage 2 adds the Join Code secret and, only to change it, everyone's free amount; the support relay's two values are set in step 5a:

```sh
npx convex env set JOIN_CODE_SECRET "$(openssl rand -base64 48)"
# Optional: everyone's once-ever free Rolls, only to change the server's default of 5.
npx convex env set FREE_ROLLS_EVERYONE <everyone's free Rolls>
```

Stage 3 adds the secret the join page's Worker proves itself with (step 4a); without it the deployment answers the Worker nothing:

```sh
npx convex env set WEB_GATEWAY_SECRET "$(openssl rand -base64 48)"
```

Stage 4 adds what the server needs to sell Rolls and confirm the subscription (step 10).
Set `ROLL_PACKS` last, once the deployment runs functions that hold the limit on test purchases (step 6):

```sh
npx convex env set APPLE_BUNDLE_ID app.immersiacamera.FilmJournal
npx convex env set APPLE_APP_APPLE_ID <the app's Apple ID, digits only>
npx convex env set APPLE_ENVIRONMENTS Sandbox              # every deployment while the public sale is held
npx convex env set APP_STORE_KEY_ID <the In-App Purchase key's id>
npx convex env set APP_STORE_ISSUER_ID <the issuer id>
npx convex env set -- APP_STORE_PRIVATE_KEY "$(cat <path to the In-App Purchase key's .p8 file>)"
npx convex env set TEST_PURCHASE_ROLL_LIMIT 200            # optional: only to change the server's default of 200
npx convex env set SUBSCRIPTION_PRODUCT_IDS "<monthly product id>,<yearly product id>"   # later: the v1 subscription (DEC-02)
npx convex env set FREE_ROLLS_SUBSCRIBER <a subscriber's free Rolls>                     # later: DEC-02
npx convex env set ROLL_PACKS "app.immersiacamera.FilmJournal.rolls.10:10,app.immersiacamera.FilmJournal.rolls.25:25,app.immersiacamera.FilmJournal.rolls.50:50,app.immersiacamera.FilmJournal.rolls.100:100"
```

Until all of `APPLE_BUNDLE_ID`, `APPLE_ENVIRONMENTS`, the three `APP_STORE_*` values and `ROLL_PACKS` are set and well formed, the server sells nothing; until `SUBSCRIPTION_PRODUCT_IDS` and a `FREE_ROLLS_SUBSCRIBER` of 1 or more are set too, it links no subscription, so no subscriber's once-ever free Rolls are spent on a deployment that cannot give them.
`APPLE_APP_APPLE_ID` is needed before `APPLE_ENVIRONMENTS` names Production: a production notification must carry it.
`FREE_ROLLS_EVERYONE` stays unset: the server's default is the five free Rolls the captain chose.
**Warning:** while a deployment accepts Sandbox, every TestFlight tester gets real Rolls without paying, and anyone with a public TestFlight link can become a tester.
`TEST_PURCHASE_ROLL_LIMIT` is what bounds that, at 200 Rolls for each Account where it is unset, so the functions that hold it must be live before `ROLL_PACKS` is set.
A test purchase past the limit adds no Rolls, and a refunded one makes room for its Rolls again.
A value that is not a whole number sells nothing.
`APPLE_ROOT_CA_PEM` and `APP_STORE_API_ORIGIN` stay unset: only the tests set them, to a certificate chain and an App Store Server API stand-in of their own; the server pins Apple Root CA - G3 itself (`convex/lib/appleSigned.ts`).
A pack's Rolls are fixed in each purchase's record when the server first sees it, so changing `ROLL_PACKS` later never changes what an earlier purchase credited or what its refund removes; a product taken out of `ROLL_PACKS` is no longer sold, and a purchase of it that the server has not yet seen waits, unfinished on the iPhone, until the product is named again.

The guided script generates `JOIN_CODE_SECRET` only while the deployment has none, and `WEB_GATEWAY_SECRET` afresh on the deployment and the Worker together; for the support relay it takes the signing secret the relay already keeps, rather than making one the relay would then need to be given.

`JOIN_CODE_SECRET` derives every event's Join Code (`convex/lib/joinCode.ts`); the database keeps only each code's verifier.
**Never change it once events exist**: every printed code and link would stop working.

`CLERK_API_URL`, `APNS_ORIGIN`, `APNS_CA_PEM`, `DEVICECHECK_ORIGIN`, `APPLE_ROOT_CA_PEM` and `APP_STORE_API_ORIGIN` stay unset: only the tests set them, to point at stand-ins.

## 5a. The support relay for reports (OQ-12)

A report reaches the Host in the app and Immersia's support address (V2-FR-54); the captain's answer to OQ-12 (2026-11-23) is that Immersia's operator answers support within 48 hours.
Convex posts each report, as JSON, to `SUPPORT_REPORT_WEBHOOK_URL`, signed with `SUPPORT_REPORT_WEBHOOK_SECRET` in the header `x-immersia-signature: sha256=<hex HMAC-SHA256 of the body>`, and retries until the relay answers 2xx.
`Backend/relay` is that relay, a Cloudflare Worker that checks the signature and emails the support inbox through Email Routing's send binding:

1. In Cloudflare, on the support address's domain, turn on Email Routing, add the support inbox as a **destination address** and open the link Cloudflare emails to it, then add a rule that forwards the support address to it.
   Sending to a verified destination address is free on every plan, and the free plan sends to no other ([Cloudflare: pricing](https://developers.cloudflare.com/email-service/platform/pricing/)).
2. Copy `Backend/relay/wrangler.example.jsonc` to `Backend/relay/wrangler.jsonc` (git ignores it) and fill in the relay's host, `REPORT_FROM` (any address on that domain) and the inbox itself in both places, not the support address that forwards to it.
3. From `Backend/relay`, run `npx wrangler deploy`, then give the same new secret to the Worker and the deployment without showing it:

   ```sh
   secret=$(openssl rand -hex 32)
   printf %s "$secret" | npx wrangler secret put SUPPORT_REPORT_WEBHOOK_SECRET
   (cd .. && printf %s "$secret" | npx convex env set SUPPORT_REPORT_WEBHOOK_SECRET)
   unset secret
   ```
4. Set `SUPPORT_REPORT_WEBHOOK_URL` on the deployment to the relay's https address.
   Reports made before then are delivered at their next try, within six hours.
The body carries `type` (`picture.reported`), `reportId`, `eventId`, `eventTitle`, `hostLeft`, `pictureId`, `pictureState`, `reason`, `reportedAt` (milliseconds) and `reporter` (an opaque membership id, never a name).
The support address itself goes only into the relay and the app's `IMMERSIA_SUPPORT_ADDRESS` (step 7), never into the repository.
Hosting works without the relay: until it is set, each report waits on the server, `support:openReports` lists it, and the guided script asks for the relay again on each run.
Support answers from these commands, with the deployment's key:

```sh
npx convex run support:openReports           # open reports, oldest first, with "overdue" past 48 hours
npx convex run support:removePictureForSupport '{"pictureId": "<id>"}'
npx convex run support:keepPicture '{"pictureId": "<id>"}'
```

Support also blocks a person from every Group Film (V2-FR-58), for abuse that removing a picture does not end.
Name them by one of these, and keep the `reference` the answer gives.
Each acts on the development server; for the public one, which the App Store release runs on, write `npx convex run --prod` in place of `npx convex run`:

```sh
npx convex run support:block '{"pictureId": "<id>"}'         # whoever took the picture, from support:openReports
npx convex run support:block '{"membershipId": "<id>"}'      # a guest or Host, by their place in an event
npx convex run support:block '{"hostOfEventId": "<id>"}'     # the Host of an event, from support:openReports
npx convex run support:block '{"clerkUserId": "user_..."}'   # an Account, by its id in Clerk's dashboard
npx convex run support:blocks                                # everyone blocked now, with their names
npx convex run support:unblock '{"reference": "K7MW-4QXD"}'  # the undo
```

- `{"blocked": false}` means there is nobody to block: no such picture, place, event or Account, or the person already deleted theirs.
- A blocked person cannot host, join, take or send pictures, or open an album in the app, and the app shows them the reference to quote when they write to support.
- A block removes nothing.
  Remove a reported picture with `support:removePictureForSupport` as well; events the person hosts run on for their guests.
- The block holds when the person deletes their Account or guest identity.
  A blocked Account's Clerk user is then kept, so that the same sign-in cannot start again, and `support:unblock` then finishes the deletion.
- The block covers the iPhone the person used, with the DeviceCheck key of step 5.
  Apple marks that iPhone the next time the app on it opens a Group Film, its link or its hosting screens; until then the block is on the person alone.
  After that, anyone who joins or makes an Account on that iPhone is blocked too, under the same reference.
  `support:blocks` lists each of them with `"byPhone": true`.
- `support:unblock` lifts the block for everyone under its reference.
  The iPhone's own mark goes the next time the app on it opens a Group Film, since Apple takes a mark off only at a request from that iPhone.
- An iPhone that was erased, or sold, keeps its mark but no longer holds the reference, so its next owner is blocked under a new one.
  They see that number in the app and quote it to support; `support:unblock` with it clears them and the iPhone, and leaves the first person blocked.
- Support cannot mark an iPhone that never comes back, and a blocked person with another iPhone and another sign-in is a new person.

**Closing an Account** is blocking the person who has it:

1. Find the Account.
   From a report, take `eventId` (for the Host) or `pictureId` (for whoever took the picture) from `support:openReports`.
   From an email address, search for it under Users in Clerk's dashboard and copy the user id, which begins with `user_`.
2. Run `support:block` with `hostOfEventId`, `pictureId` or `clerkUserId`, and check that the answer says `"kind": "account"` and names the person you meant.
   If it names someone else, run `support:unblock` with the `reference` it gave.
   `"kind": "guest"` means the person never signed in, so there is no Account to close, and the block is on their guest identity.
3. Remove each reported picture that breaks the terms with `support:removePictureForSupport`.
4. Keep the `reference` with the report.
   The person sees the same number in the app, and quotes it if they write to support.
5. To open the Account again, run `support:unblock` with that `reference`.
   Its events, pictures and Rolls are as they were.

**Never close an Account by deleting the person in Clerk's dashboard.**
That removes their Account, their Rolls and every picture they took, cannot be undone, and ends a block too: signing in again makes a new Clerk user with a new, open Account.

## 6. Push the functions

```sh
npm ci --prefix Backend
(cd Backend && npx convex deploy)
```

The push checks the schema and type-checks the functions.
The guided script pushes to the deployment `Backend/.env.local` selects with `npx convex dev --once --typecheck enable --codegen disable`, which leaves the committed `convex/_generated` as it is; `npx convex deploy` without a deploy key targets the project's production deployment instead, which is the public server of step 11.

## 7. The app's configuration on the Mac that builds for the iPhones

1. Debug builds read `App/Immersia/Config/Server.local.xcconfig`, and Release builds, which TestFlight and the App Store get, read `Server.public.xcconfig` beside it (step 11); neither configuration reads the other's file.
   Copy `App/Immersia/Config/Server.local.xcconfig.example` to `App/Immersia/Config/Server.local.xcconfig` (git ignores it) and fill in `IMMERSIA_CONVEX_URL` from step 2 (written `https:/$()/<name>.convex.cloud`, since xcconfig reads `//` as a comment), `IMMERSIA_CLERK_PUBLISHABLE_KEY` from step 3, `IMMERSIA_JOIN_HOST` from step 4, `IMMERSIA_SUPPORT_ADDRESS` (the operator's support address), and `IMMERSIA_V2_ENTITLEMENTS = Config/ImmersiaV2.entitlements`.
2. For the mini-app (Stage 3), add `IMMERSIA_APP_GROUP` from step 1a, `IMMERSIA_CLIP_ENTITLEMENTS = Config/ImmersiaClip.entitlements` and `IMMERSIA_V2_WITH_CLIP_ENTITLEMENTS = Config/ImmersiaV2WithClip.entitlements`, and build the **ImmersiaWithClip** scheme.
   The App Clip reads the server's address, the join host, the support address and the App Group from the same file; it needs no Clerk key.
3. Build the Debug configuration from Xcode to each iPhone.
   With the file present, Start a Film offers **Host a Group Film**, Settings shows the Account section once signed in, and Settings > Debug testing shows **Server checks**.
   Without it, the app is exactly the v1 app.

## 8. The proof fixtures and the server's counts

Stage 1's proofs of the upload path and the push use internal fixtures that only the deployment's key can call; Stage 2's events are made in the app itself:

```sh
cd Backend
npx convex run proofs:createProofEvent '{"clerkUserId": "<the Host's Clerk user id>"}'
npx convex run proofs:accountIdForClerkUser '{"clerkUserId": "<the Host's Clerk user id>"}'
npx convex run proofs:revealProofEvent '{"eventId": "<the event id>"}'
npx convex run push:sendTestAlert '{"accountId": "<the account id>"}'
```

The Clerk user id is in Clerk's dashboard under Users once the Host has signed up.
Section V of `Evidence/NativeApp/manual-validation.md` says when to run each.

Stage 2's proofs read the server's own counts (PRD section 13), which name nobody:

```sh
npx convex run measures:eventMeasures '{"eventId": "<the event id>"}'   # reveal lateness (M-3), pictures and bytes (M-1, OC-2)
npx convex run measures:lateReveals '{"since": <milliseconds>}'
```

Section S of `Evidence/NativeApp/manual-validation.md` says when.

## 9. App Store Connect: the App Clip experience (Stage 3)

An App Clip opens from a link or a QR code only once a version of the app that holds it has passed App Review; until then, test iPhones open it through a local experience (manual plan, section J).

1. Upload a build of the **ImmersiaWithClip** scheme; App Store Connect then shows the App Clip under the version.
2. Fill in the **default App Clip experience**: the card's title, subtitle, header image and call to action (Open).
3. Add one **advanced App Clip experience** with the invocation URL `https://<join host>/j/`.
   Apple matches invocation URLs by prefix, so this one experience covers every event's link, `https://<join host>/j/<code>`, and passes the whole link to the App Clip.
   The demo link cannot be used: it carries no parameters, so it could not say which event was scanned (the OC-1 record).
4. Read the domain's status in the build's App Clip section, which shows whether Apple could validate the association file of step 4a.
5. Set `APP_STORE_ID` in the Worker's configuration and deploy it again, so the join page shows the App Clip card and the App Store link in place of the TestFlight beta's.
6. In the review notes, say that the App Clip joins a photo event by its link with a name only, that everything it does the full app does, and that it has no purchase, no sign-in and no advertising (guideline 2.5.16).
7. App Clips are not offered to an Apple Account of a child under 13 or with Ask to Buy on; those guests install the full app, which the join page tells them.

## 10. App Store Connect: the Roll packs, the In-App Purchase key and the server notifications (Stage 4)

Rolls are consumable in-app purchases bought in the full app into the Host's balance on the server (V2-FR-60, V2-FR-61).
The app holds no product, size, price or free amount: it asks the server what is on sale (`purchases:catalog`) and the App Store for each pack's price (V2-FR-64).
**Everything here is for the beta until the public sale opens; "At the public sale" below says what changes then.**

1. **The Roll packs.** Under the app's In-App Purchases, create one **Consumable** for each of the four packs, with a reference name, its price, and a display name and description that say how many Rolls it adds (for example "10 Rolls", one Roll for each guest):

   | Product identifier | Rolls | Price in the United States |
   | --- | --- | --- |
   | `app.immersiacamera.FilmJournal.rolls.10` | 10 | $3.99 |
   | `app.immersiacamera.FilmJournal.rolls.25` | 25 | $8.99 |
   | `app.immersiacamera.FilmJournal.rolls.50` | 50 | $16.99 |
   | `app.immersiacamera.FilmJournal.rolls.100` | 100 | $29.99 |

   Check a product identifier before pressing Create: Apple never lets one be used again, even after its product is deleted.
   A display name holds at most 35 characters and a description at most 55.
   $16.99 is not in the price list App Store Connect opens with; it is under See Additional Prices.
   Make them available in every country during the beta, so that no tester is shut out, and **do not submit them for review**: a finished pack stays under Drafts as "Prepare for Submission".
   Add the review screenshot App Store Connect asks for, from the Rolls sheet of a Debug build whose synthetic packs (`DebugRollStore`) are set to these four for the picture alone.
   Set the same identifiers and Roll counts on the deployment as `ROLL_PACKS` (step 5); the server sells only what both name, and a pack's display name must agree with its count there.
2. **The subscriber's free Rolls, later.** Once DEC-02 decides them, set `FREE_ROLLS_SUBSCRIBER`, and `SUBSCRIPTION_PRODUCT_IDS` to the v1 subscription's monthly and yearly product identifiers.
   The app sends the subscription only where its own build knows those identifiers, as v1's subscription screens do (`SubscriptionController.bundleConfiguration`, the Info.plist keys `ImmersiaMonthlyProductID` and `ImmersiaYearlyProductID`), so a build without them sends nothing.
   The server confirms the subscription with Apple's App Store Server API before it credits anything, and a subscription's free Rolls go to one Account, once ever; moving them to another Account is support's (V2-FR-63): after checking with the person, support moves the row of `subscriptionLinks` from the dashboard, which no app or public function can do.
3. **The In-App Purchase key.** Under Users and Access, Integrations, In-App Purchase, generate a key and download its `.p8` file once.
   It produces `APP_STORE_KEY_ID`, `APP_STORE_PRIVATE_KEY` (the file's text) and, from the same page, `APP_STORE_ISSUER_ID`.
   The server signs a five-minute token with it for each question it asks Apple: Get Transaction Info before crediting a purchase, and Get All Subscription Statuses before giving a subscriber's free Rolls.
   Keep the `.p8` file out of the repository and every shared folder.
4. **The app's Apple ID.** Under App Information, copy the Apple ID (digits only); it is `APPLE_APP_APPLE_ID`.
5. **App Store Server Notifications.** Under App Information, App Store Server Notifications, set the URLs (where App Store Connect still asks for a version, choose **Version 2**, the only one the server reads; on 2026-12-30 it no longer asked):
   - Production Server URL: `https://<the production deployment>.convex.site/apple/notifications`
   - Sandbox Server URL: `https://<the development deployment>.convex.site/apple/notifications` while Stage 4 is proved there, or the production deployment's while the beta or App Review buys against it
   Apple posts a signed payload there for each Roll purchase (`ONE_TIME_CHARGE`, which credits an Ask to Buy approved later or a purchase whose app never reported it), each refund (`REFUND`) and each reversal (`REFUND_REVERSED`) (V2-FR-65); the server applies only what Apple signed, and answers anything else with an error, which changes nothing.
   Once the URL and the step 5 values are set, ask the App Store Server API for a test notification (`POST /inApps/v1/notifications/test` on the sandbox host, signed with the In-App Purchase key), then read its status with the token it returns: `SUCCESS` means the server verified Apple's signature and answered 200.
   The deployment's logs show the call to `/apple/notifications`, but not its answer.
   Before the values are set, the address answers 503.
6. **Sandbox testers.** Under Users and Access, Sandbox, create the sandbox Apple Accounts section K of the manual plan needs.
   A purchase in the sandbox credits real Rolls on whichever deployment accepts `Sandbox`, up to the limit on test purchases for each Account; that is what lets TestFlight and App Review buy, at no charge to them.
7. **App Review notes**, with the build: Group Films need an Account only to host; Rolls are consumables held on the server against the Account and restored by signing in, not by StoreKit's restore (guideline 3.1.1), and they never expire; every Account gets a small number of free Rolls once, and an Account linked to the v1 subscription a larger number once, after the server confirms the subscription with Apple; hosting needs no subscription; the App Clip sells nothing (guideline 2.5.16); Delete Account is in Settings, two taps from the Journal (guideline 5.1.1(v)); and the user-generated content answers of PRD section 11.4.
   Give App Review a sandbox account and the steps to reach the Rolls sheet (Settings, Rolls) and to buy a pack.

### At the public sale

The captain confirmed the prices on 2026-12-31.
Each step here still needs their own yes, and none is done.

1. Set `APPLE_APP_APPLE_ID` on the production deployment, then `APPLE_ENVIRONMENTS` to `Production,Sandbox`: App Review and TestFlight still buy in the sandbox, and the limit on test purchases still holds for them.
   Leave the beta's development deployment on `Sandbox` alone: a deployment that also accepts `Production` offers every pack to an Account at its limit on test purchases, and such a purchase then adds no Rolls.
2. Cut the four products' availability to the United States, the first country they are sold in.
   This also stops testers elsewhere from buying.
3. Submit the four products for review with a new version of the app and its review notes (item 7), in one submission: Apple reviews an app's first consumables [only with a new app version](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-in-app-purchase).
   That build must know the production deployment, not the beta's, or its buyers' purchases are refused.

## 11. The public services (the App Store release)

The App Store release runs on services of its own, so nothing the beta does can reach it and nothing the beta holds moves to it by itself.
They repeat steps 2 to 5a in this order, because the server refuses to push without Clerk's issuer and Clerk's webhook needs the server's address.
The bucket, the join host, the relay, the push key and every generated secret are new; never reuse one of the beta's.

1. **Convex.** The public server is the project's production deployment.
   `npx convex deploy --dry-run` from `Backend` names it where the project has one; where it has none, make it with `npx convex deployment create production --type prod --default`.
   Every later command names it with `--prod`, because `Backend/.env.local` goes on selecting the development one.
   On a checkout with no `Backend/.env.local`, name it with `--deployment <the production deployment's name>` instead.
2. **Clerk.** On the application of step 3, create a **production instance** on a domain the operator owns ([Clerk: deploying to production](https://clerk.com/docs/guides/development/deployment/production)).
   It needs DNS records that Clerk lists; in Cloudflare, set each to **DNS only**, or let Clerk's Domains page add them once through Cloudflare.
   Then press **Verify records** on that page: until Clerk has verified them its own addresses answer with Cloudflare's error 1014.
   Cloning the development instance copies the email code, both connections, the Native applications registration and its redirects, whatever Clerk's guide says it leaves out; check each, and take away a redirect of an earlier bundle identifier.
   Do these on the production instance itself, since they are not copied or come out wrong:
   - Turn off **Add password to account** under Password, which the production instance had on (step 3, item 2).
   - Turn on the Convex integration (item 7).
   - Give the Google connection its own client id and secret (item 5); until then Clerk shows it as set up, and it does not work.
   - Add the webhook to the production deployment's site address (item 9).

   Clerk shows Apple as **Setup required**; leave it, because those fields are for Apple's web sign-in, and the app's native one needs only the registration of item 3.
   For Google, make a Google Cloud project for Immersia alone, since a project has one consent screen, and give its client the one redirect URI `https://clerk.<the domain>/v1/oauth_callback`.
   Google shows the client's secret only once, as the client is made.
   The consent screen shows people its **User support email**, and Google offers there only the address of the signed-in Google account or of a Google Group it manages.
   So that no person's address shows, give a Google account of Immersia's own the role **Editor** on the project, sign in as it and choose its address under **Branding**.
   Google Cloud refuses that account until its 2-step verification is on, and adding an authenticator app does not turn it on by itself.
   The screen must be **In production**, or only its listed test users can sign in; publish it only once the privacy policy is online and covers the name, email address and profile picture Google gives, with its address and the home page's under **Branding**.
   For the screen to show the name Immersia, Google verifies the brand: keep the `google-site-verification` TXT record on the domain, since Google checks it again, and expect the brand check again after any change of the app name, the logo or the page addresses at Google.
3. **Cloudflare.** Create the bucket `immersia-pictures-public` and a token for it alone (step 4).
   Copy `Backend/worker/wrangler.example.jsonc` to `Backend/worker/wrangler.public.jsonc` (git ignores it) with another `name`, the public join host, another rate limit `namespace_id`, the production deployment's site address and no `TESTFLIGHT_URL`, and deploy it with `npx wrangler deploy --config wrangler.public.jsonc`; pass the same `--config` to `wrangler secret put`.
   The public join host cannot be the beta's: a host serves one Worker, a Worker asks one deployment, and the beta's printed links must keep opening beta events.
   The custom domain makes its own DNS record; add none by hand.
   Deploy the support relay (step 5a), whose inbox must first be a verified destination address, with a routing rule from the support address to it.
4. **The environment and the push.** Set every value of step 5 with `--prod`, Clerk's issuer first (`https://clerk.<the domain>`), then push with `npx convex deploy`, and set `ROLL_PACKS` after the push.
   Give a secret on standard input, never as an argument: `npx convex env set NAME --prod` reads the value there.
   Leave `APPLE_ENVIRONMENTS` at `Sandbox` until "At the public sale" in step 10.
   Make its push key with the environment **Production** and the restriction **Topic Specific**, for `app.immersiacamera.FilmJournal` alone: TestFlight and App Store builds use production, and such a key cannot reach another app.
   A build Xcode runs on an iPhone registers for the sandbox, so the public server cannot notify it.
   Make its DeviceCheck key too (step 1, item 3): without it a block on the public server does not cover the iPhone.
5. **The app.** Copy `App/Immersia/Config/Server.local.xcconfig.example` to `App/Immersia/Config/Server.public.xcconfig` (git ignores it) and fill it in with the public services' values.
   Release builds read it and no other; `App/Immersia/Config/check-server-settings.sh` stops a Release build that names a development Clerk key or the beta's server or join host, and a signed archive that lacks a value.

**What the beta's people have stays on the beta's services.**
Accounts, events, pictures and Rolls are rows and files of the development services, and a Clerk user of one instance is unknown to another.
The public release starts fresh: nothing is copied, and a Host of the beta makes a new Account.
On an iPhone that had the beta, the release keeps its Group Films and its sign-in in places of their own (`ServerServices` in `Packages/ImmersiaServer`), so the beta's events leave the Journal without being deleted, and a Debug build shows them again.
Personal Films are on the iPhone alone and stay in the Journal.

### Bringing the public server up to date

Nothing pushes to the public server by itself: a merged change reaches it only when someone runs these steps.
Run them from an up-to-date `main` before building the app, so the server never lacks a function the app calls.

1. Read what would change, and check that the answer names the production deployment:

   ```sh
   npm ci --prefix Backend
   cd Backend
   npx convex deploy --dry-run --yes --typecheck enable --codegen disable
   ```

   `convex deploy` always goes to the production deployment of the project that `Backend/.env.local` names.
   On a checkout without that file, make one holding `CONVEX_DEPLOYMENT=dev:<the development deployment's name>`, and take it away again before `npm run test:local-backend`.
2. Push: the same command without `--dry-run`.
   It checks the types and the schema first, and changes nothing when either fails.
   Functions and indexes are replaced together; the environment and the data stay as they are.
3. Where the change needs a new value in the environment, its own step in this guide says so; set it with `--prod`, before the push when the functions need it to load.
4. Where `Backend/worker`, `Backend/relay` or `Backend/review-codes` changed, deploy that Worker again from its folder, with `npx wrangler deploy --config wrangler.public.jsonc` or `npx wrangler deploy`.
   Their secrets stay.
5. Check it: `npx convex run --prod measures:lateReveals '{"since": 0}'` answers a list, and the join host serves `/.well-known/apple-app-site-association`.

### The sign-in for App Review

App Review needs an Account that works, with something in it to look at, and Immersia signs in with emailed codes alone.
So two made-up Accounts stay on the public server, on addresses of the operator's own domain: the reviewer's, and the Host's of the events it is a guest in.
The Worker of `Backend/review-codes` takes those addresses' mail and shows the newest code of one on a page at a secret address.

1. Copy `Backend/review-codes/wrangler.example.jsonc` to `wrangler.jsonc` beside it (git ignores it), with a host of its own and the domain Clerk sends from, and deploy it from that folder with `npx wrangler deploy`.
2. Give it a random secret on standard input: `npx wrangler secret put REVIEW_PAGE_SECRET`.
   Whoever has it can sign in as the two Accounts, so it goes nowhere but the review notes' sign-in fields and the place the operator keeps secrets.
   The operator keeps each Account's sign-in as one line of text, the email address first and the code page's whole address last, with ` - its code shows at ` (a plain hyphen, one space on each side) between them:

   ```text
   Address: <email address> - its code shows at https://<its host>/<the secret>/<the part of the address before the @>
   ```

   There is no password and no name in front, and nothing stands after the page's address, so the line can go into the review notes as it is.
   To take it apart, the email address is the text between `Address: ` and the next space, and the page's address is the text from `https://` to the end.
3. In Cloudflare's Email Routing, route each of the two addresses to that Worker.
   Wait a minute or two before the first code: a code sent before the rule works bounces, and Clerk's mail service then sends nothing more to that address.
4. Make both Accounts by signing up in the app with a code from `https://<its host>/<the secret>/<the part of the address before the @>`.
5. As the Host, make an event named "Review album"; join it as the reviewer, add pictures with nobody in them from both, and reveal it:

   ```sh
   npx convex run --prod proofs:revealProofEvent '{"eventId": "<the event id>"}'
   ```

   Its album is deleted 12 months after the reveal, so make another before a review later than that.
6. To end all of it, delete both Accounts in the app, then the Worker and the two routing rules.

### The open event for App Review

App Review needs a link to an event it can still join.
An event stays open for 7 days at most, so make one just before the build is submitted, and another if review runs longer.
Its Host is the made-up Account that hosts the revealed "Review album", never the reviewer's own, because a Host sees no Report button in their own event.
From `Backend`, with that Account's Clerk user id from the production instance's dashboard:

1. Make the event; it opens at once, ends 7 days later, holds 10 Rolls and spends none of anyone's.
   The answer holds its `eventId`.

   ```sh
   npx convex run --prod proofs:createProofEvent '{"clerkUserId": "<the Host's Clerk user id>", "title": "Review party"}'
   ```

2. Read its Join Code as that Host; the answer's `joinCode` is the code and `endsAt` the time it stops taking guests, in milliseconds.

   ```sh
   npx convex run --prod hosting:view '{"eventId": "<the event id>"}' \
     --identity '{"subject": "<the Host's Clerk user id>", "issuer": "https://clerk.<the domain>", "tokenIdentifier": "https://clerk.<the domain>|<the Host's Clerk user id>"}'
   ```

3. The link is `https://<the public join host>/j/<the join code>`.
   Open it in a browser with no app: it must show the event's name and offer to join.
4. Put the link in the review notes, in place of an earlier one.
   A replaced event ends by itself; leave it, since a reviewer may already be in it.

## What each value is

| Value | Where it goes | Secret | Comes from |
| --- | --- | --- | --- |
| `IMMERSIA_CONVEX_URL` | `Server.local.xcconfig` and `Server.public.xcconfig` | No | Convex, step 2 |
| `IMMERSIA_CLERK_PUBLISHABLE_KEY` | `Server.local.xcconfig` and `Server.public.xcconfig` | No (public by design, still kept out of the repository) | Clerk, step 3 |
| `IMMERSIA_V2_ENTITLEMENTS` | `Server.local.xcconfig` and `Server.public.xcconfig` | No | `Config/ImmersiaV2.entitlements` |
| `IMMERSIA_JOIN_HOST` | `Server.local.xcconfig` and `Server.public.xcconfig` | No | The operator's domain, step 4 |
| `IMMERSIA_SUPPORT_ADDRESS` | `Server.local.xcconfig` and `Server.public.xcconfig` | No (published, still kept out of the repository) | The operator |
| `IMMERSIA_APP_GROUP` | `Server.local.xcconfig` and `Server.public.xcconfig` | No | Apple, step 1a |
| `IMMERSIA_CLIP_ENTITLEMENTS`, `IMMERSIA_V2_WITH_CLIP_ENTITLEMENTS` | `Server.local.xcconfig` and `Server.public.xcconfig` | No | `Config/ImmersiaClip.entitlements`, `Config/ImmersiaV2WithClip.entitlements` |
| `WEB_GATEWAY_SECRET` | Convex environment and the Worker's secret | Yes | Generated, steps 4a and 5 |
| `CONVEX_SITE_URL`, `APPLE_TEAM_ID`, `APP_BUNDLE_ID`, `APP_CLIP_BUNDLE_ID`, `APP_STORE_ID`, `TESTFLIGHT_URL`, `SUPPORT_ADDRESS`, `ALBUM_PART_PICTURES` | `Backend/worker/wrangler.jsonc` | No | Convex, Apple and the operator, step 4a |
| `JOIN_CODE_SECRET` | Convex environment | Yes | Generated, step 5 |
| `SUPPORT_REPORT_WEBHOOK_URL` | Convex environment | No | The relay, step 5a |
| `REPORT_FROM`, `REPORT_TO` | `Backend/relay/wrangler.jsonc` | No (never committed) | The operator, step 5a |
| `SUPPORT_REPORT_WEBHOOK_SECRET` | Convex environment and the relay's secret | Yes | Generated, step 5a |
| `CODE_SENDER_DOMAIN` | `Backend/review-codes/wrangler.jsonc` | No | Clerk's sending domain, step 11 |
| `REVIEW_PAGE_SECRET` | The review codes Worker's secret | Yes | Generated, step 11 |
| `FREE_ROLLS_EVERYONE` | Convex environment, only to change the default of 5 | No | ADR 0039 |
| `FREE_ROLLS_SUBSCRIBER` | Convex environment (needed for the subscriber's free Rolls) | No | The subscription's price decision (DEC-02) |
| `ROLL_PACKS` | Convex environment | No | ADR 0039 and the products of step 10 |
| `TEST_PURCHASE_ROLL_LIMIT` | Convex environment, only to change the default of 200 | No | ADR 0039 |
| `SUBSCRIPTION_PRODUCT_IDS` | Convex environment | No | The v1 subscription's products (DEC-02), step 10 |
| `APPLE_BUNDLE_ID`, `APPLE_APP_APPLE_ID`, `APPLE_ENVIRONMENTS` | Convex environment | No | App Store Connect, step 10 |
| `APP_STORE_KEY_ID`, `APP_STORE_ISSUER_ID` | Convex environment | No | App Store Connect's In-App Purchase key, step 10 |
| `APP_STORE_PRIVATE_KEY` | Convex environment | Yes | App Store Connect's In-App Purchase key, step 10 |
| `CONVEX_DEPLOY_KEY` | The Mac's environment | Yes | Convex, step 2 |
| `CLERK_JWT_ISSUER_DOMAIN` | Convex environment | No | Clerk, step 3 |
| `CLERK_SECRET_KEY` | Convex environment | Yes | Clerk, step 3 |
| `CLERK_WEBHOOK_SECRET` | Convex environment | Yes | Clerk, step 3 |
| `R2_ENDPOINT`, `R2_BUCKET`, `R2_REGION` | Convex environment | No | Cloudflare, step 4 |
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | Convex environment | Yes | Cloudflare, step 4 |
| `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_TOPIC` | Convex environment | No | Apple, step 1 |
| `APNS_PRIVATE_KEY` | Convex environment | Yes | Apple, step 1 |
| `DEVICECHECK_KEY_ID`, `DEVICECHECK_TEAM_ID` | Convex environment | No | Apple, step 1 |
| `DEVICECHECK_PRIVATE_KEY` | Convex environment | Yes | Apple, step 1 |

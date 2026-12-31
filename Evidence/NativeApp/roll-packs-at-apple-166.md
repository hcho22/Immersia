# Roll Packs at Apple 166

The four Roll Packs of ADR 0039 exist in App Store Connect, and since 2026-12-30 the development deployment that the TestFlight beta uses sells them in Apple's sandbox only.
A tester sees each pack's price in Apple's sheet and is charged nothing.
Nothing was submitted for review, no Production value is set, and the public sale stays held.

This record leaves out the deployment's address and the key's and issuer's ids on purpose.

## What was set

| Where | What | Value |
| --- | --- | --- |
| Convex, the beta's development deployment | Functions | `main` at `79b01e1c` |
| App Store Connect, In-App Purchases | Four consumables, "Prepare for Submission", all 175 countries or regions | The table below |
| App Store Connect, Integrations | An In-App Purchase key for the server | Kept in a secret store and on the deployment; the downloaded file is deleted |
| App Store Connect, App Information | Sandbox Server URL | The deployment's `/apple/notifications` |
| App Store Connect, App Information | Production Server URL | Not set |
| App Store Connect, TestFlight | Beta App Description and Review Notes | Five free Rolls, the four packs at no charge, and the 200-Roll limit, in place of three free Rolls and nothing on sale |
| Convex environment | `APPLE_BUNDLE_ID`, `APPLE_APP_APPLE_ID`, `APP_STORE_KEY_ID`, `APP_STORE_ISSUER_ID`, `APP_STORE_PRIVATE_KEY` | Set |
| Convex environment | `APPLE_ENVIRONMENTS` | `Sandbox` alone |
| Convex environment | `ROLL_PACKS` | The four packs, set last |
| Convex environment | `TEST_PURCHASE_ROLL_LIMIT`, `FREE_ROLLS_EVERYONE` | Unset: the server's defaults of 200 and 5 |
| Convex environment | `SUBSCRIPTION_PRODUCT_IDS`, `FREE_ROLLS_SUBSCRIBER` | Unset: DEC-02 is open |

| Product identifier | Display name | Description | US price |
| --- | --- | --- | --- |
| `app.immersiacamera.FilmJournal.rolls.10` | 10 Rolls | Places for 10 people in your Group Films | $3.99 |
| `app.immersiacamera.FilmJournal.rolls.25` | 25 Rolls | Places for 25 people in your Group Films | $8.99 |
| `app.immersiacamera.FilmJournal.rolls.50` | 50 Rolls | Places for 50 people in your Group Films | $16.99 |
| `app.immersiacamera.FilmJournal.rolls.100` | 100 Rolls | Places for 100 people in your Group Films | $29.99 |

The prices stay provisional until the captain confirms them after the beta (V2-DEC-01).
Until then the packs stay available in every country, so that no tester is shut out.

## The account's state

Read in App Store Connect on 2026-12-30, before anything was created:

- The Paid Apps Agreement is active, until 2027-09-16.
- The bank account is active, and so is the tax form.
- The App Store Small Business Program's page shows an empty enrollment form, so the account is read as **not enrolled**; Apple shows no explicit status.
  Enrolling is worth doing before the public sale, since it lowers Apple's commission from 30% to 15%; it changes nothing for the beta.

## What the deployment gained

Before the deployment, the live functions were the ones of the last recorded one, with no Apple value set.
Among what `main` had added since then:

- The limit on test purchases and the five free Rolls (ADR 0039).
- Deletions that finish however many pictures a person has ([163](large-removals-163.md)).
- A web album read once for every part of its download.

## What was shown on the live services

Each check used throwaway Accounts and Group Films, which were deleted afterwards.
A few made-up purchase records stay on the development deployment with no person on them.

| Check | Result |
| --- | --- |
| Five free Rolls | A new Account shows 5; after two Films of one Roll each it holds 3 |
| The limit | 200 test Rolls are credited, the next 10 add none and are marked as past the limit, a repeated purchase adds nothing, and a refund makes room for 25 more |
| The web album | Off, its download answers 404; on, the download holds both pictures byte for byte |
| Deletion | A guest's Account deletion finishes, and the album shows none of their pictures and no name |
| The four products | Read back after a fresh load: identifier, name, description, US price, 175 countries or regions, review picture; none submitted |
| Apple reaches the server | A test notification asked for with the new key: Apple recorded `SUCCESS`; an unsigned one is answered 401 |
| The catalog | With `ROLL_PACKS` set, `purchases:catalog` offers the four packs with 10, 25, 50 and 100 Rolls and a limit of 200, and no subscriber's offer |
| TestFlight's words | After a fresh load both texts have exactly the approved texts' lengths, 711 and 796 characters |

The limit was shown with made-up purchases applied by the server's own function, before Apple's values were set.

## What is not shown

- **No pack has been bought.**
  A purchase on an iPhone, its refund and the rest of V2-QA-07 stay open (section K of [the manual plan](manual-validation.md)).
- App Review has seen no pack: the first submission is part of the public sale.

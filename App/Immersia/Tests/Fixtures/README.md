# Local StoreKit Test Data

`LocalSubscriptions.storekit` is bundled only in the test target. Its tiny
synthetic prices are test inputs, not proposed or selected live pricing. No
Apple portal configuration, credentials, real purchases or public distribution
are involved. The production app has no product IDs configured.

Tests instantiate Apple's SKTestSession from this file and exercise actual
StoreKit product lookup, purchase, pending approval, cached entitlement reads,
restore, expiration, transaction updates and errors. These do not prove live
StoreKit storefront behavior, device offline behavior or DEC-02 policy acceptance.

`LocalRolls.storekit` holds two synthetic consumable Roll packs for v2's
`RollShopStoreKitTests`. Their identifiers, Roll counts and prices are test
inputs only, not the pricing decision (OC-5): the app reads what is on sale from
the server and each price from the App Store, and no pack is configured for
production. Like the subscription file, it runs only where Apple's local StoreKit
session activates (CI's iOS 26.2 billing simulator).

`CameraDrawings.json` is not StoreKit data.
It holds the outlines of the captain's five drawn Cameras, which `CameraDrawingTests` compares the app's drawings with.
`Probes/CameraDrawings/make_fixtures.js` writes it from his code: never edit it by hand.

`PictureCheck/` holds four paintings in the public domain, from Wikimedia Commons, at 800 pixels on the long side.
`PictureCheckTests` holds the picture check's model to the scores `Probes/PictureCheck/README.md` lists for them: La Grande Odalisque (Ingres, 1814), Venus of Urbino (Titian, 1538), the Mona Lisa (Leonardo da Vinci) and Girl with a Pearl Earring (Vermeer).
`MiniAppUITests` gives two of them to the App Clip, whose own model has to hold one back and pass the other.

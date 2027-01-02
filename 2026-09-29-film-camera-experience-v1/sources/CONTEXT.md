# Film Camera Experience

> **v1 scope note (2026-09-30, PRD version 1.1).**
> This snapshot is the domain model from the September 29 handoff.
> By captain decision, v1 ships personal Photo and Movie Films only, and all Group functionality is deferred to v2.
> The Group vocabulary and rules below are kept because v2 needs them; they are not v1 requirements.
> Read every rule about Group Films, Hosts, Participants, Guest Identities, Join Codes and Join Film, Subscriber Loads, Group Exposure and Duration Pools, Recording Turns, Closure, Private Review, Release, Release Notifications, Withdraw, Leave Film, Remove Participant, Delete Guest Identity, and Private Prints on Group Films as v2 design, including where the text says "v1".
> Personal Film rules, the Camera catalog, personal subscription and expiration apply to v1 unchanged.
>
> **Version 1.2 scope note (2026-09-30, PRD version 1.2, ADR 0012).**
> By captain decision, v1 is a personal, on-phone iOS 26 iPhone app.
> The per-iPhone Trial follows [PRD FR-21](../2026-10-06-film-camera-experience-v1-prd-version-2.0.md#fr-21--one-complete-trial-film). v1 has no server, Account, sign-in or Account deletion flow; Accounts return in v2 when Groups need them.
> The terms Account, Trial Film, Trial Activation and Cancel Unused Trial were rewritten below, and the Trial rules were rewritten for the per-iPhone Trial.
> The Account-only rules (Delete Account, Deletion Pending, Account-scoped Trial eligibility and Trial preservation after Account deletion) moved, verbatim, to the "Deferred to v2 - Account rules" section after the Relationships list; read any remaining mention of Account, sign-in, Account deletion or Deletion Pending as v2 design.
> Films are included in iOS device backups, and the per-iPhone Trial record stays bound to the device and does not come back through a restore; restored Trial Films retain separate Film-bound rights and do not consume or block the destination iPhone's entitlement.
> v1 has no analytics SDK or service, and its price is decided before milestone 2 billing work.
> The statements that assert overall v1 scope were corrected below; the Group-only rules were not rewritten.
>
> **Version 1.3 note (2026-09-30, PRD version 1.3).**
> No domain rule or term changed.
> The approved v1 architecture baseline maps these terms onto components and data model entities in [the architecture document](../2026-09-29-film-camera-experience-v1-architecture.md); it does not redefine them.
>
> **Version 1.4 note (2026-09-30, PRD version 1.4).**
> No domain rule or term changed.
> The PRD gained a Users section (1.1), built from existing requirements and the market research kept outside this package, and a User journeys section (5.1), built from existing requirements, and records the approved v1 clickable prototype in section 18 as a design reference only.
>
> **2026-10-05 note (ADRs 0013, 0014 and 0015; PRD version 2.0).**
> The terms Developed Treatment and Authentic Imperfection were sharpened: a Developed Treatment shows its Historical Format as freshly processed, and aging is not an Authentic Imperfection.
> Two terms were added: Format Reference, the one named internal original each Camera's Developed Treatment is judged against, and Film Stock, the color or black-and-white choice that the 6×6 Medium Format and the 16mm Cinema offer at Load Film.
> The 1960s 6×6 Medium Format and the 1960s 16mm Cinema were renamed 6×6 Medium Format and 16mm Cinema, because their reference films are present-day ones.
> The 16mm Cinema's capacity changed from 2:45 to 2:47, and the sentence calling Movie capacities intentionally compressed was replaced, because each capacity is one real load of its Format Reference.
> Every catalog entry now states its picture shape and look, and Relationships rules were added for each Camera's Format Reference, its exposure, focus and color-balance behavior, its Authentic Imperfections, and the Instant print's white card, Darkroom eligibility and crop.
> The Load Film definition and the "Film type" Flagged ambiguity were updated for Film Stock, and three Flagged ambiguities were added.
> On 2026-10-06 the 6×6 Medium Format gained the Film Stock choice, with Kodak Tri-X 400 as its black-and-white Format Reference film, and the 1990s Disposable's Format Reference was given 800-speed color film.
> Relationships rules record that a 16mm Cinema Recorded Clip has no per-clip limit that the 6×6 Medium Format's Viewfinder shows the scene reversed left to right, and that each Instant print carries a slight variation in color and density.
> PRD version 2.0 (2026-10-06), a separate file from version 1.5, carries these decisions, and the Viewfinder rule's list of effects it must not preview was reworded to name effects that v1 Cameras have.
>
> **2026-10-10 note (ADR 0016).**
> On their look review boards the captain chose a faded look for the 1970s Instant (lifted, milky blacks, muted color and age-style tints) and a muted look with a highlight glow for the 1960s Super 8 Home Movie (lower contrast, slightly desaturated color and a warm reddish-orange glow around bright highlights).
> Both are exceptions to the rule below that a Developed Treatment shows its Historical Format as freshly processed (ADR 0013), which still holds for every other Camera, and to the catalog's "brilliant, warm, saturated color" for the Instant and "strong, rich color" for the Super 8; the Super 8's glow is also an Authentic Imperfection the rules below give only to the 16mm Cinema.
> On 2026-10-11 he also chose a black point lifted to about 4 percent for the 16mm Cinema's color Film Stock.
> On 2026-10-12 that Film Stock took the look in his own files, a low-contrast negative printed on print film with greens, aquas and purples more muted than the scene, with its black kept at the 4 percent he chose; the look is taken from those files instead of being held to the rule's limits.
> The same day the 6×6 Medium Format's color Film Stock took the look in his own files for it: the negative scanned as a modern lab scans it, with gentle contrast, blacks lifted to about 7.5 percent, cream-warm grays, a mild lens vignette and very fine grain.
> The terms and rules below were not rewritten; read those looks through [ADR 0016](../adr/0016-the-captains-exceptions-to-fresh-not-aged.md).
>
> **2026-10-16 note (ADR 0017).**
> After trying the build on his iPhone the captain withdrew the 6×6 Medium Format's reversed **Viewfinder** ("normal viewfinder. No reverse"), so the Relationships rule of 2026-10-06 that it shows the scene reversed left to right no longer holds and was replaced below; **Selfie Capture** keeps its mirrored Viewfinder, and developed Exposures were never reversed.
> He chose that the shooting screen never turns ("Like iPhone Camera"): a **Viewfinder** keeps its size and place whichever way the phone is held, the live picture fills it in every hold, and only the screen's words and icons turn to read upright.
> He asked that the 6×6 Medium Format zoom "as allowed by camera native", which added the term Zoom Step.
> The 6×6 entry in the catalog and the Flagged ambiguities were updated; read these decisions through [ADR 0017](../adr/0017-the-shooting-screen-never-turns-and-the-6x6-has-a-normal-viewfinder-and-native-zoom.md).
>
> **2026-10-07 note (PRD version 2.1).**
> The Darkroom rule on contrast changed: every Photo Film, color or black-and-white, may use contrast grades, while chemical toning stays black-and-white only.
> This reverses the contrast half of the 2026-10-06 decision.
>
> **2026-10-26 note (ADRs 0018 to 0023; the PRD amendment of 2026-10-26).**
> After using the app on his iPhone the captain renamed the Cameras **Disposable**, **Instant**, **6×6**, **Super 8** and **16mm**, with the catalog descriptions of the Disposable, the Instant and the Super 8 carrying their era and those of the 6×6 and the 16mm naming no decade; the Language, Relationships and catalog below use the new names, the dated notes above and the Flagged ambiguities keep the names of their day, and the old names are a resolved ambiguity.
> The Super 8 and the 16mm now record **Live Audio** and ask for the microphone, so "Neither v1 Movie Camera captures **Live Audio** or requires microphone permission." and "A silent **Developed Movie** may remain silent or use one built-in **Soundtrack**." were replaced, **Live Audio** was redefined (it was "Sound captured alongside a Recorded Clip when the selected Camera's Historical Format supports in-camera audio"), a **Soundtrack** now replaces a Developed Movie's sound instead of being "added after Development to a silent Developed Movie", and the Super 8's catalog line lost "silent" (ADR 0018).
> **Zoom Step** widened from "the 6×6 Medium Format's rear camera" to the rear cameras of the 6×6, the Super 8 and the 16mm, replacing "the other Cameras and the front camera keep their single lens"; every Camera focuses on Auto unless set to Fixed (Disposable, Super 8) or Manual (6×6), replacing the catalog's "fixed focus" and "a fixed-focus lens" (ADR 0020).
> The **Viewfinder** sits in one area on every Camera, the phone's Camera app's 4:3 photo frame (ADR 0019); a developed photo opened from its Film opens in a full-screen view that swipes between prints and turns with the phone, an Instant print revealed at the camera shows alone in that view and stays upright while the shooting screen is up, and the **Darkroom** never turns (ADR 0021).
> In the **Darkroom**, **Adjust** (crop, quarter turns, straightening) and **Vignette** are new terms; "The **Darkroom** does not offer a saturation control." was replaced by a Saturation control on color prints as a stated exception (ADR 0022); the Instant's rules gained quarter turns; **Basic Edit** is the general word for a Darkroom edit and no longer lists "saturation slider" under _Avoid_; "Darkroom adjustments" became "Basic Edits"; and **Dodge/Burn** with its rule moved, unchanged, to "Deferred to v2 - Darkroom Dodge/Burn" (ADR 0023).
> Reading the draft of that amendment the same day, he chose that an Instant asks about keeping its prints' originals once, after the pack's last print, instead of after each print ("Originals option appears AFTER all 10 exposures are used"), which added a Relationships rule.
>
> **2026-10-28 note (DEC-01, in part).**
> The captain renamed the personal Roll Film's early-finish action from "Rewind & Develop Early" to **Finish & Develop Early**, because neither photo Roll Camera's original rewinds its film at the end: a 6×6 winds its roll film onto a take-up spool that goes to the lab, and many disposables wind the film back into its cassette as they shoot.
> The term, its _Avoid_ list, the **Early Development Warning**'s _Avoid_ ("Silent rewind" became "Silent early finish") and the Roll Film completion rules below use the new name; the rule is unchanged, and the Movie action keeps **Stop & Develop Early**.
> The Flagged ambiguity on "Finish Film Early" is history about an early-preview loophole and keeps the name of its day.
>
> **2026-10-29 note (ADR 0024; the PRD amendment of 2026-10-29).**
> After using the app on his iPhone again the captain asked to zoom into developed prints, which added the term **Print Zoom** for looking closer at a developed print in the photo view or the **Darkroom**, kept apart from the capture's **Zoom Step**, whose _Avoid_ list gained it.
> He chose that **Adjust** crops as the phone's Photos app does, so its entry, which read "The **Darkroom** tool that crops a print, turns it a quarter turn left or right, and straightens it; on an Instant print it offers only the quarter turns, which turn the whole print, card included.", now names its crop shapes, its straighten dial and the 6×6's square crop, and a Relationships rule was added for the crop's shapes; the 6×6's crop staying square is the rule of 2026-10-13, unchanged.
> He chose that the Camera's lens, focus and exposure controls sit in one strip directly under the **Viewfinder** and that the shooting screen's top bar stays above it whichever way the phone is held (ADR 0024), so the **Viewfinder** entry gained the strip, and the shooting-screen rule, which read "The shooting screen keeps its portrait layout in every hold, so a **Viewfinder** keeps its size and place; held on its side the phone shows a landscape picture in it, and only the screen's words and icons turn to read upright.", gained the top bar.
> A Relationships rule after the photo view's says where **Print Zoom** works and that the view swipes to another print only while the print shows whole, and a Flagged ambiguity on "zoom" was added.
>
> **2026-10-30 note (the PRD's "Decision of 2026-10-30").**
> The captain gave the Instant the Disposable's optional flash ("please add flash option for instant camera") and a flash look of its own ("add harsh flash look for instant too", then "real flash - brighter subject").
> The Instant's catalog entry, which read "a 1970s instant camera; a 10-Exposure pack of square pictures, each on a white card, with brilliant, warm, saturated color, soft detail, a slight print-to-print variation, and individual Exposure Development.", gained them, and a Relationships rule after the Disposable's says how the Instant's flash develops.
>
> **2026-11-22 note (the v2 PRD; ADRs 0025 to 0033).**
> The captain settled the v2 plan, which the [v2 PRD](../2026-11-22-film-camera-experience-v2-prd.md) states and ADRs 0025 to 0033 record: Group Films are photo events modeled on the Once app, in which each guest takes one **Roll** of the Host's Camera; anyone 13 or over (16 or over since 2026-12-03) can host after signing in, paying once per event in Rolls; guests join by one lasting link or QR code in a no-install mini-app or the full app, give a name and need no Account; the reveal is automatic at the **End Time** or after a **Reveal Delay**; and pictures are developed on the phone that took them.
> The v2 terms below were rewritten to match: **Group Film**, **Host**, **Join Code**, **Join Film**, **Join Confirmation**, **Guest Identity**, **Claim Guest Identity**, **Account**, **Delete Account**, **Subscription**, **Camera Lock**, **Contributor Attribution**, **Withdraw**, **Report Capture**, **Leave Film**, **Save Originals to Photos**, **Save Developed to Photos**, **Completed Film** and **Cancel Unused Trial**.
> **Participant** became **Guest**, **Remove Participant** became **Remove Guest**, **Withdraw Unreleased Captures** became **Withdraw Before Reveal**, and **Release Notification** became **Reveal Notification**.
> New terms: **Member**, **Event**, **Roll**, **Roll Balance**, **Free Rolls**, **Guest Name**, **Mini-app**, **Join Page**, **Pause Joining**, **Replace Join Code**, **End Time**, **Reveal Delay**, **End Early**, **Reveal**, **Sealed**, **Event Album**, **Web Album** and **Delete Event**.
> Retired with the parked design, and kept verbatim in the section "Superseded by the v2 PRD - the parked Group design": **Member Limit**, **Camera Load Limit**, **Host Load**, **Subscriber Load**, **Add Shared Exposures**, **Group Exposure Pool**, **Group Duration Pool**, **Recording Turn**, **Capacity Pause**, **Close Group Film**, **Closure Warning**, **Develop Without Missing Captures**, **Private Review**, **Release**, **Release Notification**, **Private Print**, **Original Export Window**, **Deletion Pending**, and the old definitions of **Participant**, **Withdraw Unreleased Captures** and **Remove Participant**.
> The Relationships rules about Groups were replaced by the "Group Films (v2)" rules, with the parked rules moved verbatim to the same superseded section, and the personal rules that mentioned Groups were edited only where a Group clause no longer held; the Flagged ambiguities written before this date that speak of Groups describe the parked design.
> The Trial stays one personal Film per iPhone in v2 ([ADR 0012](../adr/0012-v1-trial-is-one-film-per-iphone-with-no-accounts.md)), so the "Deferred to v2 - Account rules" section's Account-scoped Trial does not return, and Dodge/Burn stays parked beyond v2.
>
> **2026-11-22 note, later (the v2 PRD's version 1.1; ADR 0034).**
> The captain answered the v2 PRD's open questions, all but who answers the support address and how fast.
> **Remove Guest** now removes every picture the Guest took in the Group Film, and its entry, which read "The **Host** action that ends a **Guest**'s shooting and access to one **Group Film** for good, without removing their pictures or their right to withdraw them.", was rewritten.
> **Leave Film**, which read "The voluntary departure of a **Guest** from a **Group Film**, ending their shooting while their **Roll** stays used and their pictures and their right to withdraw them remain.", now says a Guest who left still sees the **Event Album** after the **Reveal** and may rejoin while the Group Film is open.
> **End Early** now reveals at once, without the **Reveal Delay**, and **Reveal**, **Reveal Delay**, **End Time**, **Host**, **Member**, **Roll** and **Free Rolls** were edited to match; **Free Rolls** are given once ever per Account.
> New term: **Start Time**; before it the Host may already add Rolls, **Pause Joining** and **Replace Join Code**.
> The "Group Films (v2)" rules were edited to match, and two Flagged ambiguities were added.
>
> **2026-12-01 note (ADR 0035).**
> The captain renamed the product from Immerse to Immersia ([ADR 0035](../adr/0035-the-product-is-named-immersia-and-every-identifier-takes-the-name-before-launch.md)).
> The terms below say Immersia; no term's meaning changed, and earlier documents and evidence keep the old name.
>
> **2026-12-21 note (ADR 0036).**
> The captain found the sky blown out in the Disposable's daytime pictures and chose that bright light sets its exposure and that its look prints brighter for Films loaded afterwards ([ADR 0036](../adr/0036-the-disposable-exposes-for-bright-light-and-prints-brighter.md)).
> The Relationships rule, which read "The Disposable has fixed exposure: scene brightness and flash use decide how an Exposure develops, so a dim scene without flash develops dark and grainy, and flash lights only nearby subjects.", the low-light cue's rule and the catalog entry were edited to match.
>
> **2026-12-21 note (ADR 0037).**
> The captain asked for "scrolling zoom like native ios camera app" on the Cameras that zoom, which added the terms **Capture Zoom** and **Zoom Dial** and reworded **Zoom Step**: its "Digital zoom, pinch zoom" to avoid is now **Capture Zoom**'s matter, since a pinch and an enlarged picture past the longest lens are both part of it.
> The Relationships rule on zoom and the Flagged ambiguity on "zoom" were replaced below; read them through [ADR 0037](../adr/0037-the-capture-zoom-slides-between-the-iphones-lenses-on-a-dial-and-by-a-pinch.md).
>
> **2026-12-26 note (ADR 0038).**
> The captain chose that the app may do Development's work before Develop Film is tapped, with nothing shown before the tap ([ADR 0038](../adr/0038-captures-are-prepared-before-develop-film-and-revealed-only-at-the-tap.md)).
> Two Relationships rules were edited to match: the one on when a **Roll Film** and a **Movie Film** may be developed, and the one on when their Development begins, which gained the sentence on preparing.
>
> **2026-12-30 note (ADR 0039).**
> The captain asked to implement buying Rolls and settled what is sold and what is free ([ADR 0039](../adr/0039-rolls-are-sold-in-four-packs-and-free-to-testers-until-the-prices-are-confirmed.md)).
> New terms: **Roll Pack** and **Test Purchase**.
> **Roll Balance** now names the Roll Pack, and **Free Rolls**, which read "a very small number for every **Account**", now says five.
> Two Relationships rules were added and one Flagged ambiguity on "pack".
>
> **2026-12-31 note (ADR 0040).**
> The captain asked for a way to block an abusive person from every Group Film and chose that it also covers the iPhone they used ([ADR 0040](../adr/0040-a-block-covers-the-iphone-its-person-used.md)).
> New term: **Block**, with one Relationships rule.

> **2026-12-31 note (ADR 0041).**
> The captain approved that each Group Film picture is checked for nudity on the iPhone that took it before it is sent ([ADR 0041](../adr/0041-each-group-film-picture-is-checked-on-the-iphone-before-it-is-sent.md)).
> New terms: **Picture Check** and **Held Back**.
> Two Relationships rules were added, and the rule on what is uploaded now says that a picture passes the check first.

An iOS camera experience built around completing and developing bounded films, rather than applying vintage filters to immediately reviewable captures.

## Language

**Film**:
A capacity-bounded capture session made with one selected **Camera** and revealed according to that Camera's **Reveal Rule**.
_Avoid_: Album, project, event

**Film Library**:
The user's private collection of personal and Group **Films** for resuming capture and opening permitted developed results.
_Avoid_: Apple Photos library, shared album, Camera catalog

**Start a Film**:
The primary **Film Library** action that begins setup of a new **Film**.
_Avoid_: Capture, Join Film, apply filter

**Introduction**:
The first launch's one practice picture of a sample scene, sealed, developed and shown as each Camera makes it, on an iPhone with no Films; Settings shows it again.
_Avoid_: Trial Film, tutorial Film, Camera Preview

**Load Film**:
The explicit final setup confirmation that fixes a Film's selected **Camera**, and for the 6×6 and the 16mm its **Film Stock**, before capture becomes available.
_Avoid_: Capture, Development, Trial Activation

**Film Title**:
An editable label describing a **Film** without restricting when or where that film may be continued.
_Avoid_: Event boundary, immutable event name, locked Camera setting

**Capture Date Range**:
The automatically derived span from a **Film**'s first capture to its final capture.
_Avoid_: Scheduled event dates

**Camera**:
A complete vintage-inspired capture package that defines the medium, visual treatment, controls, and limits of a **Film**.
_Avoid_: Filter, preset, effect, separately selectable film type

**Film Stock**:
The color or black-and-white film chosen for a 6×6 or 16mm **Film** at **Load Film** and fixed for that Film; no other v1 Camera offers one.
_Avoid_: Film type, filter, look, second Camera

**Viewfinder**:
The Camera-authentic live framing surface that shows capture cues without previewing the final developed treatment. It keeps its size and place on the shooting screen whichever way the phone is held, and the live picture fills it in every hold. On every Camera it sits in the same area, the phone's own Camera app's 4:3 photo frame across the full width of the screen, with the Camera's shape inside it as that app shows a square. The Camera's lens, focus and exposure controls sit in one strip directly under it, over its bottom edge only on a phone that leaves no room below it.
_Avoid_: Filter preview, developed-image preview

**Zoom Step**:
One of the fixed focal lengths the rear camera of the 6×6, the Super 8 or the 16mm offers: a lens the phone has (ultra wide, wide or telephoto), or a native sensor crop of one of those lenses that the phone's camera reports, labeled as the phone's own Camera app labels it (0.5x, 1x, 2x, 2.5x, 3x, 5x). A phone with one rear lens and no reported crop has the 1x step alone. The step in use reads the **Capture Zoom**, such as 1.7x, and a tap on it goes back to its own.
_Avoid_: Zoom level, lens picker, Print Zoom (looking closer at a developed print)

**Capture Zoom**:
How far the rear camera of the 6×6, the Super 8 or the 16mm is zoomed as a picture or a clip is taken: any value from the widest **Zoom Step** to past the longest one, as far as the phone's own Camera app goes.
_Avoid_: Print Zoom, digital zoom, crop

**Zoom Dial**:
The ruler that opens across the control strip in place of the **Zoom Steps** while a slide along them, a hold on one or a pinch on the **Viewfinder** changes the **Capture Zoom**, and closes about a second after the finger lifts.
_Avoid_: Zoom slider, zoom wheel, straighten dial

**Selfie Capture**:
Front-facing capture within a **Film** that retains its selected **Camera**, capacity, **Developed Treatment**, and **Reveal Rule**.
_Avoid_: Separate Selfie Camera, Camera replacement, live filter preview

**Camera Preview**:
Curated sample media demonstrating a Camera's expected framing, behavior, and Developed Treatment while browsing a new personal or Group Film before subscribing or starting a Trial Film.
_Avoid_: Live filter preview, unrevealed capture review, reroll, Trial capture

**Camera Lock**:
The irreversible fixation of a **Group Film**'s **Camera**, and on the 6×6 its **Film Stock**, through its **Host**'s **Load Film** confirmation, before anyone can join.
_Avoid_: First-capture side effect, post-capture Camera change

**Historical Format**:
A recognizable camera or recording-medium category chosen for its nostalgic and behaviorally distinct experience without presenting it as an exact manufacturer model.
_Avoid_: Licensed model name, fictional brand, exact hardware replica

**Format Reference**:
The one named original camera and film that a Camera's **Developed Treatment** is judged against, as that original performed when new; it is internal and never identifies the Camera to users.
_Avoid_: Product name, user-facing model name, composite era feel

**Analog Camera**:
A Camera based on a physical film, instant pack, cartridge, or tape format rather than a digital sensor or digital recording medium.
_Avoid_: CCD digicam, MiniDV camera

**Exposure**:
One photograph captured within a photo **Film**.
_Avoid_: Shot, picture slot

**Photo Film**:
A **Film** made with a photo **Camera** and completed by consuming a fixed **Exposure Limit**.
_Avoid_: Photo album

**Roll Film**:
A **Photo Film** whose Exposures remain hidden until its entire Exposure Limit has been consumed and the user initiates Development.
_Avoid_: Instant Film

**Instant Film**:
A **Photo Film** whose Camera develops and reveals each Exposure individually after capture.
_Avoid_: Roll Film

**Movie Film**:
A **Film** made with a movie **Camera** and completed by consuming a fixed **Duration Limit** across one or more recorded clips.
_Avoid_: Video project, video album

**Movie Orientation**:
The portrait or landscape presentation orientation chosen at Film setup and irreversibly locked before capture for a **Developed Movie**, independently of each **Recorded Clip**'s capture orientation.
_Avoid_: Clip orientation, Camera selection, aspect-ratio picker

**Recorded Clip**:
One uninterrupted recording within a **Movie Film**, kept in capture order with every other Recorded Clip.
_Avoid_: Editable timeline item

**Developed Movie**:
The single chronological movie produced by developing a completed **Movie Film**, with recording boundaries preserved as cuts.
_Avoid_: Clip gallery, editable video project

**Developed Clip**:
The preserved, one-time developed result of one Recorded Clip used to assemble a Developed Movie without repeating its treatment.
_Avoid_: Original source clip, rerolled treatment, editable timeline item

**Live Audio**:
Sound the phone records, while the microphone is allowed, alongside each Recorded Clip of a Super 8 or 16mm Movie Film whose locked Camera package records sound, kept as recorded: Development adds no sound treatment to it.
_Avoid_: Added soundtrack, voice-over, period sound effect

**Soundtrack**:
An optional, export-licensed, period-inspired instrumental track chosen after Development as a Developed Movie's sound, in place of its Live Audio or of silence, never mixed with Live Audio.
_Avoid_: Live Audio, arbitrary song import, editable audio timeline, music bed under recorded sound

**Exposure Limit**:
The fixed number of **Exposures** available in a photo **Film**.
_Avoid_: Number of films, storage limit

**Duration Limit**:
The Camera-defined amount of recorded footage available in a **Movie Film**, excluding all time spent paused.
_Avoid_: Battery life, exposure count, user-selected timer

**Development**:
A Camera-authentic reveal ritual that makes previously hidden captures available to view.
_Avoid_: Export, render, processing

**Developed Treatment**:
The one-time Camera-defined visual and audible result assigned during Development, showing the Historical Format as freshly processed in its era and including any capture-specific analog variation or imperfection.
_Avoid_: Rerollable filter, interchangeable Camera treatment, aged or faded vintage look

**Save Originals to Photos**:
The optional export of a personal Film's original source captures to the user's Apple Photos library after reveal; a **Group Film** picture's original never leaves the phone that took it.
_Avoid_: Automatic capture export, pre-Development preview

**Developed Export**:
An independent copy of a revealed developed Exposure or Developed Movie saved outside the app.
_Avoid_: Original source export, revocable album access, Development

**Save Developed to Photos**:
The optional saving of a Developed Export, including any picture of a revealed **Group Film**, to the user's Apple Photos library, with no **Account**.
_Avoid_: Save Originals to Photos, Film backup, automatic pre-reveal export

**Authentic Imperfection**:
A Camera-specific variation or flaw that the Historical Format's own capture or processing produced in its era, or that actual capture conditions cause, without arbitrarily destroying an otherwise valid capture.
_Avoid_: Randomly blanked frame, synthetic catastrophic failure, age fading, yellowing, storage or projection wear

**Discard**:
The permanent removal of a revealed capture without restoring the Exposure or recording time it consumed.
_Avoid_: Undo capture, refund Exposure, rewind

**Delete Film**:
The explicit removal of an entire device-local personal **Film**, its retained media, and its **Darkroom** edits from current app-controlled storage rather than individual captures; restoring an iOS backup made before the deletion can bring the Film back.
_Avoid_: Discard, Withdraw, hide Film, reset trial

**Archive Film**:
The optional, reversible removal of a personal or Group **Film** from one user's main library list without changing its content or Film state.
_Avoid_: Delete Film, leave Group Film, media backup, shared closure

**Report Capture**:
A **Guest**'s report of a revealed **Group Film** picture they consider inappropriate or unsafe, sent to the **Host** and to Immersia's support address.
_Avoid_: Automatic Discard, Withdraw, editing another contributor's work

**Picture Check**:
The check for nudity that every **Group Film** picture passes on the iPhone that took it, after **Development** and before it is sent; it finds nothing else, can be wrong, and tells the server nothing.
_Avoid_: Moderation, content scan, AI filter, server-side review

**Held Back**:
The state of a **Group Film** picture the **Picture Check** did not pass: it stays on its shooter's iPhone, never reaches the **Event Album**, and only its shooter is told.
_Avoid_: Rejected, flagged, blocked, **Discarded Frame**, **Sealed**

**Withdraw**:
The **Guest** action that permanently removes one of their own revealed **Group Film** pictures for everyone without returning any **Exposure**.
_Avoid_: Host moderation, private hide, reversible removal

**Withdraw Before Reveal**:
The irreversible one-step removal of all a **Guest**'s own pictures from one **Group Film** before its **Reveal**, unseen, returning no **Exposures**; pictures still waiting on the phone never upload.
_Avoid_: Withdraw Unreleased Captures (the parked name), selective sealed-frame deletion, pre-reveal review, refund Exposure, reversible hide

**Contributor Attribution**:
The **Guest Name** kept with a **Group Film** picture and shown only in its details, never printed on the image.
_Avoid_: Watermark, burned-in credit, anonymous capture

**Account**:
A v2 persistent identity, signed in through Clerk with Apple, Google or email by a person 16 or over, that hosting a **Group Film** needs and a **Guest** may add to keep their place across phones; v1 has no Account or sign-in, and neither personal Films nor the Trial ever use one.
_Avoid_: Guest Identity, Guest Name, role-specific account, sign-in for the Trial

**Delete Account**:
The v2, in-app, irreversible removal of an **Account**, its **Roll Balance**, its personal data on the server, and its holder's own pictures from every **Group Film**, distinct from deleting an entire **Film**; a deleted Host's Group Films still reveal.
_Avoid_: Sign out, cancel Subscription, Delete Film, Leave Film

**Subscription**:
The single all-inclusive plan, billed monthly or yearly, that unlocks every Camera and unlimited personal Film creation with no Account; in v2 it also brings a larger number of **Free Rolls** to the one Account it is linked to, and hosting never needs it.
_Avoid_: Roll Balance, per-event purchase, feature tier, lifetime unlock

**Manage Subscription**:
The Apple subscription-management flow for changing or canceling the app's monthly or yearly **Subscription**, separate from identity and Film deletion.
_Avoid_: Delete Account, Delete Guest Identity, Delete Film

**Trial Film**:
The personal Film started from an iPhone's one device-bound Trial entitlement by a non-subscriber using either one Photo Camera or one Movie Camera, remembered on the phone in the Keychain; a restored Trial Film retains separate Film-bound rights.
_Avoid_: One free capture, per-Account trial, separate photo and movie trials, temporary developed media

**Trial Activation**:
The on-phone start of the iPhone's Trial Film, which involves no server, needs no connectivity, and does not consume the Trial before the first successfully saved capture.
_Avoid_: Trial consumption, server reservation, Account reservation

**Cancel Unused Trial**:
Retired: v1 and v2 keep the per-iPhone Trial. The connected action on the original activating device that ended a Trial Activation with no successfully saved captures and released the Account's reserved trial eligibility; v1 has no server reservation to release, so an unused Trial Film is simply deleted.
_Avoid_: Refund used trial, offline reset, replacement of lost captured media

**Guest Identity**:
The identity a **Guest**'s phone creates, with no **Account**, on joining a **Group Film**; it holds their place, **Roll** and pictures, and is lost with the phone unless claimed.
_Avoid_: Account, anonymous access

**Delete Guest Identity**:
The irreversible removal of an account-free **Guest Identity**, its identifying details, and all its **Group Film** contributions without removing anyone else's captures.
_Avoid_: Leave Film, sign out, Claim Guest Identity, Delete Film

**Claim Guest Identity**:
The optional action of signing in that attaches a **Guest Identity**, its place and its pictures to an **Account**, so they follow the Guest to another iPhone.
_Avoid_: Required signup, new participation

**Remove Guest**:
The **Host** action that ends a **Guest**'s shooting and access to one **Group Film** for good and removes every picture they took in it, for everyone.
_Avoid_: Remove Participant (the parked name), Discard (one picture), app-wide ban, Replace Join Code, Leave Film

**Block**:
Immersia's support ending a person's use of every **Group Film**, as a **Host** and as a **Guest**, until support lifts it; it closes their **Account**, outlives **Delete Account** and **Delete Guest Identity**, and removes no picture, event or Roll. It covers the iPhone they used: whoever joins or makes an **Account** there is under the same **Block**.
_Avoid_: Remove Guest (one Group Film, by its Host), suspend, ban, Delete Account

**Discarded Frame**:
An empty numbered placeholder that preserves a Film's chronology after the underlying capture media has been permanently removed.
_Avoid_: Hidden photo, recoverable capture

**Group Film**:
A Host's shared photo **Film** for one event, shot with one Host-chosen photo **Camera** by guests on their own iPhones, each taking one **Roll**, sealed until one automatic **Reveal**; it has at most 200 Rolls and lasts at most 7 days.
_Avoid_: Event container, folder of multiple Films, shared video, Group Movie

**Event**:
The everyday word for a **Group Film** and the occasion it is made for; the two name one thing, and there is no event container above a Group Film.
_Avoid_: Separate event object, calendar event

**Host**:
The one signed-in person, 16 or over, who creates a **Group Film**, pays for its **Rolls**, and alone holds its hosting authority for its whole life, with no co-host or handover; the Host may shoot in it by taking one of its Rolls, like any **Guest**.
_Avoid_: Owner, admin, organizer, co-host

**Guest**:
A person who joins a **Group Film** by its **Join Code**, gives a **Guest Name** and takes one **Roll**, with or without an **Account**.
_Avoid_: Participant (the parked name), Guest Photographer, account member

**Member**:
The **Host** and every **Guest** who has joined a **Group Film** and has not been removed, a Guest who used **Leave Film** included.
_Avoid_: Web-album viewer, follower

**Guest Name**:
The name a **Guest** chooses when joining, shown with their pictures only in each picture's details.
_Avoid_: Watermark, username, Account name

**Roll**:
One **Guest**'s set of **Exposures** in a **Group Film**: the normal **Exposure Limit** of the event's **Camera**, and the unit a **Host** pays for, one per guest; a Roll is used only when a guest takes it, and a Host who shoots in their own Group Film takes one too.
_Avoid_: Shared pool, load, Roll Film (a personal Film), shot bundle

**Roll Balance**:
The **Rolls** a **Host**'s **Account** holds, bought in **Roll Packs**, credited as **Free Rolls** or returned unclaimed from an event, from which the Host sets Rolls aside for events; it never expires.
_Avoid_: Wallet of exposures, subscription credit, per-event purchase receipt

**Roll Pack**:
A set number of **Rolls** sold together in one App Store purchase and added to the **Host**'s **Roll Balance**; there are four, of 10, 25, 50 and 100 Rolls.
_Avoid_: Bundle, credits, tokens, plan, film pack or bare "pack" (the Instant's ten Exposures)

**Free Rolls**:
**Rolls** credited to a **Roll Balance** at no charge, once ever: five for every **Account**, and a clearly larger number, also once, for an Account linked to a **Subscription** once the server has confirmed it with Apple.
_Avoid_: Trial Film, Host Load, free subscription

**Test Purchase**:
A **Roll Pack** bought in a beta build, which Apple charges nothing for; its Rolls are added like any bought Rolls, up to the limit for one **Account**.
_Avoid_: Free Rolls, sandbox purchase (in product copy), Trial Film

**Join Code**:
The one random code, carried by a link and a QR code, that lets people join one **Group Film** for its whole life; the **Host** can **Pause Joining** or **Replace Join Code**.
_Avoid_: Album link, account password, short typed code

**Join Page**:
The web page a **Join Code**'s link opens: it shows the event, sends an iPhone to the **Mini-app** or the full app, tells anyone who cannot join why, and holds the **Web Album** while the Host has it on.
_Avoid_: Browser camera, web upload page

**Mini-app**:
The no-install part of Immersia, Apple's App Clip, that a **Join Code** opens on an iPhone without the full app, in which a **Guest** joins, shoots, uploads and sees the **Event Album**.
_Avoid_: Web app, browser capture, Lite app

**Join Film**:
The flow in which a **Guest** opens a **Join Code** in the **Mini-app** or the full app, confirms, gives a **Guest Name** and takes a **Roll**.
_Avoid_: Give Camera, device handoff, browser capture, Android capture

**Join Confirmation**:
The screen a **Guest** confirms before joining, showing the Film Title, the Host's name, the Camera, the exposures per Roll, when shooting ends, when the event reveals, and that everyone who joined sees every picture after the reveal.
_Avoid_: Host approval, Camera Lock, capture preview

**Pause Joining**:
The **Host**'s reversible stop on new **Guests** joining while the **Join Code** keeps working for those already in.
_Avoid_: Replace Join Code, End Early, Remove Guest

**Replace Join Code**:
The **Host**'s action, behind a warning, that issues a new **Join Code** and makes the old link and QR code, printed copies included, stop working for good, without removing anyone.
_Avoid_: Pause Joining, Remove Guest

**Leave Film**:
The voluntary departure of a **Guest** from a **Group Film**, ending their shooting while their **Roll** stays used, their pictures and their right to withdraw them remain, and they still see the **Event Album** after the **Reveal**; they may rejoin while the Group Film is open.
_Avoid_: Archive Film, Withdraw, Remove Guest, End Early

**Start Time**:
The later time a **Host** may set at which a **Group Film** opens for joining and shooting, so its **Join Code** can be printed and shared ahead; without one, the Group Film opens at **Load Film**.
_Avoid_: Load Film, event date, Pause Joining

**End Time**:
The time the **Host** sets at which shooting in a **Group Film** stops for everyone, at most 7 days after the event opens at **Load Film** or at its **Start Time**.
_Avoid_: Closing Time, manual closure, upload deadline

**Reveal Delay**:
The wait the **Host** chooses, from none to 24 hours, between a **Group Film**'s **End Time** and its **Reveal**; **End Early** skips it.
_Avoid_: Private Review, review period

**End Early**:
The **Host**'s confirmed action that makes now a **Group Film**'s **End Time** and reveals it at once, without the **Reveal Delay**.
_Avoid_: Close Group Film, Delete Event, Pause Joining

**Reveal**:
The automatic moment, at the **End Time** plus the **Reveal Delay**, or at once on **End Early**, when every picture of a **Group Film** becomes visible to every **Member** at once; nobody starts or holds it back.
_Avoid_: Release, Private Review, Host approval

**Sealed**:
The state of a **Group Film** picture before the **Reveal**, when the server shows it to nobody, its shooter included; the one exception is on the phone: an Instant guest's own prints, whose developed copies stay on their phone after upload, seen there by that guest until the Reveal.
_Avoid_: Blurred preview, hidden from Host only

**Event Album**:
The revealed pictures of one **Group Film**, seen by every **Member** in the app and, while the **Host** has it on, in the **Web Album**; kept 12 months after the **Reveal**.
_Avoid_: Shared album (Apple Photos), Film Library

**Web Album**:
The view-only **Event Album** on a **Group Film**'s **Join Page**, which anyone with the link can see and save from while the **Host** has switched it on after the **Reveal**; off unless the Host turns it on.
_Avoid_: Public gallery, browser camera, album link

**Delete Event**:
The **Host**'s action, behind a warning, that removes a whole **Group Film** and every picture in it for everyone, for good.
_Avoid_: Delete Film (personal), End Early, Remove Guest

**Finish & Develop Early**:
The irreversible personal Roll Film action that wastes every remaining Exposure and makes the Film ready for Development.
_Avoid_: Rewind & Develop Early, preview shortcut, refundable capacity, temporary pause

**Early Development Warning**:
The confirmation shown before early personal Development, stating exactly how many remaining Exposures or how much recording time will be permanently wasted.
_Avoid_: Silent early finish, reversible confirmation

**Stop & Develop Early**:
The irreversible personal Movie Film action that wastes all remaining recording time and makes the Film ready for Development.
_Avoid_: Clip preview, refundable duration, temporary pause

**Reveal Notification**:
The one push alert of v2: the Film Title and "Your Film is ready", text only, sent at a **Group Film**'s **Reveal** to **Members** with the full app.
_Avoid_: Release Notification (the parked name), capture reminder, activity alert, upload alert, capture thumbnail

**Reveal Rule**:
The Camera-defined condition and ritual that determine when captured media becomes viewable.
_Avoid_: Universal preview rule

**Basic Edit**:
A reversible post-Development edit to one **Exposure** in the **Darkroom** that represents a technique physically achievable during analog darkroom printing or processing, or one of the stated exceptions to that test; the general word for any Darkroom edit.
_Avoid_: Camera swap, film-type change, digital reprocessing, adjustment (which collides with **Adjust**)

**Darkroom**:
The photo-only v1 post-Development workspace where reversible analog-printing **Basic Edits** are applied to individual **Exposures** while preserving each original developed result.
_Avoid_: Filter picker, camera editor

**Adjust**:
The **Darkroom** tool that crops a print with a crop box, in the print's own shape, freeform, square, 4:3 or 3:2, turns it a quarter turn left or right, and straightens it with a dial, as the phone's Photos app does; on a 6×6 print the crop stays square, and on an Instant print it offers only the quarter turns, which turn the whole print, card included.
_Avoid_: Crop (as the tool's name), rotate filter, light-and-color adjustment

**Vignette**:
A **Basic Edit** that burns in or dodges a print's edges toward its corners, with a fixed soft falloff toward the center.
_Avoid_: Lens vignette (the 16mm's and the 6×6 color Film Stock's edge darkening belong to their **Developed Treatment**)

**Print Zoom**:
Looking closer at a developed print, in the full-screen photo view or the **Darkroom**, by pinching or double-tapping and dragging to look around; it never changes the print.
_Avoid_: Zoom Step, Capture Zoom, digital zoom, crop

**Completed Film**:
A **Film** whose capture has irreversibly ended through full capacity, an early personal Development action, or a **Group Film**'s **End Time**.
_Avoid_: Paused film, previewed film

**Unfinished Film**:
A **Film** with remaining exposures or recording time whose captures follow its Camera's Reveal Rule.
_Avoid_: Draft, incomplete album

## Relationships

- The v1 home is the **Film Library**, showing the user's unfinished and developed Films, including intermediate capture and Development states under their existing access rules.
- **Start a Film** is the home library's primary action; **Join Film** as its secondary action is deferred to v2 with Groups.
- In v1, Start a Film begins directly with Camera selection for a personal Film; the Personal or Group choice, with Personal selected by default, is deferred to v2.
- Group creation (v2) offers only the photo Cameras: the Disposable, the 6×6 and the Instant.
- **Camera Preview** is available to everyone browsing a new personal or Group Film, including prospective Trial users, before subscribing or starting a Trial Film.
- Camera Preview uses curated sample photos or a short sample movie plus the Camera's capacity, controls, Reveal Rule, and audio behavior; it never applies the treatment to a live feed or displays a user's unrevealed captures.
- Browsing Camera Previews does not create or activate a Trial Film, consume Trial eligibility, lock a Film's Camera, or grant Group capture access.
- Both personal and Group Film creation use an explicit **Load Film** confirmation showing the selected Camera, capture capacity, and Reveal Rule before capture becomes available.
- Load Film irreversibly fixes the selected Camera package for the Film; it is not an Exposure, a recording, or Development and does not bypass existing Trial Activation, Subscription, permission, or Group capture-access requirements.
- For a Group Film, the Host's Load Film confirmation performs the existing **Camera Lock**, rather than requiring a second locking step or a separate loading action from each **Guest**.
- For the 6×6 and the 16mm only, Load Film also confirms and irreversibly fixes the **Film Stock**, color or black-and-white; a Film Stock never changes mid-Film or after Development ([ADR 0014](../adr/0014-two-cameras-offer-a-film-stock-choice-at-load-film.md)).
- Locking the Camera package does not freeze supported Camera-authentic capture controls; focus, flash, and exposure remain adjustable where the selected Camera and active phone lens support them.
- Every Camera focuses on Auto, the phone's continuous autofocus with tap-to-focus on the **Viewfinder**, unless its Film is set otherwise: the Disposable and the Super 8 switch between Auto and Fixed, and the 6×6 between Auto and Manual; every new Film starts on Auto, and each Film keeps its setting.
- The **Darkroom** opens from an eligible developed photo rather than from a standalone top-level navigation tab; Movie Films have no Darkroom entry.
- A developed photo opened from its Film opens in a full-screen view of the Film's developed photos, which swipes between them in capture order, skips sealed and Discarded frames, and turns with the phone; an Instant print revealed at the camera opens in the same view alone, with no swiping, and stays upright while the shooting screen is up; the **Darkroom** opens from either on the photo shown, and keeps its portrait layout whichever way the phone is held.
- **Print Zoom** works on every developed photo in that view, the Instant's reveal included, and in the **Darkroom** on every tool but **Adjust**, whose pinch is part of cropping; the view swipes to another photo only while the photo shown is whole; Developed Movies and a Film's small prints have no Print Zoom, and Print Zoom never changes a print, its **Basic Edits** or an export.
- Opening a Film from the library never bypasses its Camera's Reveal Rule, a **Group Film**'s **Reveal**, contributor editing restrictions, or current access requirements.
- Personal Films remain device-local in v1, including unfinished captures, developed masters, Film details, and reversible Darkroom edits; the app provides no app-managed backup or cross-device sync.
- Films are included in iOS device backups, so restoring a phone restores its Films; the per-iPhone Trial record stays bound to the device and does not come back through a restore, while restored Trial Films retain separate Film-bound rights and do not consume or block the destination iPhone's entitlement.
- The owner may **Delete Film** for an entire personal Photo or Movie Film, unfinished or revealed, only after a clear warning and explicit confirmation; deleting a Trial Film with no successfully saved captures needs no cancellation step and does not consume Trial eligibility.
- Delete Film removes the Film's local details, retained source captures, developed media, and reversible Darkroom edits from current app-controlled storage without developing or revealing hidden captures.
- The deletion warning explains the loss from current app-controlled storage, that a used **Trial Film** entitlement is not restored, that copies already exported to Photos or elsewhere remain unaffected, and that restoring an iOS backup made before the deletion can bring the whole Film back (DEC-17).
- **Delete Film** is personal-only; a **Group Film** is removed for everyone only by its **Host**'s **Delete Event**.
- V1 **Archive Film** is an explicit, optional action available for personal Films (Group Films: v2); it affects only the archiving user's main library list, not another person's library.
- Archived Films remain reachable in that user's archived list and may be returned to the main list without restoring deleted or withdrawn media or previously revoked access.
- Archive Film does not delete media, change a Film's reveal or Development state, end a Trial Activation, return a Group Film's **Rolls**, change capture capacity, or relinquish the Host role.
- A **Group Film**'s access, withdrawal and **Event Album** end rules continue to apply to an archived Group Film.
- **Save Developed to Photos** is available after personal reveal or a **Group Film**'s **Reveal**, subject to Photos permission and the Group Film's access rules.
- Save Developed to Photos supports developed photographs and Developed Movies independently of the Save Originals to Photos choice.
- Saving developed media to Photos preserves the selected visual or audiovisual result, not a restorable app Film or its reversible Darkroom edit history, and does not automatically remove the local Film.
- Users are told that device-local Films may be lost without a recoverable device backup, and that saving developed media to Photos preserves exported results rather than the complete app Film.
- Unrevealed original captures remain in private app storage and are never saved to Apple Photos before reveal.
- V1 Films are capture-only: every Exposure and Recorded Clip must be newly captured inside the app using that Film's selected Camera, for personal Films (and Group Films in v2).
- Existing photos or videos cannot be imported from Apple Photos, Files, or another app into a v1 Film or given a Film's Developed Treatment through an import flow.
- Apple Photos integration saves revealed Developed Exports and optional original source captures; it does not import existing media into Films.
- **Save Originals to Photos** is optional and available after personal reveal, subject to Photos permission; a Group Film picture's original never leaves the phone that took it.
- The developed master and reversible Darkroom edit data are retained after source cleanup.
- When original export is chosen, source copies are removed only after saving to Photos succeeds.
- When original export is declined, follow the source-cleanup and disclosure rules in [PRD FR-08](../2026-10-06-film-camera-experience-v1-prd-version-2.0.md#fr-08--personal-local-storage-photos-export-and-source-cleanup) for personal Films.
- The original-export choice is presented at personal Development.
- An **Instant Film** presents the original-export choice once, at the camera, after its last Exposure's print is revealed, for every print still undecided; a choice missed or cancelled there is not presented again, and its owner may make it at any time from the Film (2026-10-26).
- Exported originals are independent copies outside the app's control; Discard and Withdraw cannot recall copies exported by others.

- A **Film** uses exactly one **Camera**.
- V1 supports rear-facing capture and **Selfie Capture** in personal Photo and Movie Films (and Group Films, which are photo only, in v2).
- Choosing the phone's front or rear lens does not replace the selected **Camera**, undo **Camera Lock**, add capture capacity, or bypass **Development** or a **Reveal**.
- Front/rear switching is available only between **Exposures** or between **Recorded Clips**, never during capture or active recording.
- **Selfie Capture** uses a mirrored live **Viewfinder** for framing, but its developed photos and movies are unmirrored.
- Capture controls must belong to the selected **Camera** and be genuinely supported by the active phone lens; unsupported controls are hidden with a brief explanation rather than presented as nonfunctional controls.
- Hardware-aware control availability does not change the **Film**'s framing, capacity, **Developed Treatment**, or **Reveal Rule**.
- Each **Camera** provides a **Viewfinder** appropriate to its Historical Format.
- The shooting screen keeps its portrait layout in every hold, so a **Viewfinder** keeps its size and place; held on its side the phone shows a landscape picture in it, and only the screen's words and icons turn to read upright. Its top bar stays above the **Viewfinder** in every hold, Done and the count turning in place, and the Camera's name is hidden while the phone is on its side. The photo is saved, and a **Recorded Clip** keeps, the orientation the phone was held in.
- A **Viewfinder** may show framing, aspect ratio, focus behavior, flash state, exposure guidance, or period-appropriate overlays, but not the developed result: final grain, color variation, halation, flicker, frame unsteadiness, dust, or edge softening.
- Each **Camera** is identified by a descriptive **Historical Format** rather than an invented brand or exact manufacturer model.
- The Camera catalog prioritizes nostalgic and behaviorally distinct **Historical Formats**, not literal historical sales rank or cosmetically different treatments.
- Each **Camera** has one **Format Reference**, and its **Developed Treatment** is judged against that original as it performed when new; the Camera is still identified to users only by its descriptive **Historical Format** ([ADR 0015](../adr/0015-each-camera-is-judged-against-one-named-format-reference.md)).
- The **Format Reference** for the Instant is the original 1970s Polaroid integral print, and for the Disposable it is the Kodak Fun Saver 35mm single-use camera with flash, loaded with 800-speed color film.
- The **Format Reference** for the 6×6 is a Hasselblad 500C with its 80mm lens, loaded with Kodak Portra 400 for the color **Film Stock** and Kodak Tri-X 400 for the black-and-white **Film Stock**.
- The **Format Reference** for the 16mm is the Bolex H16 Reflex, loaded with Kodak Vision3 250D color negative film for the color **Film Stock** and Eastman Double-X for the black-and-white **Film Stock**.
- The **Format Reference** for the Super 8 is the Kodak Instamatic M4, the automatic-exposure model, loaded with Kodachrome II and running at 18 frames per second.
- The v1 Camera catalog contains only **Analog Cameras**; nostalgic digital Cameras belong to a later release with their own authentic review and editing rules.
- A **Film**'s **Camera** cannot be replaced after **Load Film**, including during capture or after Development.
- A **Film** has one editable **Film Title** and one system-derived **Capture Date Range**.
- Personal Film setup offers a suggested Camera-and-roll-number **Film Title**, such as "Disposable — Roll #03"; the user may keep it or choose their own title without being required to enter a custom name.
- A personal owner or Group Host may change the Film Title after **Load Film**, including after Development; renaming never changes the selected Camera, capture capacity, chronology, or Reveal Rule.
- A **Photo Film** has exactly one **Exposure Limit** and contains zero or more **Exposures**.
- A **Movie Film** has exactly one **Duration Limit** and contains one or more recorded clips when complete.
- V1 **Movie Films** support both portrait and landscape capture in personal Films, including **Selfie Capture**; landscape capture is not mandatory.
- A **Movie Film** may mix portrait and landscape **Recorded Clips**; users may change capture orientation between clips.
- Each **Recorded Clip** keeps the capture orientation selected when recording begins until that recording stops.
- Each **Movie Film** has one **Movie Orientation** chosen at setup by its owner.
- **Movie Orientation** is irreversibly locked before the first recording begins.
- Movie capture and presentation retain the selected **Camera**'s native frame proportions, rotated for portrait rather than replaced with modern widescreen proportions; a 4:3 Camera uses 4:3 landscape or 3:4 portrait, not 9:16.
- The **Developed Movie** uses that Movie Orientation throughout, fitting opposite-orientation clips within its frame with borders rather than cropping or stretching them.
- Each **Movie Camera** provides one fixed Camera-defined **Duration Limit** in v1; the user does not select a different capacity.
- A **Movie Film** consumes its **Duration Limit** only while actively recording; paused time consumes nothing.
- An interruption such as a call, screen lock, or leaving the app ends the current **Recorded Clip**; recoverable footage is saved as a completed clip, only its successfully saved duration consumes the Film's recording time, and it remains hidden under the Film's existing reveal rules.
- Recording never resumes automatically after an interruption; the user must explicitly start a new **Recorded Clip**, subject to the existing capacity rules.
- A personal **Movie Film** exhausts its capacity when the combined duration of its **Recorded Clips** reaches its Duration Limit.
- Developing a **Movie Film** produces exactly one **Developed Movie**.
- Each Recorded Clip produces one **Developed Clip**, retained independently of the assembled Developed Movie after original source cleanup.
- A **Developed Movie** orders every **Recorded Clip** chronologically and preserves each start/stop boundary as a cut.
- A **Movie Film** is not a reorderable editing timeline.
- Both v1 Movie Cameras capture **Live Audio** on a Film loaded with the app build that adds it or a later one, whose locked Camera package records that the Film has sound, and ask for microphone permission the first time a movie Camera opens; while the microphone is declined or turned off they record silent **Recorded Clips**, and once it is allowed the next clips record sound, so such a Film's **Developed Movie** can mix silent clips and clips with sound and nothing is blocked.
- A Movie Film loaded with an earlier build stays silent throughout, whatever the date it was loaded, because its locked Camera package records no sound, and the rule that a **Developed Movie** never mixes sound and silent clips holds only for such a Film.
- A **Developed Movie**'s sound is its **Live Audio**, one built-in **Soundtrack** in its place, or silence; choosing a Soundtrack or silence never discards the Live Audio, and the choice can be changed back without repeating Development.
- Adding a **Soundtrack** does not permit trimming, reordering, voice-over, or arbitrary music import.
- A personal **Roll Film** becomes a Completed Film when its full Exposure Limit is consumed or its owner performs **Finish & Develop Early**.
- Finish & Develop Early permanently wastes every remaining Exposure and requires an **Early Development Warning**.
- A personal **Movie Film** becomes a Completed Film when its full Duration Limit is consumed or its owner performs **Stop & Develop Early**.
- Stop & Develop Early permanently wastes all remaining recording time and requires an **Early Development Warning**.
- Each **Camera** defines exactly one **Reveal Rule** that reflects its Historical Format.
- A **Roll Film** and **Movie Film** may be developed only after becoming a **Completed Film**; its saved captures may be prepared before that.
- Development of a completed **Roll Film** or **Movie Film** begins only when the user explicitly chooses to develop, then reveals it after a brief ritual without an artificial waiting period; what the app does before then is to prepare saved captures, which shows nothing and reveals nothing.
- An **Instant Film** develops and reveals each Exposure individually after capture, even while the Film remains unfinished.
- In v1 the Instant is available only for personal Films; in v2 a **Host** may choose it for a **Group Film**.
- Captures cannot be previewed or reviewed before their Camera's **Reveal Rule** reveals them.
- Individual capture deletion before reveal is prohibited; **Withdraw Before Reveal** permits bulk removal of a **Guest**'s own Group Film pictures, while **Delete Film** permits removal of an entire personal Film without preview.
- A revealed capture may be **Discarded**, but its consumed capacity is never restored.
- After a Movie Discard, the app rebuilds the Developed Movie from the remaining unchanged Developed Clips in their original order; rebuilding does not repeat Development or regenerate any Developed Treatment.
- App-controlled movie versions containing a Discarded or Withdrawn clip are retired from viewing and export; copies already exported outside the app cannot be recalled.
- A discarded Instant Exposure remains a used frame in its Instant Film pack.
- A developed Instant Exposure is the whole print: its square picture on a white card, shown and exported together everywhere, including **Save Developed to Photos**; the card is never an optional frame.
- Discard creates a **Discarded Frame** in the developed Film while permanently removing the underlying private media.
- **Group Films (v2).** The rules below state the v2 PRD of 2026-11-22; the parked Group rules they replace are kept verbatim in the section "Superseded by the v2 PRD - the parked Group design".
- A **Group Film** has exactly one **Host**, the **Account** that created it, for its whole life, with no co-host, handover or replacement, even after the Host deletes their Account.
- Only hosting needs an **Account**; joining, shooting, saving and every personal Film action never ask anyone to sign in, and an Account is for people 16 or over.
- Hosting needs no **Subscription**; the Host pays for the event's **Rolls** from their **Roll Balance**.
- **Free Rolls** are given once ever per **Account**, both the small amount for everyone and a Subscription's larger amount; Subscription Rolls already credited stay if the Subscription lapses.
- A **Host** buys **Rolls** only in **Roll Packs**; an event larger than the largest pack takes more than one, and Rolls left over stay in the **Roll Balance**.
- **Test Purchases** add at most 200 Rolls to one **Account** in all, and **Free Rolls** do not count toward the limit; while the server accepts nothing but Test Purchases, a Roll Pack that no longer fits is not offered.
- Start a Film offers Personal or Group, with Personal selected by default.
- The Host picks one **Camera** for a Group Film from the Disposable, the 6×6 and the Instant, and on the 6×6 the **Film Stock**, for everyone; the Super 8 and the 16mm are not offered, and no Group Film records video.
- The Host must give a Group Film a **Film Title** before **Load Film** and may change it until the **Event Album** ends.
- The Host's **Load Film** confirmation performs the **Camera Lock** and issues the **Join Code** at once; nobody can join before it.
- The Host may set a later **Start Time**, before which nobody can join or shoot; shooting lasts at most 7 days from the opening, at Load Film or the Start Time.
- Before the Start Time the Host may already add Rolls, **Pause Joining** and resume it, and **Replace Join Code** behind the same warning; a pause made then holds when the Group Film opens.
- Each Group Film camera behaves, looks and develops as it does in a personal Film, with the Camera package and Developed Treatment version current at Load Film.
- A **Join Code** lasts the event's whole life; the Host may **Pause Joining** and resume it, and may **Replace Join Code** only behind a warning that printed copies stop working.
- Joining needs an iPhone on iOS 26 or later, in the **Mini-app** or the full app; nobody shoots in a browser, on Android or anywhere else, and anyone who cannot join is told why on the **Join Page**.
- Opening a Join Code joins nobody: the **Guest** confirms the **Join Confirmation**, gives a **Guest Name** and takes one **Roll**, with no Host approval and no sign-in.
- A Guest's place, Roll and pictures belong to a **Guest Identity** on their phone; a Guest may **Claim Guest Identity** by signing in in the full app, which keeps both places where the Account already has one in the same Group Film, and an unsigned Guest who loses or replaces their phone loses their place with no recovery.
- Each Guest takes exactly one **Roll**: the event Camera's normal **Exposure Limit**, 27 on the Disposable, 12 on the 6×6 and 10 on the Instant; a Guest's exposures are theirs alone, with no shared pool.
- The Host may shoot in their own Group Film by taking one of its Rolls, like any Guest.
- A Group Film has at most 200 Rolls; the Host sets Rolls aside from the **Roll Balance** and can add more until the End Time, before the Start Time included.
- A Roll is used only when a Guest takes it; at the **End Time** every Roll no Guest took returns to the Host's Roll Balance, and a Roll a Guest took stays used however many exposures they shoot.
- Joining or shooting in a Group Film never starts, uses or blocks the iPhone's **Trial Film**.
- Every Group Film picture is newly captured in the Mini-app or the full app with the event's Camera; nothing is imported.
- A Guest can shoot with no connection after joining; shooting stops at the End Time.
- Each picture is developed on the phone that took it, by the same **Development** as a personal Film; there is no server-side Development.
- Only the finished, developed picture is uploaded, once it has passed the **Picture Check**, and it stays **Sealed** until the **Reveal**; the original never leaves the phone, and there is no **Save Originals to Photos** for Group Film pictures.
- A picture **Held Back** uses its Exposure and is never sent, by any choice of its shooter or the **Host**, whose own pictures pass the same **Picture Check**; its shooter sees it after the **Reveal**, or at once as an Instant print, and can save it to Photos or delete it.
- A picture Held Back leaves its phone when its shooter deletes it, and with the shooter's other pictures of that Group Film on **Withdraw Before Reveal**, **Remove Guest**, deletion or the Event Album's end.
- A picture stays on its phone until the server confirms it has it whole; an Instant print's developed copy stays on its shooter's phone until the Reveal, while its original is deleted on confirmation like any other.
- A Disposable or 6×6 picture is Sealed even from its shooter; an Instant print develops for its shooter at once, as in a personal **Instant Film**, stays viewable on the shooter's phone until the Reveal, and others see it at the Reveal; the server returns nothing to anyone before the Reveal.
- At the **End Time** plus the **Reveal Delay**, or at once on **End Early**, the Group Film reveals itself automatically: nobody, the Host included, sees a picture before it, and nobody starts or holds it back.
- The Host may **End Early**, which makes now the End Time and reveals the Group Film at once, without the Reveal Delay.
- Running out of Rolls or every Guest finishing never reveals anything; only the scheduled Reveal, or End Early, does.
- A picture taken before the End Time that reaches the server after the Reveal joins the **Event Album** when it arrives, until the Event Album ends, in its place by capture time.
- After the Reveal every **Member** sees every picture, a Guest who used **Leave Film** included; this is one fixed rule.
- Any Member may save any picture, or the whole Event Album, to Photos with no Account; saved copies are outside Immersia's control.
- A Group Film picture has no **Darkroom** and no **Basic Edits** in v2.
- Each picture carries its shooter's **Guest Name** as **Contributor Attribution**, shown only in its details and never printed on the image.
- The Event Album shows every picture in capture order, with a numbered **Discarded Frame** where a picture was withdrawn or removed.
- After the Reveal the Host may switch on the **Web Album**, which is off unless the Host turns it on and goes off when the Host switches it off.
- The Event Album and the Web Album are kept 12 months after the Reveal, with a warning before they end, and then removed.
- Before the Reveal a Guest may **Withdraw Before Reveal**, removing all their own pictures in one step, unseen, for good, with no exposure returned; pictures still waiting on their phone never upload.
- After the Reveal a Guest may **Withdraw** any of their own pictures, one at a time, for everyone, with no exposure returned.
- After the Reveal the Host may **Discard** any picture for everyone; the Host can never edit, crop, caption or reorder another person's picture.
- The Host may **Remove Guest**, which ends that Guest's shooting and access to the Group Film for good and removes every picture they took in it, for everyone, including pictures still waiting on their phone and the Instant prints it keeps.
- Immersia's support may **Block** a person from every Group Film: they cannot host, join, shoot or open an Event Album, while the events they host run on, their pictures stay, and their personal Films and Subscription are unaffected.
- A Guest may **Leave Film**, which ends their shooting while their Roll stays used and their pictures stay; they still see the Event Album after the Reveal and may rejoin while the Group Film is open.
- After the Reveal a Guest may **Report Capture**; the report reaches the Host and Immersia's support address and removes nothing by itself.
- The Host may **Delete Event** after a warning, removing the whole Group Film and every picture in it for everyone.
- **Delete Account** removes that person's own pictures from every Group Film; a deleted Host's Group Films still run to their Reveal and stay available to their Guests for the 12 months, with nobody able to change their settings.
- The one push alert is the **Reveal Notification**, sent at the Reveal to Members with the full app; Mini-app Guests come back through the same link and are invited to install the full app.
- Personal Films never leave the iPhone; Group Film pictures are stored on Immersia's server; nothing is used for advertising or tracking.
- V1 offers one all-inclusive Subscription with no feature or Camera tiers.
- An active Subscription permits unlimited personal Film creation with no per-Film charge; in v2 it also brings a larger number of **Free Rolls**, and hosting a Group Film never needs it.
- Personal Film use, including Subscription purchase, capture, Development, Darkroom work, export and the Trial Film, does not require an Account; v1 has no Account or sign-in.
- V1 Trial eligibility and unused-Film replacement are defined in [PRD FR-21](../2026-10-06-film-camera-experience-v1-prd-version-2.0.md#fr-21--one-complete-trial-film).
- The iPhone remembers its Trial entitlement in the Keychain, which normally survives deleting and reinstalling the app (to be confirmed on iOS 26 by an early device check); the record is bound to the physical device and does not come back through a device-backup restore.
- **Trial Activation** is starting the Trial Film on the phone; it involves no server and does not consume eligibility, and it never needs connectivity (DEC-15).
- After Trial Activation, Trial Film capture may continue without connectivity.
- For device-bound consumption and Keychain-write rules, including the distinction from restored Film rights, see [PRD FR-21](../2026-10-06-film-camera-experience-v1-prd-version-2.0.md#fr-21--one-complete-trial-film).
- Failed captures that do not save successfully do not consume Trial Film eligibility.
- The current iPhone's entitlement can have at most one Trial Film initiated from it at a time; a Trial Film with no successfully saved captures may be deleted without any cancellation step, and deleting it does not consume eligibility.
- [ADR 0012](../adr/0012-v1-trial-is-one-film-per-iphone-with-no-accounts.md) records the accepted cost of granting an entitlement per physical iPhone.
- After a backup is restored onto a new phone, a Trial Film with captures keeps capturing its remaining capacity, and a started Trial Film with no captures stays usable as a Trial Film; either coexists with the restored phone's own entitlement without consuming or blocking it, and the phone's Trial record remains separate (DEC-16).
- Restoring an older device backup can bring back app data removed after that backup, including discarded media or a deleted whole Film; this is accepted and disclosed in the privacy copy and Delete Film warning, and the app keeps no removal log (DEC-17).
- Abandoning, deleting, or Discarding a Trial Film after its first successfully saved capture never restores Trial Film eligibility.
- Every v1 Camera is available for the Trial Film.
- A developed Trial Film remains available permanently; starting another personal Film after Trial Film eligibility is consumed requires a Subscription.
- Joining or capturing in a Group Film does not consume the Trial Film entitlement.
- Subscription expiration never removes access to existing Films.
- After expiration, existing personal Films may be completed and developed, and a **Group Film** never depended on a Subscription.
- A user with an expired Subscription cannot create a new personal Film until the Subscription is renewed; hosting a **Group Film** never needs a Subscription.
- Personal Films support capture without connectivity, including a Trial Film and its start (DEC-15).
- Revealed personal Films remain viewable without connectivity; offline access never bypasses their Camera's Reveal Rule.
- Development assigns each capture one **Developed Treatment** that cannot be regenerated or rerolled in v1.
- If Development is interrupted, including by app closure, it can resume as the same Development while preserving saved captures and every already-assigned **Developed Treatment**; the interruption itself never erases captures or rerolls their look.
- Affected unfinished results remain hidden until their Development completes under the existing **Reveal Rule**; resuming does not reseal previously revealed Instant Exposures or restore content removed through existing privacy actions.
- A **Developed Treatment** may include **Authentic Imperfections**, but random Development effects must not make an otherwise valid capture completely unusable.
- A **Developed Treatment** shows its **Historical Format** as freshly processed in its era, not as surviving prints or reels look decades later; fading, yellowing, dye shift, and wear from storage or repeated projection are not **Authentic Imperfections** ([ADR 0013](../adr/0013-developed-treatments-show-the-medium-fresh-not-aged.md)).
- Severe failures may result from authentic capture conditions such as darkness, motion, an obstructed lens, or incorrect manual exposure.
- The Disposable has no exposure control: bright light sets its exposure, so a sunny sky keeps its color, while a dimmer scene gets one fixed exposure, so scene brightness and flash use decide how the Exposure develops, a dim scene without flash develops dark and grainy, and flash lights only nearby subjects.
- The Instant offers the same optional flash and sets exposure automatically, so its **Viewfinder** shows no low-light cue; an Exposure the flash lit develops with a flash snapshot's light, the subject in the middle lit clearly brighter and the background falling away dark, on the picture and never on the white card, except on an Instant Film loaded before that look, whose flash fires but whose prints develop without it.
- The Disposable's **Developed Treatment** adds no light leaks, red-eye, or dust and scratches.
- The Super 8's **Authentic Imperfections** are an unsteady frame, brightness flicker, and dust and hair in the gate, each present from capture or first showing rather than from age.
- The 16mm's **Authentic Imperfections** are visible grain, minor jitter and weave, and soft focus with vignetting toward the edges; it has no brightness flicker and no dust or hair in the gate.
- The 16mm shows highlight halation on both **Film Stocks**: a neutral glow in black-and-white and a red glow in color; the red glow is a deliberate departure from its color **Format Reference**, whose anti-halation backing prevents it.
- A 16mm **Recorded Clip** has no per-clip limit and may run for the whole **Duration Limit**; the spring-wound run time of its **Format Reference** is deliberately not reproduced.
- The 16mm's color **Film Stock** keeps a fixed daylight color balance: daylight develops neutral, warm indoor light develops orange, and Development does not correct it.
- The 6×6's **Viewfinder** shows the scene the normal way, not reversed; its developed Exposures are never reversed, and **Selfie Capture** keeps its mirrored Viewfinder.
- The rear camera of the 6×6, the Super 8 and the 16mm offers a **Zoom Step** for each lens the phone has, and a native sensor-crop **Zoom Step** only where the phone's camera reports one; the **Zoom Dial** and a pinch on the **Viewfinder** reach every **Capture Zoom** between the steps and past the longest one. The **Capture Zoom** changes between **Exposures** and while a **Recorded Clip** records, starts at 1x each time the camera opens, and is never stored with a **Film**; the Disposable, the Instant and every front camera keep their single lens.
- The 6×6's focus is optical only: its **Developed Treatment** never synthesizes background blur, so depth of field is whatever the device lens produced at capture.
- The Disposable's **Viewfinder** shows a live low-light cue advising flash when the scene is too dim for the fixed exposure it gets; the cue is exposure guidance and never previews the developed result.
- The **Darkroom** may change how a Developed Treatment prints within analog constraints but cannot replace it.
- V1 **Basic Edits** apply only to Photo Films, including personal Exposures (Group Film pictures have none in v2); Movie Films have no Darkroom or post-Development Basic Edits.
- A Developed Movie retains its fixed Developed Treatment and chronological cuts; permitted Discard, Developed Export, and the Movie's sound choice remain separate actions, not Movie Darkroom editing.
- A developed **Exposure** may receive its own **Basic Edits** independently of every other Exposure in the Film.
- Developed Exposures from every Photo Camera are eligible for the **Darkroom**, including Instant prints; the original developed print is preserved, and Reset returns to it.
- Each developed Instant Exposure carries a slight variation in color and density of its own, assigned once at Development, so no two prints are identical; the Instant adds no uneven-chemistry or spread flaws.
- The **Darkroom** offers no crop and no straightening for an Instant print, only **Adjust**'s quarter turns, which turn the whole print, white card included; its square picture and white card always stay whole, and every other Basic Edit reaches the picture only.
- Instant prints are one of two stated exceptions to the physical-technique test for **Basic Edits**: they receive the same Basic Edits as other color Exposures, except crop and straightening, even though an instant print has no darkroom printing stage.
- **Basic Edits** cannot replace the vintage treatment chosen when the **Film** began.
- **Basic Edits** are non-destructive and can always be reset to the original developed result.
- The **Darkroom** never alters or replaces the preserved original developed result.
- The **Darkroom** exposes only controls corresponding to techniques physically possible in analog darkroom printing or processing, with two stated exceptions: the Instant print's Basic Edits, and Saturation ([ADR 0022](../adr/0022-saturation-is-a-stated-exception-to-the-darkrooms-physical-technique-test.md)).
- Digital-only content manipulation is outside the **Darkroom** boundary.
- The **Darkroom** offers a Saturation control on color prints only, as a stated exception (2026-10-26; until then it offered none); it never takes a print to gray, so it cannot stand in for the black-and-white **Film Stock**.
- **Adjust** turns a print a quarter turn and straightens it the way the paper is turned and the easel tilted, and **Vignette** burns in or dodges a print's edges; both pass the physical-technique test.
- **Adjust** crops any rectangle of a print, as an easel's blades do, in the print's own shape, freeform, square, 4:3 or 3:2, every shape but square and freeform either sideways or upright; a 6×6 print's crop stays square; it offers no flip and no perspective correction.
- Color Films may use physical-printing equivalents such as color filtration or color balance, and every Photo Film, color or black-and-white, may use contrast grades; only black-and-white Films may use chemical toning.
- Contrast grades adjust a print's contrast in the **Darkroom**; each Camera's own developed contrast is set by its **Developed Treatment**, which the user cannot change.
- In v1 the only black-and-white Photo Films, and so the only Films that may use chemical toning, are 6×6 Films loaded with the black-and-white **Film Stock**.
- A user may keep multiple **Unfinished Films** and resume any of them later.
- Starting or resuming another **Film** does not reveal the captures in an **Unfinished Film**.

## Deferred to v2 - Account rules

> **2026-11-22.** The v2 PRD defines Accounts anew (see **Account** and **Delete Account** above) and keeps the per-iPhone Trial ([ADR 0028](../adr/0028-hosts-sign-in-with-apple-google-or-email-through-clerk.md)), so the Account-scoped Trial, Trial Activation as a server reservation, Cancel Unused Trial and Deletion Pending below do not return; they stay as history.
>
> **Deferred to v2 (version 1.2, 2026-09-30).**
> By captain decision, v1 has no server, Account, sign-in or Account deletion flow, and the Trial is one Film per iPhone.
> The rules below are the version 1.1 wording that applied to Accounts, kept verbatim because v2 needs them when Groups bring Accounts back.
> They are not v1 requirements; where the text says "v1", read the first release that has Accounts.

### Terms as in version 1.1

**Account**:
A persistent identity authenticated through Apple or Google that tracks Trial Film eligibility and enables Group Film hosting and persistent participation.
_Avoid_: Guest identity, display name, role-specific account, device-based trial identity

**Trial Film**:
The one free personal Film available per Account to a non-subscriber using either one Photo Camera or one Movie Camera.
_Avoid_: One free capture, per-device trial, separate photo and movie trials, temporary developed media

**Trial Activation**:
The online reservation of an Account's unused Trial Film eligibility for one Film on one device without consuming it before the first successfully saved capture.
_Avoid_: Trial consumption, per-device free trial, continuous connectivity requirement

**Cancel Unused Trial**:
The connected action on the original activating device that ends a Trial Activation with no successfully saved captures and releases the Account's reserved trial eligibility.
_Avoid_: Refund used trial, offline reset, replacement of lost captured media

### Delete Account and Trial preservation rules as in version 1.1

- Account-independent paid personal Films are preserved when the user performs **Delete Account** or **Delete Guest Identity**, including their local Film details, retained captures, developed masters, and reversible Darkroom edits.
- A **Trial Film** with at least one successfully saved Exposure or Recorded Clip also survives **Delete Account** as a device-local personal Film, with its deleted Account linkage removed.
- A preserved captured Trial Film may continue capturing within its remaining original capacity, complete Development, and retain its existing local media and reversible Darkroom edits without the deleted Account.
- Preserving a captured Trial Film does not replace its Camera, reset its capacity, or bypass its existing Reveal Rule; Account deletion never automatically Develops or reveals its captures.
- As part of **Delete Account**, a **Trial Activation** with zero successfully saved captures is canceled rather than preserved as an account-free capture entitlement; its empty Trial Film can no longer capture under that activation.
- Canceling an unused Trial Activation during Account deletion does not erase a Trial Film that already contains successfully saved captures; that Film retains its existing local-preservation rules.
- Identity deletion does not Develop or reveal those preserved personal Films, change their capacity or selected Camera, or remove copies already exported to Photos or elsewhere.
- Removing a preserved personal Film, including a captured Trial Film, remains a separate **Delete Film** action with its existing warning and explicit confirmation; preservation of that Film does not preserve the deleted identity or its Group Film contributions.

### Delete Account and Deletion Pending rules as in version 1.1

- **Delete Account** applies the same contribution-removal rule to every Account holder, whether they are a Host, another Participant, or have previously left or been removed from a Group Film.
- Account deletion removes all that Account's Group Film contributions across hosted and joined Films, sealed or revealed, including contributions captured under any **Guest Identity** claimed by the Account.
- It removes the Account's identifying details and **Contributor Attribution**, together with its app-controlled source media, developed results, and Private Prints; numbered metadata-only Discarded Frame placeholders contain no identifying attribution.
- Account deletion follows existing privacy-removal rules: it offers no preview of sealed captures, restores no consumed capacity or contributed Camera load slot, prevents delayed uploads from restoring deleted contributions, and rebuilds affected Developed Movies from surviving unchanged Developed Clips without repeating Development.
- Deleting a non-Host Account does not delete other contributors' media, close their Group Films, stop other Participants' capture, or automatically Develop or Release those Films; copies already exported outside the app cannot be recalled.
- V1 **Delete Account** and **Delete Guest Identity** require connectivity to submit the deletion request; offline users must reconnect rather than treating local identity removal as completed deletion.
- Before Account or Guest Identity deletion, subscribed users see a clear warning that identity deletion does not cancel their Apple Subscription and that billing continues unless the Subscription is canceled separately.
- The deletion flow offers **Manage Subscription** so the user can manage or cancel renewal separately from deleting their identity.
- Users may proceed with immediate identity-deletion submission without opening Manage Subscription, canceling first, or waiting for Subscription expiration; removal remains subject to the existing Deletion Pending and confirmation rules.
- An accepted request is shown as **Deletion Pending** until removal of the requested identity, identifying details, and covered app-controlled Group contributions is confirmed complete.
- As soon as an Account or Guest deletion request is accepted, every covered Group contribution becomes unavailable for in-app viewing and export while permanent removal continues, including retained originals, developed results, Private Prints, and cached app-controlled copies.
- Any assembled **Developed Movie** version containing those contributions is immediately unavailable for in-app playback or export; existing privacy-removal rules allow a rebuilt version containing only surviving unchanged Developed Clips.
- The immediate privacy block does not remove or alter another contributor's captures, reveal sealed media, or recall copies already exported outside the app.
- Covered contributions remain unavailable throughout Deletion Pending, including interrupted or delayed cleanup; blocking access alone is not confirmation of permanent deletion.
- While an Account or Guest Identity is in **Deletion Pending**, that identity cannot join a Group Film, begin a new Group Exposure or Recorded Clip, or use **Add Shared Exposures**.
- **Claim Guest Identity** and other identity linking involving an identity in Deletion Pending are blocked, so pending deletion cannot be bypassed by moving its contributions to another identity.
- These pending-deletion restrictions apply to the deleting identity and do not block other Participants' activity; the existing rule disabling joining and capture for a deleting Host's hosted Group Films remains a separate exception.
- Deletion success is never reported merely because the request was submitted or the user was signed out; the covered contributions must no longer be available for in-app viewing or export, and their permanent removal must be confirmed.
- A loss of connectivity or an unconfirmed removal does not become a successful deletion; the app continues to distinguish pending removal from confirmed completion.

### Account-scoped Trial rules as in version 1.1

- A non-subscriber with an Account may use exactly one **Trial Film**, choosing either Photo or Movie.
- Trial Film eligibility is tied to the Account across devices and app reinstalls, not separately granted per device; this entitlement does not provide cloud backup or recovery of device-local Trial Film media.
- Starting a Trial Film requires connectivity for **Trial Activation**, which reserves the Account's trial for exactly one Film on exactly one device.
- An Account cannot activate a second Trial Film on another device while its trial is reserved or consumed.
- After Trial Activation, Trial Film capture may continue without connectivity; activation alone does not consume the entitlement.
- Trial Film eligibility is consumed at the first successfully saved Exposure or Recorded Clip, not during Camera browsing or empty Film setup.
- Failed captures that do not save successfully do not consume Trial Film eligibility.
- Before its first successfully saved capture, a Trial Film may be ended through **Cancel Unused Trial** only on its original activating device while connected.
- **Delete Film** for an activated Trial Film with no successfully saved captures first completes **Cancel Unused Trial** on the original device while connected, releasing the reserved trial eligibility before removing the local Film.
- If cancellation cannot be confirmed, the unused Trial Film is not deleted; the user must reconnect and complete cancellation before deletion can proceed.
- Cancel Unused Trial ends the original activation before releasing the Account's reservation; the canceled Film cannot capture without a new Trial Activation.
- After Cancel Unused Trial, the Account may activate a new Trial Film; it never gains two simultaneous active trials.
- While its Account exists, an unresolved Trial Activation remains reserved until its original device confirms a successfully saved capture or performs Cancel Unused Trial; v1 never expires or replaces that activation automatically, while explicit Account deletion cancels an unused activation.
- If the original activating device becomes inaccessible, the Account cannot automatically obtain a replacement trial even when it is unknown whether an offline capture occurred.
- Trial Activation includes a clear warning that the trial is reserved to the original device and cannot be automatically recovered or replaced if that device becomes inaccessible.

### Other version 1.1 statements replaced in version 1.2

- Signing into an Account does not add personal Film cloud backup or cross-device sync in v1.
- The owner may **Delete Film** for an entire personal Photo or Movie Film, unfinished or revealed, only after a clear warning and explicit confirmation; ending an activated unused Trial Film remains subject to the existing **Cancel Unused Trial** restrictions.
- Paid personal Film use, including Subscription purchase, capture, Development, Darkroom work, and export, does not require a separate app Account.
- Apple or Google Account authentication is required before creating a Trial Film, hosting a Group Film, or contributing a Subscriber Load; joining a Group Film as a Guest Identity remains account-free.
- Personal Films support capture without connectivity; a Trial Film requires online Trial Activation before its first capture.

- Camera Preview could be mistaken for a Host-only feature or a free captured-media trial — resolved: curated samples are available to anyone browsing a new Film before sign-in or activation, without a live filter preview, captured-media reveal, or Trial entitlement use.
- Optional personal-use sign-in conflicted with enforcing a single free Trial Film — resolved: Trial creation and activation require an Account and account-scoped eligibility, but a captured Trial Film may be preserved and finished locally after Account deletion; paid personal use may remain account-free, and Group Film guest entry is unchanged.

## Deferred to v2 - Darkroom Dodge/Burn

> **Deferred to v2 (2026-10-26).**
> By captain decision, the v1 **Darkroom** has no Dodge/Burn tool ([ADR 0023](../adr/0023-dodge-and-burn-are-deferred-to-v2.md)).
> The term and rule below are kept as they stood so v2 can take them up; they are not v1 rules.
> On 2026-11-22 the v2 PRD left Dodge/Burn out: it stays parked beyond v2.
> A v1 print saved with Dodge/Burn strokes before the app build that removes the tool keeps printing as saved, and Reset to Original clears them.

**Dodge/Burn**:
A local Darkroom adjustment that selectively withholds or adds print exposure to part of one developed **Exposure**.
_Avoid_: Retouch brush, object removal

- The **Darkroom** includes reversible **Dodge/Burn** adjustments.

## Superseded by the v2 PRD - the parked Group design

> **Superseded (2026-11-22).**
> The [v2 PRD](../2026-11-22-film-camera-experience-v2-prd.md) and ADRs 0025 to 0033 overtake the parked Group design.
> The terms and rules below are the ones that design used, moved here verbatim from the Language and Relationships sections so the history stays readable; they are not v1 or v2 rules.
> "v1" inside them means the version 1.0 baseline that included Groups.

### Terms as they stood before 2026-11-22

**Group Film**:
A Host-named event and shared Film captured collaboratively by Participants using their own devices.
_Avoid_: Event container, folder of multiple Films

**Host**:
The Account-authenticated creator who alone holds a Group Film's non-transferable hosting authority in v1.
_Avoid_: Owner, admin, organizer

**Participant**:
A person who joins a Group Film on their own device and captures within the access granted by its Host.
_Avoid_: Guest Photographer, account member

**Member Limit**:
The maximum number of active people in one Group Film, counting its Host and Participants together.
_Avoid_: Exposure Limit, Camera load limit, simultaneous recorder count

**Camera Load Limit**:
The maximum number of full Camera loads contributed to one Photo Group Film over its entire lifetime, including its Host Load.
_Avoid_: Member Limit, remaining Exposure count, monthly load allowance

**Join Code**:
A revocable code or QR representation that permits confirmed entry into one open Group Film without individual Host approval and becomes invalid when the Host closes the Group Film or deletes their Account.
_Avoid_: Album link, account password

**Join Film**:
The flow in which a Participant uses a Join Code in the installed iOS app on their own device to enter and capture into a Group Film.
_Avoid_: Give Camera, device handoff, browser capture, Android capture

**Join Confirmation**:
The required Participant confirmation of a Group Film's title, selected Camera, and sharing rules before joining through its Join Code.
_Avoid_: Host approval, Camera Lock, Add Shared Exposures, capture preview

**Leave Film**:
The voluntary departure of a non-Host **Participant** from a **Group Film**, ending capture and general album access while preserving existing contributions and their withdrawal rights.
_Avoid_: Archive Film, Withdraw, Remove Participant, Close Group Film

**Group Duration Pool**:
The single Camera-defined recording-time budget shared by all Participants in a Movie Group Film.
_Avoid_: Per-Participant duration allowance, subscriber-added recording time

**Recording Turn**:
The exclusive use of a Movie Group Film's Camera by one Participant for one Recorded Clip.
_Avoid_: Simultaneous recording, personal recording allowance

**Host Load**:
The subscribed Host's one full Exposure Limit of the selected Photo Camera that creates the initial Group Exposure Pool.
_Avoid_: Free event capacity, Host reload, per-Participant allowance

**Subscriber Load**:
One full, event-scoped Exposure Limit of the Host-selected Photo Camera contributed by an eligible subscribed Participant to a Photo Group Film's Group Exposure Pool.
_Avoid_: Arbitrary exposure count, monthly credit balance, personal reserve

**Add Shared Exposures**:
An eligible subscribed Participant's explicit, confirmed, irreversible choice to contribute their one full Subscriber Load to an open Photo Group Film.
_Avoid_: Add My Camera, automatic upgrade bonus, personal Exposure reserve, reloading an already-contributed Camera

**Group Exposure Pool**:
All Exposures contributed through the Host Load and Subscriber Loads for any Participant in one Photo Group Film to consume first-come, first-served.
_Avoid_: Per-Participant allowance, video duration

**Capacity Pause**:
The open Group Film state in which capture is disabled because its shared exposure or recording-time pool is empty.
_Avoid_: Closed Film, automatic Development

**Close Group Film**:
The irreversible Host action that stops new captures, expires all unused Group Film capacity, invalidates the Join Code, and makes a Group Film complete.
_Avoid_: Closing Time, automatic deadline, Development

**Closure Warning**:
The confirmation shown before Close Group Film when its Group Exposure Pool or Group Duration Pool remains unused, warning that all remaining capacity will be permanently wasted.
_Avoid_: Silent expiration, automatic closure

**Develop Without Missing Captures**:
The explicit Host override available 48 hours after Group Film closure that permanently excludes unresolved uploads and permits Development.
_Avoid_: Automatic upload timeout, silent capture loss

**Private Review**:
The Host-only state after Group Film Development and before Participants can view the developed captures.
_Avoid_: Participant preview, public album

**Release**:
The Host action that ends Private Review and makes a developed Group Film visible to its Participants.
_Avoid_: Development, export, public sharing

**Release Notification**:
An optional text-only alert containing the Film Title and "Your Film is ready" when the Host releases a Group Film.
_Avoid_: Capture reminder, shot-by-shot activity alert, Development completion alert, capture thumbnail

**Private Print**:
A contributor-only, reversibly edited version of their own released Group Exposure that may be exported without changing the shared Film.
_Avoid_: Shared Film edit, replacement developed master, another Participant's edited capture

**Original Export Window**:
The seven days after Group Film Release during which a Participant may save their own original captures to Photos.
_Avoid_: Developed Film expiry, subscription grace period

**Deletion Pending**:
Deferred to v2 with Accounts. An accepted **Delete Account** or **Delete Guest Identity** request whose Group contributions are unavailable in-app while permanent identity and contribution removal remains unconfirmed.
_Avoid_: Deletion complete, sign out, local-only identity removal

**Withdraw Unreleased Captures**:
The irreversible bulk removal of all a Participant's own saved captures from one Group Film before Release, without preview or capacity restoration.
_Avoid_: Selective sealed-frame deletion, pre-reveal review, refund Exposure, reversible hide

**Remove Participant**:
The Host action that permanently blocks a Participant's known identity from capture and general access to that Group Film without erasing their contributions or withdrawal rights.
_Avoid_: Discard contributions, app-wide account ban, revoke Join Code, Leave Film

### Relationships rules as they stood before 2026-11-22

- Group creation (deferred to v2) presents only Group-compatible Cameras; Instant Cameras are not offered as selectable Group options.
- V1 **Delete Film** is personal-only; neither the **Host** nor another **Participant** may delete an entire **Group Film** for everyone, while existing capture withdrawal and Host moderation rights remain unchanged.
- Existing Group Film access checks, online viewing requirements, withdrawal rights, and original-export deadlines continue to apply to archived Films.
- For Group Films, each Participant may export only their own originals during the **Original Export Window**, including when they first return after Release.
- Group Film source captures awaiting an export choice remain private for seven days after Release; at window expiry they are permanently deleted after verifying the developed master is safely stored, regardless of whether an export attempt succeeded.
- Participants are told the export deadline and that unexported originals will be permanently deleted; the developed master and reversible edits remain available after expiry.
- For a silent Movie Group Film, only the Host may choose silence or one built-in Soundtrack during Private Review.
- Release permanently locks that Movie Group Film's Soundtrack choice; Participants cannot select a different soundtrack for the shared movie or its in-app Developed Exports.
- The shared Group Movie and its Developed Exports use the same released Soundtrack choice; reassembly after Discard or Withdraw preserves that choice without blocking the removal of private content.
- Instant Cameras are available only for personal Films in v1 and cannot be selected for a Group Film.
- A **Participant** may **Withdraw** any of their own revealed Group Film captures at any time.
- Before Release, a Participant may choose Withdraw Unreleased Captures while a Group Film is open, closed awaiting Development, or in Private Review; the action does not depend on the Host completing or releasing the Film.
- Withdraw Unreleased Captures removes all of that Participant's already-saved contributions together without offering previews or individual capture selection, permanently removes their app-controlled source and developed media, and retains metadata-only numbered Discarded Frame placeholders.
- Withdraw Unreleased Captures restores no Exposures, recording time, contributed Subscriber Load, or Camera load slot; the Host cannot undo the removal, and delayed uploads cannot restore the removed content.
- A Withdrawn capture is permanently removed for everyone, cannot be restored by the Host, and leaves a **Discarded Frame** placeholder.
- Withdrawing a Movie Group Film's Recorded Clip permanently removes that clip's picture and audio, including its original source if retained and its Developed Clip, and leaves a numbered Discarded Frame placeholder in the chronology.
- A **Guest Identity** may Withdraw or Withdraw Unreleased Captures only for captures created under that same identity.
- An account-free Participant may choose **Delete Guest Identity** to permanently remove that identity and all its contributions across Group Films, whether those contributions are sealed or revealed.
- Delete Guest Identity removes the guest's identifying details, including their display name and Contributor Attribution, together with their app-controlled source media, developed results, and Private Prints; it does not remove another contributor's captures or delete an entire Group Film.
- The guest's removed contributions leave numbered, metadata-only **Discarded Frame** placeholders without identifying attribution; sealed captures are never previewed or revealed by deletion.
- Guest deletion follows existing privacy-removal rules: it restores no consumed Exposures or recording time, delayed uploads cannot restore deleted contributions, and affected Developed Movies are rebuilt from surviving unchanged Developed Clips without repeating Development.
- Delete Guest Identity never automatically Develops or Releases a Film and cannot recall copies already exported outside the app.
- A **Group Film** is created with exactly one **Host** and zero or more other **Participants**; deletion of the Host's Account never assigns a successor.
- V1 fixes the **Host** role to the Group Film's original creating **Account** for the Film's lifetime, with no co-hosts, Host transfers, reassignment, or automatic takeover.
- If the original Host permanently loses Account access, other Participants cannot close, Develop, privately review, or Release an unreleased Group Film in their place; contributors retain their existing withdrawal rights.
- When a Host's **Delete Account** request is accepted, all their hosted Group Films stop accepting new joins and captures, and their Join Codes become invalid.
- Host Account deletion permanently removes the Host's own Group Film contributions and associated app-controlled source media, developed results, and Private Prints, without deleting other contributors' media.
- Removing the Host's contributions uses the existing privacy-removal rules: numbered metadata-only Discarded Frame placeholders preserve chronology, and any affected Developed Movie is rebuilt from surviving unchanged Developed Clips without repeating Development.
- Host Account deletion never automatically Develops or Releases a Group Film; other contributors' unreleased media remains sealed, including media already developed into Private Review.
- Other contributors retain their existing withdrawal rights after Host Account deletion; already released Group Films remain accessible to Participants with current access under the existing online viewing and export rules.
- Every v1 Group Film has a **Member Limit** of 10 active people total: one Host and up to nine other Participants, counting both Accounts and Guest Identities.
- A Group Film at its Member Limit does not admit additional Participants through its Join Code until an existing Participant is removed or chooses **Leave Film**.
- A Group Film is the event itself; there is no separate Event container above it.
- The Host must choose a **Film Title** for a Group Film before **Load Film** or sharing a Join Code; the title remains editable by that Host afterward.
- The Host selects exactly one **Camera** for a Group Film, and every Participant uses that Camera's Viewfinder, capture behavior, and treatment.
- Participants cannot select individual Cameras within a Group Film.
- Before Camera Lock, the Host may inspect a **Camera Preview** for every Group-compatible Camera and change the selection.
- A Group Film cannot accept captures until the Host performs **Camera Lock** through **Load Film**.
- Camera Lock is irreversible for that Group Film.
- A Host must use an **Account** authenticated through Apple or Google.
- A Host must have an active monthly or yearly **Subscription** to create a Group Film.
- Apple or Google Account authentication is a v2 requirement for hosting a Group Film or contributing a Subscriber Load; joining a Group Film as a Guest Identity remains account-free.
- After expiration, existing personal Films may be completed and developed, and existing hosted Group Films may be closed, developed, privately reviewed, and released.
- A user with an expired Subscription cannot create a new personal Film, create a new Group Film, or contribute a new Subscriber Load until the Subscription is renewed, regardless of whether they use an Account.
- A Participant may join without an account using a **Guest Identity** and display name.
- A Participant may optionally **Claim Guest Identity** with an Account without interrupting capture or changing contribution ownership.
- **Join Film** grants a **Participant** capture access to exactly one Group Film through its **Join Code**.
- V1 Join Film requires the installed iOS app; account-free Guest Identity entry does not mean install-free participation.
- Browser capture, Android capture, and App Clip capture are outside the v1 Join Film scope; exported media may still be shared outside the app under the existing export rules.
- Opening or entering a valid **Join Code** presents a brief **Join Confirmation** before membership is granted; the Participant must explicitly confirm **Join Film** rather than being enrolled merely by opening the code.
- Join Confirmation shows the **Film Title**, selected **Camera**, and sharing rules: captures remain hidden from Participants until Host **Release**, the Host privately reviews the developed Film first, and current members may view and export released media under the existing access rules.
- Join Confirmation never displays the Group Film's unrevealed captures or allows the joining Participant to change its Camera.
- A valid Join Code admits an eligible Participant immediately after Join Confirmation without individual Host approval, subject to the Member Limit and permanent removal blocks.
- A Join Code cannot be generated until Camera Lock and all capacity configuration are complete.
- Generating the Join Code makes the fully configured Group Film available to Participants.
- A Host may revoke and replace a Join Code while the Group Film is open without removing existing Participants.
- A Join Code expires automatically when the Host closes its Group Film and also becomes invalid when the Host deletes their Account.
- While the Group Film is open, a Host may **Remove Participant** to stop that Participant's future capture and access.
- V1 Remove Participant permanently blocks the removed **Guest Identity** or **Account** from rejoining that same Group Film, even with a valid current or replacement **Join Code**; the Host cannot reverse the removal or readmit that identity to that Film.
- **Claim Guest Identity** preserves a removal block on the linked Account rather than restoring participation; removal applies to that Group Film, not as an app-wide ban.
- V1 retains account-free Guest joining while accepting that removal blocks apply to known identities, not guaranteed person-level bans; the same person using another device and a new, unlinked **Guest Identity** may not be recognized as previously removed.
- The Host may revoke a leaked **Join Code** to stop further entry through it and deliberately issue a replacement; code revocation does not remove existing Participants or identify the person behind a new Guest Identity.
- Removing a Participant does not erase their existing sealed captures; those remain for Private Review.
- A removed Participant retains the right to Withdraw their own revealed captures and to use Withdraw Unreleased Captures before Release, without regaining general Group Film access.
- A non-Host Participant may voluntarily **Leave Film**, ending future capture and general album access and freeing their active membership slot without erasing their existing contributions.
- A Participant who leaves retains **Withdraw** rights for their own revealed captures and **Withdraw Unreleased Captures** rights before Release, without retaining general Group Film access.
- Leave Film refunds no consumed Exposures or recording time, returns no contributed **Subscriber Load**, and frees no **Camera Load Limit** slot; contributed Exposures remain in the **Group Exposure Pool**.
- A Participant who voluntarily leaves may rejoin the same Group Film through **Join Film** using the same identity and a current valid **Join Code**, only while the Film is open and a **Member Limit** slot is available.
- Voluntary rejoining retains the Participant's existing contribution ownership and Camera-load contribution history; it does not grant a second **Subscriber Load**, reset the Film's **Camera Load Limit**, or restore withdrawn media.
- A Photo Group Film begins with exactly one subscription-backed **Host Load** in its **Group Exposure Pool**; the Host receives no separate free or bonus load.
- A subscribed Participant authenticated with an Account may explicitly choose **Add Shared Exposures** when joining a Photo Group Film if they have not previously contributed and its Camera Load Limit has not been reached.
- A subscriber using a Guest Identity may participate without adding a Subscriber Load, but must Claim Guest Identity with an Account before contributing that load.
- Joining, purchasing a Subscription, or claiming a Guest Identity never automatically contributes a Participant's Subscriber Load.
- An existing Participant who subscribes while a Photo Group Film is open is offered Add Shared Exposures after Account sign-in.
- An eligible Participant may choose Add Shared Exposures immediately or later while the Film remains open, provided they have not already contributed and the Camera Load Limit has not been reached.
- The contribution button states the selected Camera's full Exposure Limit, such as **Add 27 Shared Exposures** or **Add 12 Shared Exposures**.
- Add Shared Exposures uses the included Subscription benefit at no extra charge, never changes the Group Film's Camera, and never transfers an existing personal Film or its captures.
- Before confirming Add Shared Exposures, the Participant is shown the exact Exposure count and told that the Exposures become shared, the contribution cannot be taken back, and unused Exposures expire when the Host closes the Film.
- A confirmed Subscriber Load cannot be canceled, retracted, or returned to its contributor, even before any of its Exposures are consumed.
- Declining Add Shared Exposures does not remove participation or prevent capture from an available Group Exposure Pool; a Capacity Pause continues until a load is actually contributed.
- Each subscribed Account contributes at most one Camera load to a given Photo Group Film, whether acting as Host or Participant.
- Every v1 Photo Group Film has a **Camera Load Limit** of ten full loads over its entire lifetime, counting the initial Host Load and up to nine Subscriber Loads.
- Consuming Exposures or removing a Participant never frees a contributed Camera load slot or resets the Camera Load Limit; a removed Participant's contributed Exposures remain in the Group Exposure Pool.
- The Member Limit and Camera Load Limit are independent: an available membership slot does not guarantee an available Camera load slot.
- Neither the Host nor a Participant may reload the same Group Film after contributing their one Camera load.
- A Subscriber Load contains the full Exposure Limit of the Group Film's selected Camera.
- Every Subscriber Load is added entirely to the **Group Exposure Pool**; no contributed Exposures are reserved personally.
- Subscriber Loads and Group Exposure Pools apply only to **Photo Group Films** in v1.
- A Subscriber Load belongs to one Photo Group Film, does not carry between events, and expires unused when that Group Film closes.
- A **Movie Group Film** begins with one **Group Duration Pool** equal to the selected Camera's Duration Limit, shared by all Participants with no individual duration allowances.
- Subscriber participation does not add recording time to Movie Group Films in v1.
- Only recorded footage consumes the Group Duration Pool; paused time consumes nothing.
- A Movie Group Film permits exactly one active **Recording Turn** at a time; other Participants see who is recording and may take a turn after that recording stops and its consumed duration is confirmed.
- Starting a Recording Turn requires connectivity to obtain exclusive recording access and confirm the remaining Group Duration Pool.
- If connectivity drops during a Recording Turn, the active Recorded Clip may finish and save locally; upload and duration confirmation retry when connectivity returns.
- No other Participant may begin a Recording Turn while the previous turn's consumed duration remains unresolved.
- An exhausted Group Duration Pool pauses further recording without automatically closing or developing the Movie Group Film; further recording requires a new Group Film.
- Group Exposure Pool Exposures are consumed first-come, first-served, all Participants can see the remaining count, and one Participant may consume the entire pool.
- A Photo Group Film requires connectivity to reserve one pooled Exposure before capture; simultaneous Participants cannot reserve the same Exposure.
- After reservation, a captured Exposure is saved locally and can be uploaded through retries if connectivity is interrupted.
- A reserved Exposure is consumed only when the capture is safely saved locally; a failure before successful local saving returns the reservation to the Group Exposure Pool.
- A safely saved capture consumes its Exposure even when upload is delayed; upload retries do not consume additional Exposures.
- An empty Group Exposure Pool places the Photo Group Film into **Capacity Pause** without closing it.
- Adding a Subscriber Load during Capacity Pause resumes capture; otherwise the Host may close the Group Film.
- If the pool is empty and no further Subscriber Load can be added, including when the Camera Load Limit has been reached, continued capture requires a separate Group Film with its own title, Camera Lock, membership, and Join Code.
- Participants do not carry into a new Group Film automatically; each person must explicitly rejoin through that Group Film's new Join Code.
- A Group Film combines all Participant captures chronologically under its selected Camera treatment.
- Each Group Film capture includes **Contributor Attribution** in metadata only; attribution is never burned into the media.
- A **Group Film** has no automatic closing deadline and normally remains open until the Host performs **Close Group Film**; Host Account deletion separately disables joining and capture without triggering Development or Release.
- Closing a Group Film makes it a Completed Film even when Group Film capacity remains unused.
- Closing a Group Film blocks new captures and permanently wastes unused Group Exposure Pool Exposures or Group Duration Pool recording time, except for the authorized time budget of an already-started Recording Turn.
- Closure stops new reservations but preserves captures safely saved under valid reservations before closure, including captures whose uploads are pending.
- A Recording Turn started before Movie Group Film closure may finish within its previously authorized remaining time budget and save locally after closure; its Recorded Clip remains eligible for Development.
- Closing a Movie Group Film never permits a new Recording Turn; any authorized recording time left unused when the active turn ends is permanently wasted.
- Movie Group Film Development waits for an already-started Recording Turn to finish and its upload and consumed duration to resolve, subject to the explicit missing-capture override.
- A closed Group Film cannot begin Development until pending capture uploads have resolved; closure must not silently omit those captures.
- After 48 hours from closure, the Host may choose **Develop Without Missing Captures**, with a warning identifying missing contributions and confirming their permanent exclusion.
- Unresolved uploads are never excluded automatically; captures excluded through the override cannot later be inserted into the developed Film.
- Close Group Film is irreversible.
- If any Group Film capacity remains, the Host must confirm a **Closure Warning** before the Group Film closes.
- No Group Film capture becomes visible merely because the pool reaches zero; visibility still requires Host-initiated Development, Private Review, and Release.
- Only the **Host** may initiate Development of a completed Group Film.
- Closing a Group Film never triggers Development automatically.
- Developing a Group Film places it into **Private Review** visible only to the Host.
- Participants cannot view developed Group Film captures until the Host performs **Release**.
- V1 offers an optional **Release Notification** to Participants with current Group Film access when the Host performs Release, not when capacity runs out, the Film closes, or Development enters Private Review.
- A Release Notification contains the **Film Title** and "Your Film is ready" as text only, with no photo or video thumbnails or media attachments.
- Opening a Release Notification checks current Group Film viewing permissions before displaying media; receiving an earlier notification never preserves access that has since been revoked.
- Choosing not to receive Release Notifications does not prevent joining, capturing, or viewing a released Film under the existing access rules.
- V1 sends no shot-by-shot activity alerts or capture reminders; a Release Notification does not Develop a Film, grant access, or bypass its existing online viewing and withdrawal checks.
- Viewing a released Group Film in v1 requires connectivity and a current access and withdrawal check before displaying its media.
- V1 does not offer offline in-app viewing or playback of released Group Films, including cached Group Film media.
- After Release, the Host and any Participant with current Group Film access may create a Developed Export of any visible Group Exposure or the complete Developed Movie, regardless of who captured it.
- Group Developed Exports require a current access and withdrawal check and exclude Discarded or Withdrawn content.
- A clear notice before Group Developed Export explains that exported copies cannot be recalled after Discard or Withdraw.
- Developed Export permission does not grant access to another contributor's originals; Save Originals to Photos remains limited to the user's own captures.
- Copies exported outside the app remain independent of online Group Film access checks and cannot be recalled after Discard or Withdraw.
- During Private Review and after Release, the **Host** may **Discard** inappropriate or unsafe captures.
- After Release, a Participant with current Group Film access may **Report Capture** for any visible Group Exposure or Recorded Clip, including another contributor's work.
- Report Capture requests a Host moderation decision; the report itself does not automatically remove or alter the capture.
- A Host Discard after Release permanently removes the app-controlled capture, retains its numbered Discarded Frame placeholder, and restores no Exposures or recording time; existing external exports cannot be recalled.
- The Host cannot edit, reorder, or otherwise alter a Participant's developed capture; choosing a silent Group Movie's composition-level Soundtrack during Private Review does not change its Developed Clips or their visual treatment.
- A **Participant** cannot access the Host's other Films, developed media, Darkroom, or protected settings.
- Resuming Group Film Development remains Host-only and leads to **Private Review** on completion, never automatic Release or Participant preview.
- After Group Film Release, the Host and Participants with current access may use the Darkroom only on Group Exposures they captured themselves.
- Group Film Basic Edits belong to a **Private Print**, visible only to its contributor and available for Developed Export; each Private Print derives from exactly one Group Exposure.
- The shared Group Film always displays the original developed results, never a contributor's Private Print or Darkroom edits.
- A Private Print does not bypass Group Film access, online viewing, Discard, or Withdraw rules; exported copies remain outside the app's control.

## V1 Camera catalog

### Photo Cameras

- **Disposable**: a 1990s single-use camera; 27 borderless 3:2 Exposures with no date stamp, showing warm, saturated color, printed bright, heavy film grain, harsh direct flash with flat shadows, and soft edges; Auto or Fixed focus, no exposure control, optional flash, and roll-level Development.
- **Instant**: a 1970s instant camera; a 10-Exposure pack of square pictures, each on a white card, with brilliant, warm, saturated color, soft detail, a slight print-to-print variation, and a brighter subject and dark background on a picture the flash lit; automatic exposure, optional flash, and individual Exposure Development.
- **6×6**: a medium-format camera, spoken "6 by 6", whose color film is a present-day one, so its description names no decade; 12 borderless square Exposures, in color or black-and-white according to the **Film Stock** chosen at Load Film: natural, warm color with flattering skin tones, very fine grain, and gentle contrast, or high-contrast black-and-white with distinct grain; a normal **Viewfinder**, **Zoom Steps** on the rear camera, Auto or Manual focus, deliberate exposure controls, and roll-level Development.

### Movie Cameras

- **Super 8**: a 1960s home-movie camera; 3:20 of handheld cartridge footage with its **Live Audio** at 18 frames per second, with Auto or Fixed focus, **Zoom Steps** on the rear camera, automatic exposure, strong, rich color, fine grain, an unsteady frame, brightness flicker, and dust and hair in the gate.
- **16mm**: a 16mm cinema camera whose color film is a present-day one, so its description names no decade; 2:47 of deliberately framed motion film with its **Live Audio** at 24 frames per second, with **Zoom Steps** on the rear camera, visible grain, highlight halation, minor jitter and weave, and soft, darkened edges, in color or black-and-white according to the **Film Stock** chosen at Load Film.

Each v1 Movie capacity is one real load of its **Format Reference**: a 50-foot Super 8 cartridge at 18 frames per second (3:20) and a 100-foot 16mm spool at 24 frames per second (2:47).
No Camera's name carries a decade; the Disposable's, the Instant's and the Super 8's descriptions say their era, and the 6×6's and the 16mm's name no decade.

## Example dialogue

> **Dev:** "Does starting a **Film** mean choosing a filter?"
> **Domain expert:** "No. The user chooses a **Camera**, and that camera determines the medium, limits, controls, and visual character for the entire **Film**."
>
> **Dev:** "Does **Load Film** lock flash and exposure too?"
> **Domain expert:** "No. It fixes the **Camera** package, while that Camera's supported capture controls remain adjustable; for a Group Film, only the Host performs this setup confirmation."
>
> **Dev:** "If the user changes contrast in the **Darkroom**, is the developed photo overwritten?"
> **Domain expert:** "No. **Basic Edits** are reversible, and the original developed result is always preserved."
>
> **Dev:** "Does **Delete Account** leave behind pictures a **Guest** took before claiming their **Guest Identity**?"
> **Domain expert:** "No. It removes their Group Film pictures from both identities, sealed or revealed, without deleting anyone else's."

## Flagged ambiguities

- Starting a Film could be confused with a separate filter workflow, or Darkroom with a standalone editor — resolved: the home **Film Library** makes **Start a Film** primary and **Join Film** secondary, while Darkroom opens only from an eligible developed photo under the existing per-Exposure rules.
- Choosing a Camera before deciding between personal and shared capture could offer an incompatible Group option — resolved: **Start a Film** chooses Personal or Group first, defaults to Personal, and limits Group Camera selection to compatible formats.
- Loading a Film could be confused with taking its first capture or freezing every Camera control — resolved: **Load Film** explicitly confirms the Camera, capacity, and Reveal Rule before capture, fixes the selected Camera package, and performs Host Camera Lock for Groups while supported capture controls remain adjustable.
- A suggested Film Title could be mistaken for a mandatory or locked name — resolved: personal owners may keep the suggested Camera-and-roll-number title or choose their own, Group Hosts must choose a title before loading, and titles remain editable after loading without altering the Camera or reveal rules.
- Immediate Join Code entry could be mistaken for automatic enrollment without Participant consent — resolved: **Join Confirmation** requires the Participant to confirm the Film title, Camera, and sharing rules before joining, while no individual Host approval is required.
- "Your Film is ready" could be mistaken for a Development or capture-progress alert — resolved: the optional **Release Notification** follows Host Release only, with no shot-by-shot alerts or capture reminders and no change to viewing permissions.
- A Release Notification could expose a capture outside the app's current-access checks — resolved: it contains only the Film title and readiness message, never photo or video previews, and opening it requires the existing current viewing-permission checks.
- "Development happens once" could be mistaken for losing a Film when Development is interrupted — resolved: the same Development is resumable, saved captures remain intact, already-assigned treatments do not reroll, and unfinished results retain their existing reveal boundaries.
- Camera Preview could be mistaken for a Host-only feature or a free captured-media trial — resolved: curated samples are available to anyone browsing a new Film before subscribing or starting a Trial Film, without a live filter preview, captured-media reveal, or Trial entitlement use.
- "Number of exposures/films" mixed the capacity of a photo film with the film itself — resolved: a photo **Film** has an **Exposure Limit**; a movie **Film** has a **Duration Limit**.
- "Finish Film Early" was initially rejected as an early-preview loophole — revised for physical-camera authenticity: personal **Roll Films** may use **Rewind & Develop Early**, permanently wasting remaining Exposures after an explicit warning.
- A **Film** was initially described as event-bounded — resolved: the roll capacity is the boundary; its **Film Title** is editable and it may span multiple events.
- "Film type" was used for the underlying vintage treatment — resolved: **Camera** is the complete selectable package in v1, and there is no separate film-stock choice, except that the 6×6 and the 16mm each offer a color or black-and-white **Film Stock** at Load Film.
- "Front camera" could be confused with a separately selected vintage **Camera** — resolved: **Selfie Capture** uses the phone's front lens within the same Film and Camera package; v1 is not rear-camera-only.
- Movie "orientation" could mean an individual clip's capture orientation or the final movie's presentation — resolved: clips may mix portrait and landscape, while **Movie Orientation** fixes one presentation frame chosen at Film setup, with opposite-orientation clips fitted using borders.
- Personal Film deletion could be confused with per-capture **Discard** — resolved: **Delete Film** removes the whole personal Film from current app-controlled storage after a warning, including an unfinished Film without preview; Discard removes one revealed capture while retaining the Film's chronology. Restoring an iOS backup made before either removal can bring the removed data back (DEC-17).
- (Deferred to v2 with Accounts.) Deleting an identity could be mistaken for erasing every local personal Film — resolved: account-independent paid personal Films remain on the device after Account or Guest deletion, while their deletion remains a separate **Delete Film** action; this preservation rule does not retain the deleted identity or its Group contributions.
- (Deferred to v2 with Accounts.) Identity deletion could be mistaken for Subscription cancellation — resolved: the deletion flow warns subscribed users about continuing Apple billing and offers **Manage Subscription**, but cancellation or Subscription expiry is never a prerequisite for submitting immediate identity deletion.
- (Deferred to v2 with Accounts.) Account-bound Trial eligibility could be confused with permanent Account ownership of captured Trial media — resolved: a Trial Film with successfully saved captures survives Account deletion without its Account linkage and remains finishable under its original capacity and Reveal Rule.
- (Deferred to v2 with Accounts.) Preserving captured Trial Films could be mistaken for preserving unused Trial eligibility after Account deletion — resolved: Account deletion cancels a Trial Activation with zero successfully saved captures, and the empty Film cannot continue capturing under that activation.
- A Host-created Group Film could be mistaken for a personally owned Film that the Host may erase for everyone — resolved: v1 whole-Film deletion is personal-only; Group Film removal rights remain capture-level withdrawal and Host moderation.
- Host Account deletion could be confused with deleting a whole Group Film or automatically revealing abandoned media — resolved: it disables new joins and captures, removes the Host's own contributions, leaves other unreleased media sealed, and preserves other contributors' withdrawal rights and existing released-Film access.
- Hiding a Group Film could be confused with ending participation — resolved: **Archive Film** only changes a private library listing, while **Leave Film** ends a non-Host Participant's capture and general album access but retains contributions and withdrawal rights.
- Guest departure could be confused with identity deletion — resolved: **Leave Film** preserves contributions, while **Delete Guest Identity** permanently removes the account-free identity, its identifying details, and all its Group Film contributions without affecting anyone else's captures.
- Account deletion cleanup could be mistaken for a Host-only rule or exclude earlier Guest captures — resolved: **Delete Account** removes every Account holder's identifying details and Group Film contributions, including those inherited through **Claim Guest Identity**; only deletion of the Host's Account disables the whole Group Film's joining and capture.
- (Deferred to v2 with Accounts.) Submitting an identity-deletion request could be mistaken for completed removal — resolved: account and Guest deletion require online submission and remain **Deletion Pending** until the requested removal is confirmed; local sign-out or an interrupted connection is not proof of deletion.
- (Deferred to v2 with Accounts.) **Deletion Pending** could be mistaken for a grace period during which contributions remain visible — resolved: acceptance immediately blocks in-app viewing and export of the covered contributions, while confirmed permanent removal remains a separate completion condition.
- A pending identity could otherwise create new contributions or change ownership during cleanup — resolved: it cannot join or capture in Group Films, add shared Exposures, or participate in identity claiming or linking until its deletion completes.
- Voluntary departure and Host removal have different rejoining rights — resolved: **Leave Film** permits eligible rejoining while the Film is open, but **Remove Participant** permanently blocks that known identity from the same Film in v1, including after Guest Identity claiming.
- A permanent removal block could be mistaken for a guaranteed ban on a physical person — resolved: v1 blocks known identities and retains account-free Guest entry despite the possibility of a new, unlinked identity on another device; leaked-code revocation limits entry through that code, not person-level identity evasion.
- "The original look" of a Camera could mean the medium when new, the same medium as it survives today, or the faded look that retro camera apps have made familiar — resolved: a **Developed Treatment** shows the Historical Format as freshly processed in its era, and aging is not an **Authentic Imperfection**.
- "Matching the original camera" was first resolved as evoking a composite era feel with no named original, then reversed — resolved: each **Camera** has one internal **Format Reference**, a named original camera and film, and its **Developed Treatment** is judged against it; the name never reaches users.
- The 6×6 Medium Format's **Viewfinder** was first specified as a waist-level one that shows the scene reversed left to right, then withdrawn on 2026-10-16 - resolved: it shows the scene the normal way, and only **Selfie Capture**'s Viewfinder is mirrored.
- "Shooting sideways" could mean the shooting screen turns with the phone or that only its contents do - resolved (2026-10-16): the screen never turns, its **Viewfinder** keeps its size and place, and only its words and icons turn to read upright, as in the phone's own Camera app.
- "1960s 6×6 Medium Format" and "1960s 16mm Cinema" each paired a 1960s name with a film first made decades later — resolved: the Cameras are **6×6 Medium Format** and **16mm Cinema** with no decade, so a present-day film contradicts nothing.
- The Cameras were named "1990s Disposable", "1970s Instant", "6×6 Medium Format", "1960s Super 8 Home Movie" and "16mm Cinema" - resolved (2026-10-26, "we don't need the year of the camera"): they are **Disposable**, **Instant**, **6×6**, **Super 8** and **16mm** on every screen, and the Disposable's, the Instant's and the Super 8's catalog descriptions carry their era, while the 6×6's and the 16mm's name no decade; a Film loaded under an old name keeps its stored Camera package and is shown with the new one. Code identifiers such as `disposable1990s` and `super8HomeMovie` keep the old names.
- "Zoom" could mean the **Capture Zoom** a picture is taken with or looking closer at a developed print - resolved (2026-10-29, reworded 2026-12-21): **Capture Zoom** is set at capture, by a **Zoom Step**, the **Zoom Dial** or a pinch, and stays in the picture; **Print Zoom** is looking closer at a developed print, which changes nothing.
- "Adjust" could mean a Darkroom edit in general, or light and color as the phone's Photos app uses the word - resolved (2026-10-26): **Adjust** is the Darkroom tool that crops, turns and straightens a print, and a Darkroom edit in general is a **Basic Edit**, never an "adjustment".
- The Super 8's **Format Reference** had no sound, so "Live Audio when the Historical Format supports in-camera audio" kept both movie Cameras silent - resolved (2026-10-26, ADR 0018): both record **Live Audio** on Films loaded with the app build that adds it or a later one, as the captain chose knowing the original was silent.
- "Rewind & Develop Early" named an end neither photo Roll Camera's original has - resolved: it was renamed **Finish & Develop Early** on 2026-10-28, because neither photo Roll Camera's original rewinds its film at the end; the rule is unchanged.
- "Saturation" was named as a **Basic Edit** — resolved: omit it because a modern saturation slider has no direct universal darkroom equivalent; use medium-specific analog controls instead. Reversed on 2026-10-26 by captain decision ([ADR 0022](../adr/0022-saturation-is-a-stated-exception-to-the-darkrooms-physical-technique-test.md)): the **Darkroom** offers Saturation on color prints only, as a stated exception to the physical-technique test, from half the developed color to half again, never reaching gray.
- Camera naming could use invented brands, real manufacturer models, or format labels — resolved: use descriptive **Historical Formats**.
- A universal no-preview rule conflicted with historically instant formats — resolved: each **Camera** owns a **Reveal Rule**, and Camera authenticity takes precedence over uniform behavior.
- CCD and MiniDV nostalgia conflicted with v1's delayed analog Development and Darkroom model — resolved: v1 is analog-only, and nostalgic digital formats are deferred.
- "Export" could mean sharing the developed Group Film or saving original source captures — resolved: any Participant with access may export released developed media, but may save only their own originals.
- Saving developed images to native Photos was a condition of keeping personal Films device-local — resolved: v1 offers Save Developed to Photos for revealed media, while personal Film state and reversible edit history remain device-local without app-managed cloud backup.
- Optional personal-use sign-in conflicted with enforcing a single free Trial Film — resolved (version 1.2): v1 has no sign-in or Account, and the Trial is one Film per iPhone remembered in the Keychain, so it needs no identity; the version 1.1 Account-scoped resolution is preserved in the deferred section above.
- A per-iPhone Trial could be mistaken for a per-Account or cross-device Trial — resolved: [PRD FR-21](../2026-10-06-film-camera-experience-v1-prd-version-2.0.md#fr-21--one-complete-trial-film) defines the entitlement and restored-Film rules; ADR 0012 records the rationale.
- Device backup could be mistaken for app-managed sync or for restoring the Trial — resolved: Films are included in iOS device backups and return on a restored phone, the app offers no sync of its own, and the Trial record stays bound to the device and does not come back through a restore.
- "Add My Camera" could imply selecting a different Camera or moving a personal Film — resolved: **Add Shared Exposures** is an optional, explicit contribution of one full Subscriber Load to the existing Group Exposure Pool, with the exact Exposure count shown in its button label.
- The no-deletion-before-reveal rule could leave a Participant's content permanently dependent on an inactive Host — resolved: **Withdraw Unreleased Captures** allows bulk removal of that Participant's own saved contributions before Release without preview, selective deletion, capacity refund, or Host approval.
- "Group Film" was read two ways when the captain answered "group photo only. no group films" on 2026-11-21 - resolved (2026-11-22): shared video is out of v2 entirely, and **Group Film** names the shared photo roll.
- "Event" could name a container above a Film or the Film itself - resolved (2026-11-22): **Event** is the everyday word for a **Group Film**, and there is no container above it.
- "Roll" could mean a personal **Roll Film** or one guest's set of exposures in a Group Film - resolved (2026-11-22): a **Roll** is one **Guest**'s set of exposures and the unit a Host pays for; a **Roll Film** is a personal Film whose Exposures stay hidden until Development.
- "Participant" and "guest" named the same person - resolved (2026-11-22): **Guest** is the term, matching the plan and Once's usage; **Participant** is the parked name.
- "Release" and "reveal" could both name when a Group Film's pictures appear - resolved (2026-11-22): there is no Release by hand; the **Reveal** is automatic at the **End Time** plus the **Reveal Delay**, or at once on **End Early**.
- "Album link" was to be avoided as a name for the **Join Code**, yet the **Web Album** is reached by the event's link - resolved (2026-11-22): the Web Album lives on the **Join Page** that the Join Code's link opens, so there is still one link and no separate album link.
- **Leave Film** and **Remove Guest** both end a Guest's shooting, and in the parked design both kept the Guest's pictures - resolved (2026-11-22, ADR 0034): a Guest who leaves keeps their pictures, the Event Album and the right to rejoin while the Group Film is open, while a removed Guest loses all three.
- "The event opens" could mean **Load Film** or the time guests can start - resolved (2026-11-22, ADR 0034): the Join Code exists from Load Film, and the Group Film opens for joining and shooting at Load Film or at the **Start Time** the Host set.
- "Pack" could mean the Instant's ten Exposures or what a Host buys - resolved (2026-12-30, ADR 0039): a **Roll Pack** is a number of Rolls sold together, and an Instant's ten Exposures stay a film pack.

# Feature map

Immersia, a film camera app for iPhone on iOS 26, with an App Clip for guests of a Group Film.

File names under `Code:` are in `App/Immersia/Sources/` unless a folder is given.
Parts marked "Debug builds only" are absent from a Release build.
Parts marked "server builds only" show only in a build set up with Immersia's server, which the repository's own settings are not.

## Introduction
Where: the first launch of an iPhone with no Films, once, or Settings > Show the introduction again.
What: take one practice picture of a sample scene, see it sealed, wait 6 seconds while it develops, then see it as each Camera makes it.
Also called: onboarding, the tutorial, the welcome screens.
Code: `IntroductionView.swift`, `Introduction.swift`

### Skip
Where: top left, on every step but Development; Not now on the last one.
What: opens the Film Journal.

### Take a practice picture
Where: bottom of the first step, a wide cream button, then the red shutter.
What: takes the practice picture; the camera stays off, and no Film or Trial is used.

### Develop Film
Where: bottom of the sealed step, a wide cream button.
What: develops the practice picture, which then shows by itself.

### Looks strip
Where: under the developed picture, round thumbnails that scroll sideways.
What: shows the same picture as each Camera and Film Stock makes it.

### Choose my first Film
Where: bottom of the last step, a wide cream button.
What: opens Choose a Camera on the Camera of the look shown.

## Film Journal
Where: the first screen when the app opens.
What: see every Film and open one.
Also called: the home screen, the main screen.
Code: `JournalView.swift`

### Archive button
Where: top right, left of Settings, a box icon.
What: opens the Archive.

### Settings button
Where: top-right corner, a gear icon.
What: opens Settings.

### Group Films list
Where: top of the list, above the Films, once you host or join one (server builds only).
What: opens a Group Film's page.

### Film circles
Where: upper part of the list, one circle for each Film not yet developed.
What: opens that Film; the circle says On the roll, Ready to develop, Developing or Pack complete.
Also called: bubbles.

### Developed Films
Where: under the "Developed" heading, round thumbnails in two columns, with a play icon for a Movie.
What: opens that developed Film.

### Start a Film
Where: bottom center, a large round cream button with a plus.
What: opens Choose a Camera.
Also called: the plus button.

## Archive
Where: Film Journal > Archive button.
What: see the Films you archived and open one.
Code: `JournalView.swift`

## Choose a Camera
Where: Film Journal > Start a Film.
What: pick the Camera for a new Film.
Also called: the camera catalog.
Code: `CameraCatalogView.swift`

### Cancel
Where: top-right corner, an X icon.
What: closes the sheet without loading a Film.

### Camera dial
Where: center, Instant, Disposable and 6×6 on the upper arc, 16mm and Super 8 on the lower one, each a drawing of the Camera; a column at the largest text sizes.
What: tap a Camera to choose it; it moves once, larger, in the middle, over its capacity and one line about it.
Also called: the camera wheel.
Code: `CameraDrawing.swift`, `CameraPicture.swift`

### Host a Group Film
Where: under the Camera's description (server builds only).
What: starts a Film that guests shoot together.
Code: `GroupFilmGate.swift`

### Choose
Where: bottom, the wide cream button; below the Camera's description at the largest text sizes.
What: goes on to Load Film with the chosen Camera.

## Load Film
Where: Choose a Camera > Choose.
What: set up the new Film and load it.
Code: `CameraCatalogView.swift`

### Capacity disc
Where: top, a circle with the number of exposures or minutes of film.
What: shows how much the Film holds.

### Camera samples
Where: under the Camera's details, only when the build contains samples for that Camera; for a Group Film, Preview beside each Camera.
What: opens example photos or clips. Preview shows the introduction's pictures of a Camera that has no samples yet.
Code: `CameraSamplesView.swift`

### Film Stock
Where: below the Camera's details, two round buttons, on the 6×6 and 16mm only.
What: choose Color or Black and white, fixed once loaded.

### Movie Orientation
Where: below the Camera's details, or below Film Stock on the 16mm, two round buttons, on the Super 8 and 16mm only.
What: choose Portrait or Landscape, fixed once loaded.

### Film title
Where: the rounded text field near the bottom.
What: name the Film, or keep the suggested name.

### Trial and subscription note
Where: the box under Film title.
What: says what lets you load this Film, with a Subscription link.

### Load Film button
Where: bottom center, a large round cream button.
What: loads the Film and opens its Film screen.

## Film screen
Where: tap a Film in the Film Journal or the Archive, or load a new one.
What: see one Film's progress, then its developed prints or Movie.
Also called: the Film's page, Film detail.
Code: `FilmDetailView.swift`

### Progress ring
Where: the large circle under the title; a small one at the right once there are prints or a Movie.
What: shows the exposures or time left, and turns while the Film develops.

### Sealed dots
Where: under the ring, rows of small dots, on photo Films.
What: a filled dot is a taken photo still sealed, and an empty one is a photo still to take.

### Open Camera
Where: bottom, the wide cream button, while the Film has room left.
What: opens the Shooting screen.

### Develop Film
Where: bottom, the wide cream button, once the Film is finished.
What: opens the Development sheet.

### Resume Save
Where: bottom, the wide cream button, after a save that did not finish.
What: finishes saving that capture.

### Resume Development
Where: bottom, a wide button, after Development stopped partway.
What: carries on developing the Film.

### Save Developed to Photos
Where: top right, first of three round buttons, white with a down arrow, once something is developed.
What: saves the developed prints or Movie to the Photos app.
Also called: the export button.

### Originals button
Where: top right, second of three round buttons, a photo-stack icon, once something is developed.
What: opens the Originals sheet.

### Film actions
Where: top-right corner, the three-dots button.
What: opens a menu with Rename, Archive or Restore from Archive, finishing early and Delete Film.
Also called: the three dots, the more menu.

### Rename Film
Where: Film actions menu > Rename, a sheet at the bottom.
What: change the Film's title.

### Delete Film
Where: Film actions menu, last item.
What: removes the Film and its captures after a confirmation.

### Finish & Develop Early
Where: Film actions menu, on every unfinished Film but an Instant; it reads Stop & Develop Early on a Movie.
What: ends the Film now, wastes what is left, then offers Development.

### Developed prints
Where: main area of a photo Film, two loose columns with numbers.
What: opens a print in the Photo view.

### Movie player
Where: main area of a developed Movie Film.
What: plays the developed Movie.

### Movie sound row
Where: above the Movie player, a row with a wave icon.
What: opens Movie sound.

### Clip list
Where: bottom of a Movie Film, one row for each clip with its length.
What: lists the clips, with a trash button at the right of each developed one to discard it.
The list can be used again at once after a discard, while the Movie player's place says "Preparing Movie" until the Movie is made again.

## Development sheet
Where: Film screen > Develop Film, or after finishing a Film early.
What: choose what happens to the original captures, then start developing.
Code: `FilmDetailView.swift`, `OriginalChoiceView`

### Original captures
Where: middle, two choices.
What: save the originals to Photos after the reveal, or remove them.

### Develop Film button
Where: bottom, the wide cream button.
What: starts Development.

## Originals sheet
Where: Film screen > Originals button, or at the camera after an Instant's last print.
What: decide whether the original captures go to Photos before Immersia removes them.
Code: `FilmDetailView.swift`, `OriginalChoiceView`

### Confirm choice
Where: bottom, the wide cream button.
What: applies the choice, which cannot be changed.

### Save Originals to Photos
Where: bottom, when a chosen save has not finished yet.
What: tries that save again.

## Movie sound
Where: Film screen > Movie sound row.
What: choose Recorded sound, an included soundtrack when the build has one, or Silent.
Code: `SoundtrackView.swift`

### Apply sound choice
Where: bottom, the wide cream button.
What: remakes the Movie with the chosen sound.

## Shooting screen
Where: Film screen > Open Camera, or Open Camera on a Group Film's page.
What: take photos or record clips onto the Film.
Also called: the camera, the capture screen.
Code: `CaptureView.swift`

### Done
Where: top-left corner.
What: closes the camera.

### Camera name and count
Where: top-right corner, with a small ring around the count.
What: shows the exposures or time left.
Also called: the counter.

### Viewfinder
Where: the large area under the top bar.
What: shows the live picture; tap it to focus, except in Fixed or Manual focus, and pinch it to zoom on the 6×6, Super 8 and 16mm rear cameras.

### Camera notices
Where: over the top of the Viewfinder.
What: shows messages such as "Low light - use flash", with Resume Camera or Open iPhone Settings when needed.

### Zoom Steps
Where: the strip under the Viewfinder, on the 6×6, Super 8 and 16mm rear cameras.
What: tap one for that lens's zoom; the lit one reads the zoom in use, such as 1.7x. They work while a clip records.
Also called: the zoom buttons.

### Zoom Dial
Where: slide along the Zoom Steps, hold one, or pinch the Viewfinder; it fills the strip and closes a second after you let go.
What: zooms to any value between and past the lenses, with a tick at each lens.
Also called: scrolling zoom, the zoom wheel, pinch to zoom.
Code: `ZoomDial.swift`

### Focus switch
Where: the strip under the Viewfinder, on every Camera but the Instant and 16mm.
What: switches Auto and Fixed focus, or Auto and Manual on the 6×6.

### Focus button
Where: beside the Focus switch, a target icon, on the 6×6 in Manual only.
What: opens the Focus slider in the strip; an X closes it.

### Exposure button
Where: right end of the strip, a plus-minus icon, on the 6×6 only.
What: opens the Exposure slider in the strip; an X closes it.

### Switch Camera
Where: bottom, left of the shutter, a camera icon with arrows.
What: switches between the rear and front cameras.
Also called: flip camera.

### Shutter
Where: bottom center, the large red button in a white ring.
What: takes a photo, or starts and stops a clip.
Also called: the record button.

### Flash
Where: bottom, right of the shutter, a lightning icon, on the Disposable and Instant.
What: turns the flash on or off; a crossed-out bolt that does nothing means there is no flash here.

### Develop at once mark
Where: beside Done, a hammer, on every Camera but the Instant (Debug builds only).
What: shows that Develop at once is on.
Code: `DevelopedPreviews.swift`

### Debug preview
Where: a small card over the Viewfinder after each capture (Debug builds only).
What: shows the last capture developed; tap it for full size, or its X to close it.
Code: `DevelopedPreviews.swift`

## Photo view
Where: Film screen > a developed print, or by itself after each Instant photo.
What: look at one print; pinch or double-tap to zoom, and swipe sideways for the next print.
Also called: the full-screen photo, and the reveal after an Instant photo, where swiping is off.
Code: `PhotoView.swift`

### Done
Where: top-left corner.
What: closes the print, and returns to the camera after an Instant photo.

### Darkroom button
Where: bottom, the left round button, white with sliders; not on a Group Film's print.
What: opens the Darkroom.

### Discard
Where: bottom, the right round button, a trash icon; not on a Group Film's print.
What: removes that photo for good, without giving the exposure back.

## Darkroom
Where: Photo view > Darkroom button.
What: adjust how one print looks.
Also called: the editor, the edit screen.
Code: `PhotoView.swift`, `DarkroomView`

### Cancel
Where: top-left corner.
What: closes without saving.

### Save
Where: top-right corner, the cream button.
What: keeps the changes to the print.

### Print preview
Where: the large area above the tools.
What: shows the print with your changes; pinch or double-tap to zoom, except in Adjust.

### Tool row
Where: the row of round icons under the print.
What: switches between the tools below.

### Exposure
Where: tool row, first, a sun icon.
What: a slider that makes the print lighter or darker.

### Contrast
Where: tool row, second, a half-filled circle.
What: choose Original or a paper grade from 0 to 5.

### Filtration
Where: tool row, third, overlapping circles.
What: Cyan, Magenta and Yellow sliders that shift the print's color.

### Adjust
Where: tool row, fourth, a crop icon.
What: crop, straighten and turn the print; an Instant print only turns.
Also called: the crop tool.
Code: `CropEditor.swift`

### Rotate left and Rotate right
Where: Adjust, two round buttons at the right of the heading.
What: turn the print a quarter turn.

### Crop box
Where: Adjust, over the print, with white corners; not on an Instant.
What: drag its corners or edges, or move and pinch the print under it.

### Crop shapes
Where: Adjust, a row of buttons, on the Disposable only; the 6×6 stays square.
What: choose Original, Freeform, Square, 4:3 or 3:2.

### Crop orientation
Where: Adjust, a round button with a rectangle icon in the heading, before Rotate left, on the Disposable only.
What: turns the crop shape between upright and sideways.

### Straighten dial
Where: Adjust, bottom, the ruler of degrees; not on an Instant.
What: drag it to tilt the print.

### Saturation
Where: tool row, fifth, a sliders icon, on color Films only.
What: a slider for stronger or weaker color.

### Vignette
Where: tool row, after Saturation, a dashed circle.
What: a slider that darkens or lightens the print's edges.

### Chemical toning
Where: tool row, last, a drop icon, on black-and-white Films only.
What: choose None, Sepia or Selenium, then how strong.

### Reset to Original
Where: bottom center, under the tools.
What: clears every change to the print; Save keeps the reset.

## Settings
Where: Film Journal > Settings button.
What: check permissions, the Trial, the Subscription and any Account.
Code: `SettingsView.swift`

### Done
Where: top-right corner.
What: closes Settings.

### Testing unlock switch
Where: top, under "Debug testing" (Debug builds only).
What: loads any Camera without using the Trial or a subscription.
Code: `TestingUnlock.swift`

### Develop at once switch
Where: under Testing unlock (Debug builds only).
What: shows each capture developed right away at the camera, except on the Instant.
Code: `DevelopedPreviews.swift`

### Server checks
Where: under the Debug switches, when signed in (Debug and server builds only).
What: opens test buttons for the server.
Code: `ServerChecksView.swift`

### Account
Where: above Privacy, when signed in (server builds only).
What: shows who is signed in, with Rolls, Sign Out and Delete Account; a person support blocked sees the blocked notice in place of Rolls.
Code: `AccountSettings.swift`

### Group Films
Where: above Privacy, with the support address when the build has one (server builds only).
What: says where reports go, and lets a guest use Delete Guest Identity.

### Blocked notice
Where: Settings, Host a Group Film, the page a join link opens and a Group Film's page, for a person support blocked, and anyone else who joins or makes an Account on their iPhone (server builds only).
What: says what a blocked person cannot do and shows the block number to quote to support.
Code: `BlockedNotice.swift`

### Privacy
Where: middle, three circles for Camera, Photos and Microphone.
What: shows which permissions Immersia has.

### Open iPhone Settings
Where: under the three circles.
What: opens iPhone Settings to change permissions.

### Privacy policy and Terms of use
Where: under Open iPhone Settings, at the end of Subscription, and in the line above Take a Roll and under the sign-in buttons.
What: opens the page on immersiacamera.app in Safari.
Code: `LegalPages.swift`

### Trial
Where: first row under "Films".
What: opens in place to explain the one free Film.

### Subscription row
Where: second row under "Films".
What: opens Subscription.

### Storage and backup
Where: third row under "Films".
What: opens in place to explain iPhone backups.

### Saving to Photos
Where: fourth row under "Films".
What: opens in place to explain what Photos receives.

### Licenses
Where: fifth row under "Films".
What: opens in place to show the license of the model that checks Group Film pictures.
Code: `HeldPictures.swift`

### Show the introduction again
Where: last row under "Films".
What: closes Settings and replays the introduction, changing no Film and no Trial.

## Subscription
Where: Settings > Subscription, or the Subscription link on Load Film.
What: see and buy the plan for unlimited new Films.
Code: `SubscriptionView.swift`

### Plans
Where: middle, a Monthly and a Yearly circle, or a Reload Plans button; only in builds with plans set up.
What: buys that plan.

### Restore Purchases
Where: under the plans, only in builds with plans set up.
What: brings back a subscription bought before.

### Manage Apple Subscriptions
Where: bottom, an underlined link.
What: opens Apple's subscriptions page.

## Hosting sign-in
Where: Choose a Camera > Host a Group Film, or a Buy Rolls button, while signed out (server builds only).
What: confirm you are 16 or over, then sign in with Apple, Google or email.
Code: `GroupFilmGate.swift`

### Birth month and year
Where: the first step, two fields and Continue.
What: confirms your age before any sign-in.

### Sign-in buttons
Where: the second step, stacked: Apple, Continue with Google, Continue with email.
What: signs the Host in; email sends a code to type.

## Load a Group Film
Where: Choose a Camera > Host a Group Film, once signed in (server builds only).
What: set up a Film for an event.
Code: `GroupFilmLoad.swift`

### Film Title, Camera and Film Stock
Where: top, a text field and a list of three Cameras, each with a Preview button; Film Stock on the 6×6 only.
What: name the event and choose what everyone shoots with.

### Rolls and Buy Rolls
Where: middle, a plus-minus counter with Buy Rolls under it.
What: set how many guests can join, or buy more Rolls; it opens at 3, or at your balance when you have fewer, and says so while the balance is not read yet.

### When
Where: under Rolls.
What: set the Start Time, the End Time and when the album reveals.

### Load Film button
Where: bottom, the wide cream button.
What: creates the event after a confirmation; off until the title, the times and the balance allow it.

## Rolls
Where: Settings > Account > Rolls, or any Buy Rolls button (server builds only).
What: see your balance, buy Rolls and read the history.
Code: `RollsView.swift`

### Balance
Where: top, the large number.
What: shows how many Rolls you have.

### Roll packs
Where: under "Buy Rolls", one row for each pack with its price.
What: buys that pack; in a TestFlight install one line above the packs says Apple charges nothing, or that the beta's limit on bought Rolls was reached.

## Group Film invitation
Where: opens from an event's link or QR code (server builds and the App Clip).
What: see the event and join it.
Also called: the join screen.
Code: `JoinConfirmation.swift`

### Name
Where: the text field under the event's details.
What: the name shown with your pictures.

### Take a Roll
Where: under the name, the wide cream button; it reads Rejoin if you left, or Open the event if you are in it.
What: joins the event.

## Group Film page
Where: Film Journal > Group Films list, or after joining (server builds and the App Clip).
What: follow the event, shoot your Roll and see the album after the reveal.
Also called: the event page.
Code: `GroupFilmEvent.swift`

### Event times
Where: top, under the title and Host.
What: shows when shooting ends and counts down to the reveal; the open page then shows the album by itself.

### The album
Where: under the times, a grid of numbered pictures, after the reveal.
What: opens a picture.
Code: `GroupAlbum.swift`

### Save the Whole Album
Where: under the album; not in the App Clip.
What: saves every picture to Photos.
Code: `GroupAlbum.swift`

### Held back
Where: a note above "Your Roll" before the reveal, and a list under the album after it, for the person who took the picture.
What: says that the check on the iPhone kept a picture out of the album, then shows it, with Save to Photos (Save in the App Clip) and Delete.
Also called: the picture check, the nudity filter.
Code: `HeldPictures.swift`, `PictureCheck.swift`

### Open Camera
Where: under "Your Roll", the wide cream button, while shooting is open.
What: opens the Shooting screen for your Roll.

### Change Name, Withdraw Before Reveal and Leave
Where: bottom of "Your Roll", small outlined buttons that show when they apply.
What: change your name on the Your Name sheet, remove your pictures before the reveal, or leave the event.

### Keep My Place with My Account
Where: bottom of "Your Roll", for a guest who is signed in.
What: ties your place to your Account.

### QR code and link
Where: under "Your Group Film", for the Host.
What: invite guests, with Share Link and Share QR Code.

### Shoot Too: Take a Roll
Where: under the Roll counts, for a Host without a Roll.
What: gives the Host a Roll to shoot.

### Guests
Where: under the Roll counts, for the Host.
What: lists the guests, with a Remove button for each.

### Host controls
Where: bottom of the page, for the Host.
What: Pause joining, Add Rolls, Buy Rolls, Change the Times, Replace the Code, End Early and Delete Event, as each applies.

### The Times
Where: Host controls > Change the Times, a sheet.
What: change when the event opens, ends and reveals.

### Share the album on the web
Where: above Delete Event, a switch, for the Host after the reveal.
What: lets anyone with the link see the pictures on the web.

## Album picture
Where: Group Film page > a picture in the album (server builds and the App Clip).
What: look at one picture, with who took it and when.
Code: `GroupAlbum.swift`, `AlbumPictureView`

### Done
Where: top-right corner, a check mark.
What: closes the picture.

### Save
Where: bottom left, the white round button.
What: saves the picture to Photos, or opens the share sheet in the App Clip.

### Remove
Where: bottom, a trash icon, on your own pictures, or on all of them for the Host.
What: removes the picture from the album for everyone.

### Report
Where: bottom right, a speech-bubble icon.
What: opens Report This Picture, where a reason sends it to the Host and Immersia's support.

## App Clip
Where: opens from an event's link or QR code on an iPhone without Immersia.
What: join, shoot and see the album of a Group Film, with the same invitation, page and camera.
Also called: the mini-app.
Code: `App/Immersia/Clip/MiniAppRoot.swift`

### Group Films list
Where: the App Clip's first screen when no single event opens by itself.
What: opens one of your events.

### Licenses
Where: foot of a Group Film's page in the App Clip, a small text button.
What: opens a sheet with the license of the model that checks pictures.
Code: `HeldPictures.swift`

### Open Immersia
Where: bottom, the cream button, once the full app is installed.
What: continues the event in the full app.

## Confirmation sheet
Where: slides up from the bottom before a lasting change, such as Delete Film or Discard.
What: explains the result, with the white button to go ahead and Cancel under it.
Code: `OrbitSheets.swift`

## Journal unavailable
Where: in place of the Film Journal, if the app cannot open your Films.
What: explains the problem, with a Try Again button.
Code: `ImmersiaApp.swift`

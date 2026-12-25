# The drawn Cameras

This non-shipping probe holds the captain's own code for the five Cameras he drew, and the script that turns it into the fixture the app's drawings are held to.
`cameras.js` is the source of truth: `App/Immersia/Sources/CameraDrawing.swift` is the same functions in Swift, never the other way round.
Nothing here is built into the app, which runs no JavaScript.

| File | What it is | SHA-256 |
| --- | --- | --- |
| `cameras.js` | His code, unchanged: the palette, the ink engine and the five Cameras. All 133 lines are lines 29 to 118 and 245 to 287 of the script in his design sheet for Immersia's film, as published on 2026-12-24. | `df88c6b64aedc7f331d0b6ddd5d7659bd2d964931dd8096e362e4ae9bf0862a7` |
| `make_fixtures.js` | Ours. It runs his file and writes down every outline his code asks for. | - |

Write the fixture again with Node, from the repository's root:

```sh
node Probes/CameraDrawings/make_fixtures.js App/Immersia/Tests/Fixtures/CameraDrawings.json
```

`CameraDrawingTests` then holds the app's palette, outlines and order of shapes to it, each point within a tenth of the drawing's unit, which is his own rounding.
The fixture holds each Camera at rest and in the last of his film's four redrawings of the same lines.

His design sheet draws the Cameras still.
The actions they play when tapped are the app's, drawn by moving the parts his code draws (`CameraPose` in `CameraDrawing.swift`).

To change a Camera, replace `cameras.js` with a new file of his, note its lines and SHA-256 here, write the fixture again and bring the Swift to it.

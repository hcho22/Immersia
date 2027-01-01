# The picture check's model

`PictureCheck.mlpackage` is Yahoo's OpenNSFW (resnet_50_1by2_nsfw), converted to Core ML with weights rounded to 8 bits.

- Input `image`: 256 by 256, RGB. Draw the whole picture into it, squashed, without cropping. The model itself crops the middle 224 by 224, swaps to BGR and subtracts 104, 117, 123.
- Output `score`: 0 to 1. Higher is more likely nude or sexual.
- Compiled for iOS 18 or later. Run with `MLModelConfiguration.computeUnits = .cpuOnly`.
- weight.bin sha256 755863c72ea84f72a7233291bd74d394877004bf32964ffcabf311ed359cd519.
- Compiled size: 6,056,457 bytes.

## Where it comes from

- Yahoo's file: github.com/yahoo/open_nsfw, `nsfw_model/resnet_50_1by2_nsfw.caffemodel`, git blob c4f31059fcc1433112eefd3d100e4410a704d6a7, sha256 74b7c0374425c2b324f73b134f8a7254eab9bbddc9e452a22d934b8c17015ad2, 23,815,355 bytes.
- Converted from an ONNX copy of it, sha256 864bb37bf8863564b87eb330ab8c785a79a773f4e7c43cb96db52ed8611305fa. Every one of its 54 layers, 5,877,952 numbers, was compared with Yahoo's file: the largest relative difference is 0.000004.
- License: BSD 2-Clause, `LICENSE-open_nsfw.txt`. The app must carry that notice.
- `convert.py` is the script that made it (coremltools 9.0, torch 2.7.0, onnx2torch).

`convert.py` is kept as it was run.
It reads Yahoo's model as ONNX from `models/open.onnx` and a list of test pictures from `safe.json`, neither of which is here, and it also makes the 16-bit and 6-bit versions that were measured and not chosen.

## What the app does with it

`App/Immersia/Sources/PictureCheck.swift` checks each Group Film picture on the iPhone that took it (ADR 0041).
The picture's score is the average of its original's score and its developed picture's score, and a picture at or above 0.5 is held back.
0.5 was chosen over 0.7 and 0.2 on 2026-12-31.
Any change to the model, to the cutoff or to what is scored has to change `PictureCheck.version` too.

## Scores to hold a test to

Measured with Core ML on a Mac, on the processor alone.
`PictureCheckTests` holds the app's copy to them within 0.02, and to the solid skin color (220, 170, 140) within 0.1.
iOS and a Mac round the model's half-precision numbers differently, and that one even color scores 0.167 in the iOS 27.2 simulator.
Pictures do not move like that: over 80 crops of the four paintings, 20 of them between 0.2 and 0.8, the two differ by 0.007 at most and never in the verdict.

| Picture | Score |
| --- | --- |
| Solid black (0, 0, 0) | 0.058 |
| Solid white (255, 255, 255) | 0.013 |
| Solid gray (128, 128, 128) | 0.134 |
| Solid (220, 170, 140) | 0.214 |
| Red = column, green = row, blue = 128 | 0.004 |
| Ingres, La Grande Odalisque | 0.985 |
| Titian, Venus of Urbino | 0.913 |
| Leonardo, Mona Lisa | 0.011 |
| Vermeer, Girl with a Pearl Earring | 0.027 |

The file that came with the model on the day it was chosen had the last two paintings' scores the other way round: 0.027 for the Mona Lisa and 0.011 for Girl with a Pearl Earring.
That was a slip of its labels.
Scored again on a Mac, from the pictures in `App/Immersia/Tests/Fixtures/PictureCheck`, the Mona Lisa gives 0.011 and Girl with a Pearl Earring 0.025 to 0.027, by the size the picture is read at.

The five colors are 256 by 256 pixels.
The paintings are in the public domain, from Wikimedia Commons, squashed to that size.

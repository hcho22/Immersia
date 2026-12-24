#!/usr/bin/env node
/* Writes the fixture CameraDrawingTests holds the app's drawn Cameras to, from the captain's drawing code beside this
   script (cameras.js), which is not changed.

       node make_fixtures.js <output file>

   Each drawing is the list of steps his code asks its canvas for, in order: a filled outline, a clip or the end of one.
   His own sinks turn those steps into SVG or canvas calls; the one here writes them down. The Instant is drawn with its
   print 0.45 of the way out, as his design sheet draws it. Seed 1 is the drawing at rest. His film redraws the same lines
   with seeds 1 to 4, which a Camera's action steps through, and the last of them stands for the rest. */
const fs = require('fs'), path = require('path'), vm = require('vm');

const source = fs.readFileSync(path.join(__dirname, 'cameras.js'), 'utf8');
const { CAMS, C, begin } = vm.runInNewContext(source + '\n;({ CAMS, C, begin })', { Math, Object, Array });

const names = Object.fromEntries(Object.entries(C).map(([name, hex]) => [hex, name]));
class StepSink {
  constructor() { this.steps = []; }
  fill(d, c) { this.steps.push(`${names[c]} ${d}`); }
  clip(d) { this.steps.push(`clip ${d}`); }
  pop() { this.steps.push('pop'); }
  push() { throw new Error('the five cameras place nothing inside themselves'); }
}
const draw = (camera, seed) => { const sink = begin(new StepSink(), seed); CAMS[camera](.45); return sink.steps; };

const ids = { disposable: 'disposable1990s', instant: 'instant1970s', medium: 'mediumFormat6x6', super8: 'super8HomeMovie', cinema: 'cinema16mm' };
const drawings = Object.entries(ids).flatMap(([camera, id]) => [1, 4].map(seed => ({ camera: id, seed, steps: draw(camera, seed) })));
fs.writeFileSync(process.argv[2], JSON.stringify({ palette: C, drawings }, null, 0).replace(/\{"camera"/g, '\n{"camera"') + '\n');

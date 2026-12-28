# OpenPedals 0.9.9 for Apple Silicon

OpenPedals processes a live guitar through iRig USB and sends mono audio to both interface outputs. It does not record or play reference tracks. The app needs macOS Ventura 13 or newer. Build.command uses Apple's Command Line Tools to run the numerical tests, build and locally sign build/OpenPedals.app, back up the previous app and open the new one. Use `bash Build.command --no-open` to build without launching.

## Play

1. Connect the Jazzmaster to the iRig USB. Set the interface to FX and connect AMP OUT to the Orange instrument input. Start with the amp on clean, volume low, EQ at noon and reverb low.
2. Open OpenPedals, click Start input and allow microphone access. Strum and adjust iRig gain so the IN meter moves without hitting red. Master starts at 12%. Raise the amp volume slowly.
3. Scroll horizontally across the top and click a preset. Follow the cables from Guitar to Amp. Click a pedal to see what it does and adjust its controls. Save copy before changing presets if you want to keep edits. Reset reloads the selected chain. Bypass passes the guitar through with master attenuation.
4. Stop input before disconnecting the device. The header has dedicated buffer buttons. Changing the size while playing briefly restarts input. Device uses the interface setting. The status line shows the actual frame count. Settings contains New chain and Open presets. OpenPedals requests 64 frames by default. Try 128 if audio crackles. The buffer is shared with other iRig clients. OpenPedals tries to restore its previous value on stop.

## Sounds

- **Wild West — High Noon.** Use the bridge pickup. A bright boost and light compression feed a small combo and mid EQ. Tremolo pulses at about 3.7 Hz, tape echo adds a 115 ms slap, and spring reverb lets the sound trail away. Lower Spring Mix for a drier country twang.

OpenPedals starts on Sometimes with the saved 8768D settings. The matching saved file stays on disk.

- **Badfinger — Baby Blue.** For the opening riff, start on the bridge pickup with volume 10 and tone 8. String clarity and compression feed two paths. The top path adds amp crunch and midrange bite. The bottom adds a cleaner doubled attack. Move the mix toward the bottom for more chime. Tape and a short plate finish the sound.

- **Love — Alone Again Or.** Start on the bridge pickup with volume and tone at 10. Pick the bass lightly. String clarity trims the lows before compression and adds ring around 1 kHz. Reduce Bass cut if the sound gets thin, or lower Ring if the high strings sound too sharp. Acoustic emphasizes the pick attack, followed by compression, tape and a short plate tail.

- **Cleaners from Venus — Jangle.** The name describes the tone in the memo. Start on the bridge pickup. A treble boost, compression and a mid lift around 930 Hz feed a dry signal plus a gently pitch-shifted copy. Chorus Mix controls the shimmer. Tape saturation, a short echo and plate reverb finish the sound.
- **Eric Clapton — Why Does Love Got to Be So Sad?** The blue preset targets the 1970 studio lead. Start with bridge pickup, volume 10 and tone 10. Compression and treble boost push softer notes into breakup, with two broad lifts around 1.45 and 2.69 kHz after the combo. Lower Boost Gain for clearer chords. This is an interpretation of the Strat and Champ setup described by [engineer Chuck Kirkpatrick](https://www.guitarworld.com/features/eric-clapton-in-the-1970s).
- **Eric Clapton — While My Guitar Gently Weeps.** Use the neck pickup. Pickup shaping, compression, preamp, combo, mid EQ, tape saturation, doubling and plate reverb run left to right.
- **My Bloody Valentine — Sometimes.** The same strum enters two rows. Clean carries compression and doubling. Muff carries fuzz, RAT distortion and a small amp. Their mix starts at 19% clean and 81% distorted. The EQ and plate after Mix affect both.

## Edit a chain

One row means each pedal feeds the next. Click **Add pedal** to add an effect. Click a pedal, then toggle **Enabled** to hear what it adds. **Edit pedal** lets you replace, reorder or remove that pedal. Pedal level 50 leaves its output unchanged. Higher settings drive the next pedal harder.

Choose **Edit pedal → Split before this pedal** to send the same signal down two rows. Everything before Split affects both copies. The top row starts with the selected pedal and the bottom row starts as a direct connection. Pick **Add pedal → Bottom row** to add effects there.

The percentages at Mix show how much each row contributes. Slide fully left to hear only the top row or fully right for only the bottom. Everything after Mix affects the combined sound. Use **Edit pedal → Move to** to move a pedal between rows or outside the split. **Make one chain** runs both rows in series, top first.

There are 23 effects and up to 16 independent slots. The models are approximations. Leave Cabinet filter out when using a real guitar speaker unless you want extra filtering.

## Files

Save copy writes to ~/Library/Application Support/OpenPedals/Presets. Each JSON file needs a unique name, track, hint, level and routing. Routing contains a blend percentage and a list of blocks in path order. Paths 0, 1, 2 and 3 correspond to shared input, top, bottom and shared output. Each block has an effect, path, a, b, level and enabled. The numbers a and b are the two effect controls, from 0 to 100. See Chain.swift for the mapping. Existing chain presets still load. Files without a chain are not playable.

Presets holds the bundled sounds. Inactive Presets holds the two Hendrix chains outside the app. To restore one, copy its JSON to the folder shown by Open presets. Reference memos stay outside the app.

ChainTest.cpp checks all effects, signal order, mixing, bypass, reset and concurrent control updates. The numerical tests do not measure live hardware latency.

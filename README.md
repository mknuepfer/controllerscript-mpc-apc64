# controllerscript-mpc-apc64

An MPC controller script that lets an Akai Professional **APC64** control the clip matrix of a
standalone Akai MPC. It is a pair of text files: `apc64.ini` (identifies the device by its MIDI
port) and `apc64.lua` (the logic). MPC loads the script automatically when the APC64 is connected.

> [!WARNING]
> The script has not been verified on hardware by Akai or the SDK authors. The APC64 note numbers
> and sysex messages come from third-party sources (see [Resources](#resources)), not from an
> Akai document. The MPC scripting interface is subject to change without notice.

## Features

- **Pads** launch the clips of an 8x8 window onto the MPC clip matrix. Pad colours follow the
  MPC channel colours (empty slots dim, playing clips white, unused channels off).
- **Play / Stop / Record** drive the MPC transport, and their LEDs show the transport state.
- **Cursor buttons** move the clip matrix window by 1; **Shift + cursor** moves it by 8.
- **Scene launch 1-8** launch the scenes (rows) of the window.
- **Track select 1-8** select the channel at that position in the window; the buttons show the
  channel colour and which channel is selected.
- **Display** shows `MPC`, the selected channel name and the tempo.
- The lights are redrawn when the APC64 returns to Session mode.

## Files

| File | Purpose |
| --- | --- |
| [apc64.ini](apc64.ini) | Device definition. Uses only the `APC64 DAW (APC64)` MIDI port, as named by a standalone MPC. |
| [apc64.lua](apc64.lua) | The script. Constants for notes, colours and sysex are at the top. |

The Windows and macOS port names are not known, so the script is only expected to work on a
standalone MPC.

## Installation (standalone MPC)

1. In the MPC preferences, turn on **Enable Enhancements** and **Unverified Controller Scripts**.
2. Copy both files into the `Devices` folder inside `MPC Documents` on the internal storage, for
   example over SSH:

   ```sh
   for f in apc64.ini apc64.lua; do
     ssh root@<mpc-ip> "cat > '/storage/MPC Documents/Devices/$f'" < "$f"
   done
   ```

3. Restart the MPC, or turn **Unverified Controller Scripts** off and on again, then connect the
   APC64.

MPC shows no error if a script is rejected. If nothing happens, check in this order: the port name
matches exactly, the enhancement is on, then the APC64 display no longer reads "Please Connect to
Ableton Live".

## Using the MPC SDK

The [MPC SDK](https://github.com/inmusic-software/mpc-sdk) is the authority for writing scripts. It
is kept outside this repository, in `../../mpc-sdk`. Read these before changing the script:

- `AGENTS.md` - how to use the SDK and the rules for agents.
- `features/code/midi-controller-scripts/README.md` - overview and quick start.
- `features/code/midi-controller-scripts/docs/controller-scripting-guide.md` - file layout,
  required callbacks, mappings, listeners and pitfalls.
- `features/code/midi-controller-scripts/docs/api-reference.md` - every object, property and
  function a script may use. Do not use members that are not listed there.
- `features/code/midi-controller-scripts/skills/write-mpc-controller-script/SKILL.md` - the
  step-by-step workflow, including a hand-check list.

Conventions the script follows:

- The Lua table is named after the file (`apc64`), and the same name is the listener id.
- MIDI channels and all interface indices are zero-based; Lua tables are one-based.
- Everything added in `OnLoad` (mappings, listeners, sysex handling, lights) is removed in
  `OnUnload`.
- Nothing at file scope touches `mpc`, sends MIDI or adds mappings.

## Using the SDK checker

`check_controller_script.py` checks an `.ini` / `.lua` pair. It applies MPC's `.ini` acceptance
rules, lints the script, and warns about `mpc.` and device members that are not in the API
reference. It runs `luac -p` as a Lua syntax check if Lua 5.4 is installed; otherwise it prints a
`NOTE:` that the check was skipped. It needs Python 3.

From this repository's root, assuming the SDK is at `../../mpc-sdk`:

```sh
python ../../mpc-sdk/features/code/midi-controller-scripts/skills/write-mpc-controller-script/check_controller_script.py --strict apc64.ini
```

Use `--strict` so that warnings fail too. A clean run prints `0 error(s), 0 warning(s)`. Run it
after every change, and run it with `--help` for all options. The checker cannot verify call
arguments or what happens on the device, so also check the changes by hand with the list in
`SKILL.md`.

## Resources

- [MPC SDK](https://github.com/inmusic-software/mpc-sdk) - specification, guide, API reference,
  example script and the checker.
- [Ableton Live 12 MIDI Remote Scripts](https://github.com/gluon/AbletonLive12_MIDIRemoteScripts)
  (unofficial copy, `APC64/` folder) - note numbers, LED channels and the sysex header of the APC64.
- [padcoach](https://github.com/alexgorbatchev/padcoach) - third-party APC64 protocol notes: the
  DAW mode and pad mode sysex, and the 128-entry LED colour palette.
- [APC64 User Guide](https://cdn.inmusicbrands.com/akai/APC64/APC64%20-%20User%20Guide%20-%20v1.0.pdf) -
  Akai's manual for the device.

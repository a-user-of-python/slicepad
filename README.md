# SlicePad

A basic slicer for the **Bambu Lab A1 mini** (with AMS lite), built for iPad.
Import an STL, preview it in 3D, slice it with the A1 mini's own G-code
sequences and profiles researched from Bambu Studio's open source, and send
the result to the printer over WiFi — **no Bambu account involved**.

📖 The full research behind the G-code, the file format, the flow numbers
and the LAN protocol is in [RESEARCH.md](RESEARCH.md).

## What it does

- **STL import** (binary + ASCII) through an in-app file browser over the
  app's own Documents folder — see *Getting an STL into the app* below —
  with a Metal 3D preview — orbit, pinch zoom, pan — plus a toolpath view
  with a layer slider.
- **Slicing** with the `0.20mm Standard @BBL A1M` profile as the baseline:
  perimeters (2 walls by default), grid infill (15 %), solid top/bottom
  shells, optional skirt/brim. Layer height, walls, infill, temps, flow
  ratio and brim are adjustable.
- **Real A1 mini G-code**: the start/end sequences are Bambu Studio's own
  A1 mini templates, rendered with this print's values — AMS lite load
  bracket (`M620/M621`), bed levelling, the printer's own extrusion
  calibration block, and the end-of-print unload.
- **Flow enforced the way Bambu Studio does it**: every extrusion move is
  clamped to the selected filament's volumetric limit (Bambu PLA Basic
  21 mm³/s, Generic PLA 12, Bambu PETG Basic 13). No pressure-advance
  commands — the A1 calibrates flow on-device.
- **Time estimate** from an acceleration-aware planner over the emitted
  moves, shown in the app and written into the file header.
- **Output: `.gcode.3mf`** — the container the A1 mini needs for AMS use,
  preview and WiFi start (plain `.gcode` can't drive the AMS; the research
  explains why). A plain `.gcode` export is included too, labelled
  **“Export .gcode — External spool only — no AMS”**; it is the same
  G-code that goes inside the `.gcode.3mf`, never a re-slice. Every
  finished slice is saved into the app's folder automatically and can
  be exported through the share sheet, so getting files out never
  depends on the Files folder or the system document picker.
- **WiFi send + AMS sync**: discovers the printer on the LAN (or takes an
  IP), reads the AMS lite's loaded filaments (type, colour, preset) and
  printer status over MQTT, uploads the sliced file over FTPS and can
  start the print — all with LAN Only Mode + Developer Mode and the
  printer's LAN access code. **No Bambu account, no cloud.**

## What it deliberately doesn't do (v1)

- No supports, no variable layer height, no ironing, no multi-filament
  prints in one job (one AMS slot per print), no tree/organic anything.
- AMS lite remaining-% is never shown: the printer doesn't report it.
- Time estimates are estimates — first prints will show how close.

## Getting an STL into the app

The iOS system document picker doesn't open reliably on every install,
so the primary import path doesn't use it:

1. **Open SlicePad once after installing it.** On every launch
   SlicePad makes sure its folder contains a sample model
   (`Example Cube.stl`, a 20 mm cube — handy for a first test slice):
   the file is written whenever it is missing, whatever else the
   folder already holds, and if the write ever fails the app says so
   in its status line and log instead of staying silent.
2. In the **Files** app, copy your `.stl` into **On My iPad → SlicePad**
   (the app's shared Documents folder).
3. In SlicePad, tap **Open STL** and pick the file from the in-app list.

Sharing works too: from Files, a Safari download or anywhere else, use
**Share → Open in SlicePad** and the file loads directly (it also lands
in the in-app list). The toolbar's **System File Picker** button remains
as a fallback for installs where the standard picker works.

Sliced files land in the same folder automatically
(`<name>.gcode.3mf` and `<name>.gcode`) and are listed in the same
**Open STL** screen under **Sliced output**, each with its own Share
button — so even on an install where the Files folder never appears,
the in-app list plus the share sheet always provide a way in and out.

### File sharing: what was actually wrong (fixed in v1.3)

v1.2 tried to make the Files folder appear by seeding a sample STL on
launch, and on a real iPad the folder still never showed. Checking the
shipped v1.2 IPA and the code showed the plist was never the problem —
`UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` are both
present and true in the built app, and the seed code is in the binary.
The real defects were in the app's own logic:

1. **The seed could skip itself forever.** It only wrote when *no* STL
   existed anywhere in the folder, Inbox included. One file delivered
   earlier through “Open in” (which lands in `Documents/Inbox`) — or
   anything copied in while testing v1.1 — tripped that condition on
   every launch, so the write the folder depended on never happened.
2. **Write failures were invisible.** Directory creation used `try?`
   and a failed file write returned a plain `false` that nobody
   logged. If the write ever failed, there was no trace anywhere.
3. **Sliced output never reached the folder at all.** Exports existed
   only in the temporary folder behind the share sheet, or behind the
   “Save” buttons, which use the system document exporter — the same
   system document UI that doesn't open on every install. Nothing was
   ever written into Documents after slicing, so even a working Files
   folder would have shown no output files.

v1.3 fixes all three: the seed file is guaranteed (written whenever
that one file is missing; outcomes logged, failures shown in the UI),
every slice is saved into the folder and listed in-app, and export is
share-sheet-first with a separate, clearly labelled plain-G-code
option. The old Save buttons were removed — the share sheet already
includes “Save to Files”, without depending on the broken picker.

### v1.3.3: embed the real model geometry in the .gcode.3mf

First successful WiFi send (v1.3.2, 2026-11-15) reached the printer,
which rejected the job: "Task stopped because the device was unable
to parse the file. Please resend your job. [0500-4003 010800]".
Diffing the shipped file against the genuine Bambu Studio golden
export convicted the package's model side: SlicePad shipped an EMPTY
`3D/3dmodel.model` (no object, no build item) and no mesh file at
all, while `model_settings.config` referenced object id 2 — a
structurally broken 3MF. (Cleared in the same audit: zip structure
and CRCs, G-code md5, the thumbnail PNG, and `printer_model_id`
"N1", which is the A1 mini's real id from its machine profile; the
golden's "" is a Studio CLI quirk.) v1.3.3 embeds the mesh exactly
as Studio does: `3D/Objects/object_1.model` with the deduplicated,
bbox-centred mesh, a `3dmodel.model` whose object id 2 components
that file and whose build item places it at the plate bbox min,
`3D/_rels/3dmodel.model.rels`, and the golden's per-part block
(matrix, source offsets, mesh_stat) in `model_settings.config`.
Harness regression tests assert the whole cross-reference web.

### v1.3.2: send-over-WiFi crash fix

First device report of a WiFi send (2026-11-15): the app crashed the
moment Send was tapped. The crash report (SlicePad 1.3.1 build 5)
convicted the FTP control-channel reply parser: EXC_BREAKPOINT in
`FTPUploader.drainBuffer` via `_StringGuts.validateCharacterIndex` —
the old code split the reply stream with String indices
(`range(of:)` / `removeSubrange`) on a mutating buffer, re-entered
from its own reply-waiter chain, and trapped on an invalid character
index as the printer's first replies arrived. v1.3.2 replaces it
with `FTPReplyBuffer` (Core): raw byte offsets only, lines decoded
once complete, no String indices, non-re-entrant drain. The harness
gained regression tests for the framings involved (split chunks,
split CRLF, pipelined and multi-line replies, bare LF, non-UTF-8
bytes). Also hardened while there: the PASV reply parser now
validates every field as a byte (0–255) before the port is used as a
UInt16, and the NWEndpoint port force-unwrap is gone.

### v1.3.1: bed-type selector fix

The bundled `project_settings.config` is Bambu Studio's own output
for a baseline job that used the Cool Plate, so its `curr_bed_type`
selector said “Cool Plate” — while the G-code header, the plate
metadata and the bed temperatures SlicePad emits all target the
A1 mini's default Textured PEI Plate. The per-slice patcher updated
the textured-plate temperatures but missed the selector itself.
v1.3.1 sets the selector to “Textured PEI Plate” in both the bundled
file and the patcher, and the CI gate now fails the build if the
packaged app's bundled settings name any other plate. (The printer
takes its plate/Z behaviour from the G-code and its own plate
detection, so this never affected a print; it made the settings file
contradict the G-code inside the same container.)

## Printer setup (one time)

1. On the A1 mini: **Settings → Network → LAN Only Mode: ON**, and
   **Developer Mode: ON** (needed for third-party upload/start;
   firmware ≥ 01.05.00.00). This disconnects Bambu Handy/cloud while on.
2. Read the printer's **IP address**, **serial number** and **LAN access
   code** from its screen.
3. In SlicePad's Printer tab, enter them (or tap Discover). The access
   code is stored in the iPad Keychain only.

Or skip WiFi: export the `.gcode.3mf`, copy it to the **root of a FAT32
microSD card**, and start it from the printer's touchscreen.

## Status

⚠️ **Printer verification pending.** The slicer core is validated by host
tests in CI (geometry bounds, volumetric-cap audit, template rendering,
3MF structure). The output has been researched from Bambu's own sources,
but no SlicePad file has been printed yet — the first test print on a
real A1 mini is what promotes this from "researched" to "verified".

## Building

Unsigned IPA via GitHub Actions (`.github/workflows/build-ipa.yml`):
a host-test job compiles the slicer core with `swiftc` and runs the
validation harness; the build job produces an unsigned IPA on the free
standard `macos-26` runner.

## Licence / credits

SlicePad's own code is Apache-2.0 (see LICENSE). The G-code templates in
`App/SlicePad/Resources/` are Bambu Lab's profile data from the
BambuStudio project (GPLv3) — they are printer configuration data,
reproduced so prints behave like Bambu Studio's own output; see
[RESEARCH.md](RESEARCH.md) for provenance.

# Atari TT030 Field Service Diagnostic: recovered source

The source for Atari's TT030 diagnostic cartridge, recovered from the ROM
images and laid out on the model of Atari's Falcon (Sparrow) diagnostic
source v1.12 (`reference/`). It **rebuilds both cartridge ROMs byte-for-byte**:

| Build | ROM | What it is |
|---|---|---|
| `BCH2016=0` | `TT Diagnostic v1.5.bin` | Atari, "TT Field Service Diagnostic Rev. 1.5", OCT 18, 1991, the last Atari release |
| `BCH2016=1` | `TT Diagnostic v1.6.bin` | Rev 1.5 plus a 2016 binary patch by Black Cat Hardware: TT-RAM sizing beyond 16 MB and 3-digit "MBytes" display |

**Read [Bug hunting in Atari's TT diagnostic cartridge](docs/BUG-HUNT.md)**,
a full review of the code: 122 findings, from crashes to tests that pass on
broken hardware.

Rev 1.4 (MAY 24, 1991) is a different build, with most of the code moved,
and this tree does not cover it.

To build the Rev 1.6 cartridge you don't need any ROM image: `make` produces
`build/ttdiag16.bin`, a 64 KB image for a cartridge EPROM (or a cartridge
emulator) at `$FA0000`.

## Layout

```
src/            the source: one file per module, as in Atari's tree
  ttdiag.s        single-unit master (includes every module)
  hdr.s           build switches (BCH2016, SINGLE)        [hand-written]
  hardware.s      TT030 register equates                  [hand-written]
  var.s           vectors + low-RAM variables             [generated]
  <module>.s      .text + .data for each module           [generated]
  ttdiag.ld       vlink script: text $FA0000, data $FAB000
docs/HARDWARE-REQUIREMENTS.md   what a TT must do for the cartridge to pass
docs/BUG-HUNT.md                bug-hunt article: 122 findings, the ten that matter
docs/bughunt/                   the full findings, with code and fixes
docs/KNOWN-ISSUES.md            pointer to the above, plus design limits
docs/modules/   per-module behaviour write-ups (hardware access tables,
                pass/fail criteria, timing windows, bus-error expectations)
tools/          generator and helpers
  ttgen.py        ROM images -> src/ (uses ttdis.py, ttcfg.py, notes/)
  ttcfg.py        ROM layout: modules, entry points, data tables
  notes/*.py      names, comments, block comments, variable names per module
  bin/            vasm (madmac syntax) built locally
reference/      Falcon diagnostic source v1.12 (the model) and its makefile
```

## ROM layout

The cartridge is 64 KB at `$FA0000`. Atari's linker (aln) put every module's
`.text` first, from `$FA0000`, then every module's `.data`, from `$FAB000`,
in the same module order. The gap is zero-filled and the end is `$FF`.

| | Rev 1.5 | Rev 1.6 |
|---|---|---|
| text | `$FA0000-$FA82A1` | `$FA0000-$FA8371` (Black Cat code appended) |
| data | `$FAB000-$FAED99` | `$FAB000-$FAEE0A` (new banner after the fonts) |

`$FA0000` holds `$FA52235F`, the diagnostic-cartridge magic that TOS checks
at reset. `$FA0004` is the cold-boot entry and `$FA0008` the entry from a
running TOS (`Super()`, then the test jump table at `$FA0012`).

## Building

Needs a C compiler, make, Python 3, and the assembler/linker vasm and vlink
by Volker Barthelmann and Frank Wille. Get the source of each from the
"Source" page of <http://sun.hasenbraten.de/vasm/> and
<http://sun.hasenbraten.de/vlink/>, then:

```sh
make tools VASM_SRC=vasm.tar.gz VLINK_SRC=vlink.tar.gz   # -> tools/bin/
make                          # build/ttdiag15.bin and build/ttdiag16.bin
make check                    # prove both identical to Atari's / BCH's ROMs
make -f Makefile.rmac check   # rmac + rln instead (untested, see the file)
```

A `vasmm68k_madmac` or `vlink` already on `$PATH` is used if `tools/bin`
has none, or set `AS=` / `LD=`. Some packaged vasm builds have no output
modules ("fatal error 17: could not initialize output module"); build your
own with `make tools`.

`make check` compares against the ROM images in the top directory if they
are there, otherwise against their SHA-1:

| ROM | SHA-1 |
|---|---|
| `TT Diagnostic v1.5.bin` | `43b8bdd1d2ac5c07a960d0ddf187460e0151f667` |
| `TT Diagnostic v1.6.bin` | `a728f1e380bdb545025ff34a9ddc391980e04dec` |

The ROM images are only needed for `make regen`. They are not in this
repository; dumps of the TT diagnostic cartridge circulate in the Atari
community under these names.

Assembly must not optimise (`-no-opt`): the ROM was built by MADMAC without
optimisation.

Data alignment: two modules' data starts on an odd address (color $FAC189,
hires $FAD033). That works only because their data is all `dc.b`. vasm
word-aligns a section that holds `dc.w`/`dc.l`, which would shift it by one
byte. Atari's aln did not align.

Twelve instructions are emitted as `dc.w`, with the instruction in a comment.
They are byte-immediate operations (`andi.b`, `subi.b`, `btst #n` …) whose
unused high byte is non-zero: Atari's assembler encoded `#~$f0` as `$FF0F`.
Modern assemblers write `$000F`.

## State of the annotation

The module docs refer to "the corpus": ATARI_ST_TECH_REF (V11 and V19), a
compiled Atari ST/TT/Falcon hardware reference, checked against data sheets
where they disagree. Register facts were checked against it, and where it
conflicts with what the code does, the docs say so.

- Every subroutine and entry point has a name. Atari's own names come from
  the matching Falcon modules, which are often line-for-line the same code.
- Every routine has a header comment, and hardware accesses are commented.
- Low-RAM variables are named in `var.s`.
- Names and comments are reconstructions. Where a Falcon routine matched,
  the label is Atari's; elsewhere it is descriptive.
- Bugs found in Atari's original code are in docs/BUG-HUNT.md and the module docs (e.g.
  the SCSI status path leaves a word on the stack, and the RTC handler reads
  register B instead of C). They are reproduced faithfully: the source must
  rebuild the ROM.

## Regenerating

`src/` (except the hand-written files) is generated:

```sh
make regen                    # ROM images + tools/ttcfg.py + tools/notes -> src/
make check
```

While the goal is still the original ROM, improve names and comments in
`tools/notes/<module>.py` (or the layout in `tools/ttcfg.py`), regenerate,
and check. See `tools/notes/README.md`. `regen` refuses to overwrite a
source file that was edited by hand (`src/.generated` records what it
wrote); `make regen FORCE=1` overrides.
Every generated line carries its ROM address (`; FA1234`) for comparison
with logic-analyser traces and emulator logs.

## Making a better version

This tree exists so the TT diagnostic can be fixed up and extended, as the
Falcon diagnostic has been. Suggested way to start:

1. **Keep the original.** Put the tree under version control and tag it
   while `make check` still reports IDENTICAL, so every change can be
   compared with Atari's code.
2. **Switch to hand-editing.** From then on edit `src/*.s` directly and stop
   using `make regen`; the notes and generator have done their job. The
   `; FA1234` column keeps showing where each line was in the original ROM.
   That is useful for comparing against 1.5, but it goes stale for new code.
3. **Choose what to build.** Pass `BCH2016=1` (TT-RAM sizing up to 1 GB, a
   size printer that handles any number) or start from 1.5. For new work, the
   Black Cat changes are worth keeping.
4. **Build.** `make all` builds without comparing against the ROMs. Prefer
   the single-unit build (`make single`, `src/ttdiag.s`): with one object,
   module data can't be shifted by linker alignment.
   - The ROM version string is in `menu.s` (Rev 1.5) or `bch2016.s`
     (Rev 1.6).
   - Text currently ends at $FA82A2/$FA8372 and data is fixed at $FAB000
     (`src/ttdiag.ld`). If the code grows past that, move the data or use a
     larger image (`ROMSIZE=0x20000`; check that the TT decodes 128 KB at
     the cart port first).
   - Keep assembling with `-no-opt` until a change needs otherwise: some
     timing loops are calibrated to the exact instructions.
5. **Fix things.** Start with `docs/BUG-HUNT.md` (crashes, hangs and false
   passes, with addresses, code and suggested fixes) and the "Differences/Unresolved" sections
   of `docs/modules/*.md`. The biggest single improvement for today's TTs
   (accelerators, clones, FPGA re-implementations) would be replacing the
   CPU-speed loops with MFP-timer-based time-outs; see
   `docs/HARDWARE-REQUIREMENTS.md` §6-7.
6. **Use the Falcon source.** `reference/` shows what Atari changed in
   these same modules a year later (e.g. the SCSI status
   path pops its stack word). Several TT bugs are already fixed there.

## Rights

The 68000 code and data in `src/` are Atari Corp.'s TT diagnostic (1991),
plus Black Cat Hardware's 2016 Rev 1.6 patch, recovered from the cartridge
ROMs; `reference/` holds Atari's Falcon diagnostic source v1.12 as it has
circulated in the community. This repository claims no rights to either. It
is published for preservation, and so the TT diagnostic can be maintained
for TT owners. The recovery tools in `tools/`, the build files and the
documentation are new work.

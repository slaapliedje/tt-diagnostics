# tools/notes/audio.py - A: PSG tone sweep and DMA sound test
# Falcon equivalent: AUDIO.S (audiotst, dmasnd, sound by Allan Pratt).

MODULE_DOC = {"audio": """
A: PSG and DMA sound test.  Listening/oscilloscope test: nothing is
measured except the DMA sound frame counter (timer A) against a 5 s
time-out.  Entered from the menu ('A'), cartridge jump table $FA0026.
Falcon equivalent: AUDIO.S audiotst/dmasnd/sound; on the TT the LMC1992
microwire writes (voltone/mwwrite) are live, on the Falcon stubbed out.

1. sndoff, 20001-iteration dbra pause, PSG port A = $26 (bit 6 clear),
   LMC1992: master 0 dB, L/R 0 dB, treble/bass flat, mix PSG+DMA.
2. PSG sweep, channels A, B, C: tone period $4E2 (100 Hz) down to $009
   (13.9 kHz), amplitude 12, 1001-iteration dbra per step.
3. dmasnd: mono 1 kHz (50 kHz rate) cycling master volume; key ->
   stereo 1 kHz/500 Hz (25 kHz) cycling L/R balance; key -> 12.5 kHz
   square, treble +2..-10 dB; key -> 52 Hz sine at 6.25/12.5 kHz, bass
   flat..-10 dB; key -> master volume -80 dB (mute).  ESC aborts.
Only failure: 'DMA sound timed-out' (mono and stereo parts only) if
timer A, counting DMA-sound frame ends on TAI, does not reach the
requested cycle count within 240 timer B periods (5.0 s).
Data: the first descriptor (sndmono) is at $FAC99E, inside the serial
module's data range.
"""}

NAMES = {
    0xFA327E: "audiotst",
    0xFA32E2: "chans",
    0xFA32EA: "sweep",
    0xFA32F4: "aud2",
    0xFA3310: "sound1",
    0xFA3344: "sndoff",
    0xFA336A: "nxtsound",
    0xFA33A4: "nxtsound1",
    0xFA33DE: "dspchn",
    0xFA3408: "dmasnd",
    0xFA3466: "snd4m0",
    0xFA346A: "snd4m1",
    0xFA34A8: "snd4md",
    0xFA34C6: "snd4s0",
    0xFA34CA: "snd4s1",
    0xFA3516: "snd4sd",
    0xFA3548: "snd12k",
    0xFA358A: "snd12x",
    0xFA35A8: "snd50",
    0xFA3600: "snd50k0",
    0xFA360C: "sndx",
    0xFA361C: "snderr",
    0xFA3628: "gensnd",
    0xFA363A: "grnsound",
    0xFA367A: "redsound",
    0xFA3680: "swep0",
    0xFA36A4: "swep",
    0xFA36DE: "nospeak",
    0xFA36F8: "yespeak",
    0xFA3712: "mwwrite",
    0xFA371C: "mwwait1",
    0xFA3722: "mwwait2",
    0xFA372C: "voltone",
    0xFA3732: "sound",
    0xFA378A: "settimera",
    0xFA37AC: "sndloop",
    0xFA37D6: "notzero",
    0xFA37DC: "used6",
    0xFA37EC: "notimera",
    0xFA3820: "sndrtn",
    # data
    0xFAC99E: "sndmono",
    0xFAC9A8: "sndster",
    0xFAC9B2: "sndtrb",
    0xFAC9BC: "sndbas",
    0xFAC9D0: "m1k3",
    0xFACBE4: "tonetb1",
    0xFACBE7: "tonetb2",
    0xFACBEA: "tonetb3",
    0xFACBEE: "mstvol",
    0xFACBFE: "vol_lf",
    0xFACC0E: "vol_rt",
    0xFACC1E: "tontrb",
    0xFACC32: "tonbas",
    0xFACC46: "audiom",
    0xFACC66: "audmsg",
    0xFACC72: "chn1",
    0xFACC7C: "chn2",
    0xFACC86: "chn3",
    0xFACC90: "dsndm",
    0xFACCC8: "snderm",
    0xFACCDE: "snd4mm",
    0xFACCF0: "snd4sm",
    0xFACD0C: "bassm",
    0xFACD1F: "trebm",
}

BLOCKS = {
    0xFA327E: """audiotst: A - PSG sweep on channels A, B, C, then DMA sound
(Falcon AUDIO.S audiotst).  All registers saved at $2000 and reloaded
on exit (including sp).  Sets consol bit 7 (return to menu at once).
LMC1992 set to: master 0 dB ($E8), left 0 dB ($154), right 0 dB
($114), treble flat ($86), bass flat ($46), mix PSG+DMA ($01).
Sweep: period 1250 (2 MHz/16/1250 = 100 Hz) down to 9 (13.9 kHz),
one step per 1001-iteration dbra; no measurement, no failure.""",
    0xFA3344: "sndoff: PSG amplitude registers 8, 9, 10 = 0 (all channels off).",
    0xFA336A: """nxtsound: start a tone.
in : d2 = channel 0-2 (A-C), d6 = fine period, d7 = coarse period
Mixer (reg 7) = tonetb1[d2] (tone on for that channel only), period
registers tonetb2[d2]/+1, amplitude tonetb3[d2] = 12.""",
    0xFA33A4: "nxtsound1: as nxtsound but amplitude 15 (maximum).",
    0xFA33DE: """dspchn: print 'Channel A/B/C' (audmsg[d2]) at column 0, row 1,
saving and restoring the cursor.""",
    0xFA3408: """dmasnd: DMA sound part (Falcon dmasnd).  Disables MFP channel 15
(GPIP7 mono detect / DMA sound) for the test, copies the waveforms to
$40000 ($215 words = 1066 bytes from m1k3; the source block is only
$214 bytes, the copy over-runs into the tables after it, harmless).
LMC1992: L/R 0 dB, treble/bass flat, mix = DMA only ($02).
Each step plays a descriptor (address, cycles, mode) with sound; the
mono and stereo steps fail on time-out ('DMA sound timed-out').""",
    0xFA3466: """snd4m0: mono 1 kHz.  48-sample sine at 50066 Hz (mode $83) = 1043
Hz, 800 cycles per volume step; master volume mstvol[] = -80, -48,
-32, -16, -8, 0, 0, 0 dB.""",
    0xFA34C6: """snd4s0: stereo 1 kHz/500 Hz, 48 frames at 25033 Hz (mode $02),
800 cycles per step; left vol_lf[] -40..0 dB, right vol_rt[] 0..-40.""",
    0xFA3548: """snd12k: 12.5 kHz square (8 bytes at 50066 Hz mono), 3000 cycles
per step; treble tontrb[]+$80: 7..1 = +2..-10 dB.  No error check.""",
    0xFA35A8: """snd50: 52 Hz sine, 120 bytes at 6258 Hz ($80) then 240 bytes at
12517 Hz ($81), 10 cycles each; bass tonbas[]+$40: 6..1 = 0..-10 dB.
No error check.""",
    0xFA360C: """sndx: master volume $C0 (-80 dB), re-enable MFP channel 15.""",
    0xFA3628: """gensnd: pass/fail sound (menu).  Palette 0 = red ($500): redsound
(sweep all 3 channels); otherwise grnsound (single 100 Hz tone).""",
    0xFA363A: """grnsound: speaker on, LMC1992 master/left/right 0 dB, mix PSG+DMA,
channel A 100 Hz at amplitude 15 for 101 x wait, speaker off.""",
    0xFA367A: """redsound: fast PSG sweep (101-iteration dbra per step) on all
three channels at amplitude 15, then speaker off.""",
    0xFA36DE: """nospeak: PSG port A (reg 14) bit 6 := 1.  Read via $FF8800.  The
TT diag uses bit 6 (GI_GPO) as internal-speaker control, 1 = off.""",
    0xFA36F8: "yespeak: PSG port A bit 6 := 0 (internal speaker on).",
    0xFA3712: """mwwrite: write d0 to the microwire (LMC1992 at address 10).
mwmask ($FF8924) = $7FF, mwdata ($FF8922) = d0, then wait until mwdata
reads 0 and mwmask reads $7FF again.  NO time-out: if the microwire
does not shift out, this hangs (also at power-up, $FA039E).""",
    0xFA372C: "voltone: d0 |= $400 (LMC1992 device address %10), mwwrite.",
    0xFA3732: """sound: play DMA sound (Allan Pratt).  No interrupts are taken:
IERA bits 5/0 set, IMRA bits 5/0 clear, IPRA polled.
in : a0 -> {long length, bytes}, d0 = mode ($FF8920), d1 = cycles
out: Z=1 done; Z=0 time-out (d0 is restored by movem, only the CCR
     carries the result)
Timer A: event count on TAI (DMA sound frame end, AER bit 4 = 0,
falling edge), reloaded with min(256, cycles left).  Timer B: /200,
data 0 (256) = 48 Hz; 240 periods = 5.0 s time-out.
DMA: control $FF8900 = 3 (play, repeat); at the end = 1 (play once
more) or 0 on time-out.""",
    0xFA3804: """BUG (also in the Falcon source): reads absolute address $1E, not
TADR, so the 'cycles not played' count is garbage (and discarded).""",
}

COMMENTS = {
    0xFA3284: "save d0-d7/a0-a7 at $2000",
    0xFA328E: "dsptst: title",
    0xFA3292: "PSG channels silent",
    0xFA3296: "20001 dbra: silent pause",
    0xFA32A8: "PSG register 14: port A",
    0xFA32AC: "$26: bit 6 = 0 (speaker on), drives desel.",
    0xFA32B0: "LMC1992 master volume 0 dB",
    0xFA32B8: "LMC1992 left volume 0 dB",
    0xFA32C0: "LMC1992 right volume 0 dB",
    0xFA32C8: "LMC1992 treble flat",
    0xFA32D0: "LMC1992 bass flat",
    0xFA32D8: "LMC1992 mix: PSG + DMA sound",
    0xFA32E0: "channel A",
    0xFA32E6: "coarse period 4",
    0xFA32E8: "fine $E2: period $4E2 = 1250 = 100 Hz",
    0xFA32EE: "1001-iteration dbra per frequency step",
    0xFA32FE: "select amplitude register of channel",
    0xFA3304: "amplitude 0: tone off",
    0xFA3314: "stop at period 9 (13.9 kHz)",
    0xFA331C: "3 channels",
    0xFA332A: "LMC1992 master volume -80 dB",
    0xFA3332: "consol bit 7: back to menu at once",
    0xFA333E: "restore all registers incl. sp",
    0xFA3344: "PSG reg 8: channel A amplitude",
    0xFA334A: "= 0",
    0xFA3350: "PSG reg 9: channel B amplitude",
    0xFA335C: "PSG reg 10: channel C amplitude",
    0xFA3372: "PSG reg 7: mixer",
    0xFA337C: "tone enable for this channel only",
    0xFA338A: "fine period register",
    0xFA3390: "coarse period register",
    0xFA339E: "amplitude 12",
    0xFA33D8: "amplitude 15",
    0xFA33EE: "escjs: save cursor",
    0xFA33F6: "move_cursor column 0, row 1",
    0xFA33FE: "escks: restore cursor",
    0xFA3412: "channel 15: GPIP7 mono detect / sound",
    0xFA3414: "disint",
    0xFA3438: "LMC1992 mix: DMA sound only",
    0xFA3446: "waveforms copied to $40000",
    0xFA344C: "$215 words",
    0xFA3466: "volume index = 0",
    0xFA3478: "master volume step",
    0xFA3488: "play: 1 kHz mono, 800 cycles",
    0xFA348C: "time-out -> 'DMA sound timed-out'",
    0xFA3490: "constat: key pressed?",
    0xFA349E: "8 volume steps",
    0xFA34A8: "conin",
    0xFA34AC: "ESC ends the test",
    0xFA34BE: "LMC1992 master volume 0 dB",
    0xFA34D8: "left volume step",
    0xFA34E6: "right volume step",
    0xFA34F6: "play: stereo, 800 cycles",
    0xFA3556: "treble command $80 + 0..7",
    0xFA356A: "play: 12.5 kHz, 3000 cycles (no check)",
    0xFA35B6: "bass command $40 + 0..6",
    0xFA35C2: "10-byte descriptors",
    0xFA35D8: "play: 52 Hz, 10 cycles (no check)",
    0xFA360C: "LMC1992 master volume -80 dB",
    0xFA3616: "re-enable channel 15 (mono detect)",
    0xFA3628: "chkred: palette 0 = $500?",
    0xFA3668: "101 x wait (1000-count subq loop)",
    0xFA36A8: "101-iteration dbra per step",
    0xFA36E6: "PSG reg 14: port A",
    0xFA36EA: "read port A ($FF8800)",
    0xFA36EC: "bit 6 = 1: speaker off",
    0xFA36F4: "write port A",
    0xFA3706: "bit 6 = 0: speaker on",
    0xFA3712: "mwmask = $7FF (11 bits)",
    0xFA3718: "mwdata = command",
    0xFA371C: "wait: data shifted out (reads 0)",
    0xFA3722: "wait: mask rotated back to $7FF",
    0xFA372C: "LMC1992 address %10 in bits 10-9",
    0xFA373A: "$FF8900 = 0: stop DMA sound",
    0xFA373E: "$FF8920 mode: rate (b1-0), mono (b7)",
    0xFA3742: "length in bytes",
    0xFA3746: "d3 = end address",
    0xFA374C: "TACR = $10: reset/stop timer A",
    0xFA3752: "TBCR = $10: reset/stop timer B",
    0xFA3758: "IERA: timer A, B disabled",
    0xFA375E: "IMRA: timer A, B masked (polled only)",
    0xFA3764: "IPRA: clear timer A, B pending",
    0xFA376A: "IERA: timer A, B enabled (still masked)",
    0xFA3770: "AER bit 4 = 0: TAI on falling edge",
    0xFA3776: "TACR = 8: event count (DMA frame end)",
    0xFA377C: "last cycle is the 'play once more'",
    0xFA378A: "TADR = min(256, cycles)",
    0xFA378E: "end addr $FF890F/11/13 (+$FF890D)",
    0xFA3794: "start addr $FF8903/05/07 (+$FF8909)",
    0xFA3798: "$FF8900 = 3: play, repeat",
    0xFA379C: "TBDR = 0 (256)",
    0xFA37A2: "240 x 256 x 200 / 2.4576 MHz = 5.0 s",
    0xFA37A6: "TBCR = 7: /200, start",
    0xFA37AC: "IPRA bit 5: timer A (frames) done?",
    0xFA37B4: "clear timer A pending",
    0xFA37BE: "stop timer A",
    0xFA37C4: "stop timer B",
    0xFA37CA: "$FF8900 = 1: play once more, then stop",
    0xFA37D0: "Z=1: success",
    0xFA37DC: "stop timer A before reload",
    0xFA37E2: "reload count",
    0xFA37E6: "TACR = 8: event count again",
    0xFA37EC: "IPRA bit 0: timer B (time base)?",
    0xFA37F4: "clear timer B pending",
    0xFA37FE: "time-out: stop timer A",
    0xFA3804: "BUG: absolute $1E, not TADR",
    0xFA3808: "$FF8900 = 0: stop sound",
    0xFA380E: "stop timer B",
    0xFA381E: "Z=0 (normally): time-out",
    0xFA3820: "movem keeps the CCR",
}

VARS = {
    0x054C: ("volume", "w", "audio: volume/attenuation table index"),
    0x054E: ("cursnd", "w", "audio: bass descriptor index 0/1"),
}

SHARED_VARS = {
    0x0299: ("consol", "b", "console/menu flags; bit 7 = no key wait"),
    0x2000: ("savbuf", "l", "scratch save area (timer, hflop, audio regs)"),
}

# A: PSG and DMA sound test

Source: `src/audio.s` ($FA327E-$FA3826, data $FAC9A8-$FACD34; the first
descriptor `sndmono` sits at $FAC99E in the serial module's data). Notes in
`tools/notes/audio.py`. Falcon equivalent: `AUDIO.S` (audiotst, dmasnd, sound).

## 1. Purpose, how to run it, step order

Entry points: the menu key `A`, the cartridge jump table entry at $FA0026,
and audiotst at $FA327E. This is a listening and oscilloscope test. The
operator presses a key to move to the next part; ESC aborts.

1. All registers are saved at $2000 ($FA3284) and restored on exit,
   including sp ($FA333E).
2. sndoff, then a 20001-iteration dbra pause ($FA3296).
3. PSG port A is set to $26 ($FA32A8).
4. The LMC1992 is set up: master 0 dB, left/right 0 dB, treble and bass flat,
   mix PSG + DMA ($FA32B0-$FA32DC).
5. PSG sweep on channels A, B and C ($FA32E0-$FA3320):
   - tone period from $4E2 (2 MHz/16/1250 = 100 Hz) down to 9 (13.9 kHz);
   - amplitude 12;
   - 1001-iteration dbra per step.
6. dmasnd ($FA3408):
   - mono 1 kHz with cycling master volume;
   - after a key, stereo 1 kHz/500 Hz with cycling balance;
   - after a key, a 12.5 kHz square wave with treble steps;
   - after a key, a 52 Hz sine with bass steps;
   - after a key, master volume -80 dB.
7. On exit it sets consol bit 7 (return to the menu at once).

The same file also provides helpers used elsewhere:
- gensnd ($FA3628, the menu's pass/fail sound) with grnsound and redsound;
- nospeak ($FA36DE);
- voltone ($FA372C, also called at power-up from $FA039E-$FA03C6);
- nxtsound1 ($FA33A4, power-up $FA03D0);
- sndoff ($FA3344, keyboard test $FA2D9E).

## 2. Hardware accesses

| Address | Width | R/W | Value | Purpose | ROM |
|---|---|---|---|---|---|
| PSG select $FF8800 | b | W | 7, 8-10, 0-5, 14 | register select | passim |
| PSG data $FF8800 | b | R | | read port A (reg 14) | $FA36EA, $FA3704 |
| PSG write $FF8802 | b | W | mixer $FE/$FD/$FB, period, amplitude 12/15/0 | tone | $FA336A-$FA33DC |
| PSG reg 14 (port A) | b | W | $26; bit 6 set or cleared | bit 6 = 0 speaker on, 1 off (as the TT diag uses it) | $FA32AC, $FA36DE, $FA36F8 |
| mwmask $FF8924 | w | W, R | $7FF; poll until it reads $7FF again | microwire mask | $FA3712, $FA3722 |
| mwdata $FF8922 | w | W, R | $400 \| cmd; poll until it reads 0 | LMC1992 command | $FA3718, $FA371C |
| sndctrl $FF8900 | w | W | 0 stop, 3 play+repeat, 1 play once | DMA sound control | $FA373A, $FA3798, $FA37CA, $FA3808 |
| $FF8920 (sndctrl+$20) | w | W | $83, $02, $80, $81 | mode: bit 7 mono, bits 1-0 rate (6258/12517/25033/50066 Hz) | $FA373E |
| $FF8903/05/07 (+$FF8909) | movep.l | W | start << 8 | frame start; the 4th byte goes to $FF8909 (counter, read-only) | $FA3794 |
| $FF890D/0F/11/13 | movep.l | W | end | frame end; the first byte goes to $FF890D (counter low, read-only) | $FA378E |
| MFP TACR | b | W | $10, 8, 0 | reset; event count on TAI = DMA frame end; stop | $FA374C, $FA3776, $FA37E6 |
| MFP TADR | b | W | min(256, cycles left) | frames to count | $FA378A, $FA37E2 |
| MFP TBCR/TBDR | b | W | $10, then 0/7; 0 (=256) | 5 s time base | $FA3752, $FA379C, $FA37A6 |
| MFP IERA/IMRA/IPRA | b | RMW, W | IER bits 5 and 0 on, IMR bits off; IPRA written $DF/$FE | polled, no interrupt | $FA3758-$FA376A, $FA37B4, $FA37F4 |
| MFP AER bit 4 | b | RMW | 0 | TAI active on the falling edge | $FA3770 |
| RAM $40000-$40429 | w | W | waveform copy | DMA sound source (ST RAM) | $FA3446 |

The LMC1992 commands sent through voltone, with device address %10 = $400
added:

| Command | Meaning |
|---|---|
| $E8 | master volume 0 dB |
| $C0 | master volume -80 dB |
| $154 / $114 | left / right volume 0 dB |
| $86 / $46 | treble / bass flat |
| $01 | mix PSG + DMA |
| $02 | DMA only |
| mstvol $C0/$D0/$D8/$E0/$E4/$E8 | -80/-48/-32/-16/-8/0 dB |
| vol_lf $140-$154 | left -40 to 0 dB |
| vol_rt $114-$100 | right 0 to -40 dB |
| treble $80 + 7..1 | +2 to -10 dB |
| bass $40 + 6..1 | 0 to -10 dB |

## 3. Bus errors

No handler is installed. All of these must respond without a bus error:
- the DMA sound registers, including the writes to the read-only frame
  counter bytes $FF8909 and $FF890D produced by `movep.l`;
- the microwire registers;
- the PSG.

## 4. Interrupts

- None are taken. sound ($FA3732) polls IPRA: IERA bits 5 and 0 are enabled
  and IMRA bits 5 and 0 are masked.
- dmasnd disables MFP channel 15 (GPIP7 mono detect / sound, vector $13C) for
  the duration ($FA3414) and re-enables it at $FA3616.

## 5. Timing

- **Microwire handshake ($FA3712-$FA372A): no time-out.** After writing
  mwdata, the code waits until mwdata reads 0, then until mwmask reads $7FF.
  A reimplementation must shift the data register to 0 and rotate the mask
  back to its written value. Otherwise the cartridge hangs, at power-up
  ($FA039E) as well as in this test. The real STE/TT shifts at 1 MHz, about
  16 us per command.
- **DMA sound time-out ($FA37A2):** timer B at /200 with data 256 runs at
  48 Hz, so 240 periods = **5.0 s**.
  - Within that time timer A, counting DMA-sound frame ends on TAI, must
    reach the requested number of cycles (800 for mono and stereo).
  - At 50066 Hz with 48-byte frames this takes 0.77 s. Stereo at 25033 Hz
    with 96 bytes (48 frames) also takes 0.77 s.
  - Only the mono and stereo steps check for a time-out. Treble (3000 cycles
    of 8 bytes = 0.48 s) and bass (10 cycles) ignore it.
  - TAI must pulse once per completed frame (end of each loop of the
    buffer).
- The PSG sweep uses 1001-iteration dbra delays per step. This is pure
  pacing; nothing is measured.

## 6. Error messages

- "DMA sound timed-out" ($FA361C): sound returns Z=0 in the mono or stereo
  part. The test then ends, but palette/Fail is not set.

## 7. Differences from the Falcon AUDIO.S

- The TT's voltone and mwwrite are real code. On the Falcon they are stubs
  ("RWS/X").
- The Falcon programs the Falcon crossbar instead.
- The TT saves its registers at $2000 rather than in `templ`, and does not
  print "DONE!".
- The TT speaker control is port A bit 6; the Falcon uses bit 7.
- The `move.b tadr,d6` bug (reading absolute $1E) is present in both, at
  $FA3804. Its result is discarded anyway by the `movem` restore.

## 8. Unresolved

- Whether PSG port A bit 6 (GI_GPO) really switches the TT internal speaker
  is inferred from use only. The Compendium documents bit 6 as GPO
  ("internal speaker" only on the Falcon).
- The copy at $FA344C moves $215 words (1066 bytes) although the waveforms
  are only $214 bytes. Harmless.

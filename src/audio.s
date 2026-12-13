;----------------------------------------------------------------------------
; audio.s : A: PSG and DMA sound test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; A: PSG and DMA sound test.  Listening/oscilloscope test: nothing is
; measured except the DMA sound frame counter (timer A) against a 5 s
; time-out.  Entered from the menu ('A'), cartridge jump table $FA0026.
; Falcon equivalent: AUDIO.S audiotst/dmasnd/sound; on the TT the LMC1992
; microwire writes (voltone/mwwrite) are live, on the Falcon stubbed out.
;
; 1. sndoff, 20001-iteration dbra pause, PSG port A = $26 (bit 6 clear),
;    LMC1992: master 0 dB, L/R 0 dB, treble/bass flat, mix PSG+DMA.
; 2. PSG sweep, channels A, B, C: tone period $4E2 (100 Hz) down to $009
;    (13.9 kHz), amplitude 12, 1001-iteration dbra per step.
; 3. dmasnd: mono 1 kHz (50 kHz rate) cycling master volume; key ->
;    stereo 1 kHz/500 Hz (25 kHz) cycling L/R balance; key -> 12.5 kHz
;    square, treble +2..-10 dB; key -> 52 Hz sine at 6.25/12.5 kHz, bass
;    flat..-10 dB; key -> master volume -80 dB (mute).  ESC aborts.
; Only failure: 'DMA sound timed-out' (mono and stereo parts only) if
; timer A, counting DMA-sound frame ends on TAI, does not reach the
; requested cycle count within 240 timer B periods (5.0 s).
; Data: the first descriptor (sndmono) is at $FAC99E, inside the serial
; module's data range.

	.include	"hdr.s"

	.globl	audiotst,gensnd,grnsound,nospeak,nxtsound1,sndoff
	.globl	voltone
	.extern	chkred,conin,constat,disint,dspmsg,dsptst
	.extern	enabint,escjs,escks,move_cursor,wait

	.text			; $FA327E-$FA3826

; audiotst: A - PSG sweep on channels A, B, C, then DMA sound
; (Falcon AUDIO.S audiotst).  All registers saved at $2000 and reloaded
; on exit (including sp).  Sets consol bit 7 (return to menu at once).
; LMC1992 set to: master 0 dB ($E8), left 0 dB ($154), right 0 dB
; ($114), treble flat ($86), bass flat ($46), mix PSG+DMA ($01).
; Sweep: period 1250 (2 MHz/16/1250 = 100 Hz) down to 9 (13.9 kHz),
; one step per 1001-iteration dbra; no measurement, no failure.
audiotst:
	movea.l	#$2000,a0			; FA327E
	movem.l	d0-d7/a0-sp,(a0)		; FA3284  save d0-d7/a0-a7 at $2000
	lea.l	audiom.l,a5			; FA3288
	bsr.w	dsptst				; FA328E  dsptst: title
	bsr.w	sndoff				; FA3292  PSG channels silent
	move.l	#$4e20,d0			; FA3296  20001 dbra: silent pause
LFA329C:
	dbra	d0,LFA329C			; FA329C
	lea.l	psgwr.w,a1			; FA32A0
	lea.l	psgsel.w,a0			; FA32A4
	move.b	#$e,(a0)			; FA32A8  PSG register 14: port A
	move.b	#$26,(a1)			; FA32AC  $26: bit 6 = 0 (speaker on), drives desel.
	move.w	#$e8,d0				; FA32B0  LMC1992 master volume 0 dB
	bsr.w	voltone				; FA32B4
	move.w	#$154,d0			; FA32B8  LMC1992 left volume 0 dB
	bsr.w	voltone				; FA32BC
	move.w	#$114,d0			; FA32C0  LMC1992 right volume 0 dB
	bsr.w	voltone				; FA32C4
	move.w	#$86,d0				; FA32C8  LMC1992 treble flat
	bsr.w	voltone				; FA32CC
	move.w	#$46,d0				; FA32D0  LMC1992 bass flat
	bsr.w	voltone				; FA32D4
	move.w	#1,d0				; FA32D8  LMC1992 mix: PSG + DMA sound
	bsr.w	voltone				; FA32DC
	moveq	#0,d2				; FA32E0  channel A
chans:
	bsr.w	dspchn				; FA32E2
	moveq	#4,d7				; FA32E6  coarse period 4
	moveq	#-30,d6				; FA32E8  fine $E2: period $4E2 = 1250 = 100 Hz
sweep:
	bsr.w	nxtsound			; FA32EA
	move.l	#$3e8,d3			; FA32EE  1001-iteration dbra per frequency step
aud2:
	dbra	d3,aud2				; FA32F4
	movea.l	#tonetb3,a0			; FA32F8
	move.b	(a0,d2.w),$ffff8800.w		; FA32FE  select amplitude register of channel
	move.b	#0,psgwr.w			; FA3304  amplitude 0: tone off
	subq.b	#1,d6				; FA330A
	bcc.s	sound1				; FA330C
	subq.b	#1,d7				; FA330E
sound1:
	tst.w	d7				; FA3310
	bne.s	sweep				; FA3312
	cmpi.b	#9,d6				; FA3314  stop at period 9 (13.9 kHz)
	bne.s	sweep				; FA3318
	addq.b	#1,d2				; FA331A
	cmpi.b	#3,d2				; FA331C  3 channels
	blt.s	chans				; FA3320
	bsr.w	sndoff				; FA3322
	bsr.w	dmasnd				; FA3326
	move.w	#$c0,d0				; FA332A  LMC1992 master volume -80 dB
	bsr.w	voltone				; FA332E
	bset	#7,consol.w			; FA3332  consol bit 7: back to menu at once
	movea.l	#$2000,a0			; FA3338
	movem.l	(a0),d0-d7/a0-sp		; FA333E  restore all registers incl. sp
	rts					; FA3342

; sndoff: PSG amplitude registers 8, 9, 10 = 0 (all channels off).
sndoff:
	move.b	#8,psgsel.w			; FA3344  PSG reg 8: channel A amplitude
	move.b	#0,psgwr.w			; FA334A  = 0
	move.b	#9,psgsel.w			; FA3350  PSG reg 9: channel B amplitude
	move.b	#0,psgwr.w			; FA3356
	move.b	#$a,psgsel.w			; FA335C  PSG reg 10: channel C amplitude
	move.b	#0,psgwr.w			; FA3362
	rts					; FA3368

; nxtsound: start a tone.
; in : d2 = channel 0-2 (A-C), d6 = fine period, d7 = coarse period
; Mixer (reg 7) = tonetb1[d2] (tone on for that channel only), period
; registers tonetb2[d2]/+1, amplitude tonetb3[d2] = 12.
nxtsound:
	lea.l	psgsel.w,a1			; FA336A
	lea.l	psgwr.w,a2			; FA336E
	move.b	#7,(a1)				; FA3372  PSG reg 7: mixer
	movea.l	#tonetb1,a0			; FA3376
	move.b	(a0,d2.w),(a2)			; FA337C  tone enable for this channel only
	movea.l	#tonetb2,a0			; FA3380
	move.b	(a0,d2.w),d3			; FA3386
	move.b	d3,(a1)				; FA338A  fine period register
	move.b	d6,(a2)				; FA338C
	addq.b	#1,d3				; FA338E
	move.b	d3,(a1)				; FA3390  coarse period register
	move.b	d7,(a2)				; FA3392
	movea.l	#tonetb3,a0			; FA3394
	move.b	(a0,d2.w),(a1)			; FA339A
	move.b	#$c,(a2)			; FA339E  amplitude 12
	rts					; FA33A2

; nxtsound1: as nxtsound but amplitude 15 (maximum).
nxtsound1:
	lea.l	psgsel.w,a1			; FA33A4
	lea.l	psgwr.w,a2			; FA33A8
	move.b	#7,(a1)				; FA33AC
	movea.l	#tonetb1,a0			; FA33B0
	move.b	(a0,d2.w),(a2)			; FA33B6
	movea.l	#tonetb2,a0			; FA33BA
	move.b	(a0,d2.w),d3			; FA33C0
	move.b	d3,(a1)				; FA33C4
	move.b	d6,(a2)				; FA33C6
	addq.b	#1,d3				; FA33C8
	move.b	d3,(a1)				; FA33CA
	move.b	d7,(a2)				; FA33CC
	movea.l	#tonetb3,a0			; FA33CE
	move.b	(a0,d2.w),(a1)			; FA33D4
	move.b	#$f,(a2)			; FA33D8  amplitude 15
	rts					; FA33DC

; dspchn: print 'Channel A/B/C' (audmsg[d2]) at column 0, row 1,
; saving and restoring the cursor.
dspchn:
	movem.l	d0-d7,-(sp)			; FA33DE
	lea.l	audmsg.l,a6			; FA33E2
	lsl.w	#2,d2				; FA33E8
	movea.l	(a6,d2.w),a5			; FA33EA
	bsr.w	escjs				; FA33EE  escjs: save cursor
	moveq	#0,d0				; FA33F2
	moveq	#1,d1				; FA33F4
	bsr.w	move_cursor			; FA33F6  move_cursor column 0, row 1
	bsr.w	dspmsg				; FA33FA
	bsr.w	escks				; FA33FE  escks: restore cursor
	movem.l	(sp)+,d0-d7			; FA3402
	rts					; FA3406

; dmasnd: DMA sound part (Falcon dmasnd).  Disables MFP channel 15
; (GPIP7 mono detect / DMA sound) for the test, copies the waveforms to
; $40000 ($215 words = 1066 bytes from m1k3; the source block is only
; $214 bytes, the copy over-runs into the tables after it, harmless).
; LMC1992: L/R 0 dB, treble/bass flat, mix = DMA only ($02).
; Each step plays a descriptor (address, cycles, mode) with sound; the
; mono and stereo steps fail on time-out ('DMA sound timed-out').
dmasnd:
	lea.l	dsndm.l,a5			; FA3408
	bsr.w	dsptst				; FA340E
	moveq	#15,d0				; FA3412  channel 15: GPIP7 mono detect / sound
	bsr.w	disint				; FA3414  disint
	move.w	#$154,d0			; FA3418
	bsr.w	voltone				; FA341C
	move.w	#$114,d0			; FA3420
	bsr.w	voltone				; FA3424
	move.w	#$86,d0				; FA3428
	bsr.w	voltone				; FA342C
	move.w	#$46,d0				; FA3430
	bsr.w	voltone				; FA3434
	move.w	#2,d0				; FA3438  LMC1992 mix: DMA sound only
	bsr.w	voltone				; FA343C
	lea.l	m1k3.l,a0			; FA3440
	movea.l	#$40000,a1			; FA3446  waveforms copied to $40000
	move.w	#$214,d7			; FA344C  $215 words
LFA3450:
	move.w	(a0)+,(a1)+			; FA3450
	dbra	d7,LFA3450			; FA3452
	clr.w	d0				; FA3456
	move.w	#1,d1				; FA3458
	lea.l	snd4mm.l,a5			; FA345C
	bsr.w	dspmsg				; FA3462

; snd4m0: mono 1 kHz.  48-sample sine at 50066 Hz (mode $83) = 1043
; Hz, 800 cycles per volume step; master volume mstvol[] = -80, -48,
; -32, -16, -8, 0, 0, 0 dB.
snd4m0:
	clr.w	volume.w			; FA3466  volume index = 0
snd4m1:
	move.w	volume.w,d1			; FA346A
	lea.l	mstvol.l,a0			; FA346E
	move.w	(a0,d1.w),d0			; FA3474
	bsr.w	voltone				; FA3478  master volume step
	lea.l	sndmono.l,a1			; FA347C
	movea.l	(a1)+,a0			; FA3482
	move.l	(a1)+,d1			; FA3484
	move.w	(a1)+,d0			; FA3486
	bsr.w	sound				; FA3488  play: 1 kHz mono, 800 cycles
	bne.w	snderr				; FA348C  time-out -> 'DMA sound timed-out'
	bsr.w	constat				; FA3490  constat: key pressed?
	tst.w	d0				; FA3494
	bne.s	snd4md				; FA3496
	addi.w	#2,volume.w			; FA3498
	cmpi.w	#$10,volume.w			; FA349E  8 volume steps
	bne.s	snd4m1				; FA34A4
	bra.s	snd4m0				; FA34A6
snd4md:
	bsr.w	conin				; FA34A8  conin
	cmpi.b	#$1b,d0				; FA34AC  ESC ends the test
	beq.w	sndx				; FA34B0
	lea.l	snd4sm.l,a5			; FA34B4
	bsr.w	dspmsg				; FA34BA
	move.w	#$e8,d0				; FA34BE  LMC1992 master volume 0 dB
	bsr.w	voltone				; FA34C2

; snd4s0: stereo 1 kHz/500 Hz, 48 frames at 25033 Hz (mode $02),
; 800 cycles per step; left vol_lf[] -40..0 dB, right vol_rt[] 0..-40.
snd4s0:
	clr.w	volume.w			; FA34C6
snd4s1:
	move.w	volume.w,d1			; FA34CA
	lea.l	vol_lf.l,a0			; FA34CE
	move.w	(a0,d1.w),d0			; FA34D4
	bsr.w	voltone				; FA34D8  left volume step
	lea.l	vol_rt.l,a0			; FA34DC
	move.w	(a0,d1.w),d0			; FA34E2
	bsr.w	voltone				; FA34E6  right volume step
	lea.l	sndster.l,a1			; FA34EA
	movea.l	(a1)+,a0			; FA34F0
	move.l	(a1)+,d1			; FA34F2
	move.w	(a1)+,d0			; FA34F4
	bsr.w	sound				; FA34F6  play: stereo, 800 cycles
	bne.w	snderr				; FA34FA
	bsr.w	constat				; FA34FE
	tst.w	d0				; FA3502
	bne.s	snd4sd				; FA3504
	addi.w	#2,volume.w			; FA3506
	cmpi.w	#$10,volume.w			; FA350C
	bne.s	snd4s1				; FA3512
	bra.s	snd4s0				; FA3514
snd4sd:
	bsr.w	conin				; FA3516
	cmpi.b	#$1b,d0				; FA351A
	beq.w	sndx				; FA351E
	lea.l	trebm.l,a5			; FA3522
	bsr.w	dspmsg				; FA3528
	clr.w	volume.w			; FA352C
	move.w	#$e8,d0				; FA3530
	bsr.w	voltone				; FA3534
	move.w	#$154,d0			; FA3538
	bsr.w	voltone				; FA353C
	move.w	#$114,d0			; FA3540
	bsr.w	voltone				; FA3544

; snd12k: 12.5 kHz square (8 bytes at 50066 Hz mono), 3000 cycles
; per step; treble tontrb[]+$80: 7..1 = +2..-10 dB.  No error check.
snd12k:
	lea.l	tontrb.l,a0			; FA3548
	move.w	volume.w,d1			; FA354E
	move.w	(a0,d1.w),d0			; FA3552
	add.w	#$80,d0				; FA3556  treble command $80 + 0..7
	bsr.w	voltone				; FA355A
	lea.l	sndtrb.l,a1			; FA355E
	movea.l	(a1)+,a0			; FA3564
	move.l	(a1)+,d1			; FA3566
	move.w	(a1)+,d0			; FA3568
	bsr.w	sound				; FA356A  play: 12.5 kHz, 3000 cycles (no check)
	bsr.w	constat				; FA356E
	tst.w	d0				; FA3572
	bne.s	snd12x				; FA3574
	addi.w	#2,volume.w			; FA3576
	cmpi.w	#$14,volume.w			; FA357C
	bne.s	snd12k				; FA3582
	clr.w	volume.w			; FA3584
	bra.s	snd12k				; FA3588
snd12x:
	bsr.w	conin				; FA358A
	cmpi.b	#$1b,d0				; FA358E
	beq.w	sndx				; FA3592
	lea.l	bassm.l,a5			; FA3596
	bsr.w	dspmsg				; FA359C
	clr.w	volume.w			; FA35A0
	clr.w	cursnd.w			; FA35A4

; snd50: 52 Hz sine, 120 bytes at 6258 Hz ($80) then 240 bytes at
; 12517 Hz ($81), 10 cycles each; bass tonbas[]+$40: 6..1 = 0..-10 dB.
; No error check.
snd50:
	lea.l	tonbas.l,a0			; FA35A8
	move.w	volume.w,d1			; FA35AE
	move.w	(a0,d1.w),d0			; FA35B2
	add.w	#$40,d0				; FA35B6  bass command $40 + 0..6
	bsr.w	voltone				; FA35BA
	move.w	cursnd.w,d3			; FA35BE
	mulu.w	#$a,d3				; FA35C2  10-byte descriptors
	lea.l	sndbas.l,a1			; FA35C6
	movea.l	(a1,d3.w),a0			; FA35CC
	move.l	4(a1,d3.w),d1			; FA35D0
	move.w	8(a1,d3.w),d0			; FA35D4
	bsr.w	sound				; FA35D8  play: 52 Hz, 10 cycles (no check)
	addi.w	#1,cursnd.w			; FA35DC
	cmpi.w	#2,cursnd.w			; FA35E2
	bne.s	snd50				; FA35E8
	clr.w	cursnd.w			; FA35EA
	addi.w	#2,volume.w			; FA35EE
	cmpi.w	#$14,volume.w			; FA35F4
	bne.s	snd50k0				; FA35FA
	clr.w	volume.w			; FA35FC
snd50k0:
	bsr.w	constat				; FA3600
	tst.w	d0				; FA3604
	beq.s	snd50				; FA3606
	bsr.w	conin				; FA3608

; sndx: master volume $C0 (-80 dB), re-enable MFP channel 15.
sndx:
	move.w	#$c0,d0				; FA360C  LMC1992 master volume -80 dB
	bsr.w	voltone				; FA3610
	moveq	#15,d0				; FA3614
	bsr.w	enabint				; FA3616  re-enable channel 15 (mono detect)
	rts					; FA361A
snderr:
	lea.l	snderm.l,a5			; FA361C
	bsr.w	dspmsg				; FA3622
	bra.s	sndx				; FA3626

; gensnd: pass/fail sound (menu).  Palette 0 = red ($500): redsound
; (sweep all 3 channels); otherwise grnsound (single 100 Hz tone).
gensnd:
	bsr.w	chkred				; FA3628  chkred: palette 0 = $500?
	bne.s	LFA3634				; FA362C
	bsr.w	redsound			; FA362E
	bra.s	LFA3638				; FA3632
LFA3634:
	bsr.w	grnsound			; FA3634
LFA3638:
	rts					; FA3638

; grnsound: speaker on, LMC1992 master/left/right 0 dB, mix PSG+DMA,
; channel A 100 Hz at amplitude 15 for 101 x wait, speaker off.
grnsound:
	bsr.w	yespeak				; FA363A
	move.w	#$e8,d0				; FA363E
	bsr.w	voltone				; FA3642
	move.w	#$154,d0			; FA3646
	bsr.w	voltone				; FA364A
	move.w	#$114,d0			; FA364E
	bsr.w	voltone				; FA3652
	move.w	#1,d0				; FA3656
	bsr.w	voltone				; FA365A
	moveq	#0,d2				; FA365E
	moveq	#4,d7				; FA3660
	moveq	#-30,d6				; FA3662
	bsr.w	nxtsound1			; FA3664
	move.w	#$64,d1				; FA3668  101 x wait (1000-count subq loop)
LFA366C:
	bsr.w	wait				; FA366C
	dbra	d1,LFA366C			; FA3670
	bsr.w	nospeak				; FA3674
	rts					; FA3678

; redsound: fast PSG sweep (101-iteration dbra per step) on all
; three channels at amplitude 15, then speaker off.
redsound:
	bsr.w	yespeak				; FA367A
	moveq	#0,d2				; FA367E
swep0:
	moveq	#4,d7				; FA3680
	moveq	#-30,d6				; FA3682
	move.w	#$e8,d0				; FA3684
	bsr.w	voltone				; FA3688
	move.w	#$154,d0			; FA368C
	bsr.w	voltone				; FA3690
	move.w	#$114,d0			; FA3694
	bsr.w	voltone				; FA3698
	move.w	#1,d0				; FA369C
	bsr.w	voltone				; FA36A0
swep:
	bsr.w	nxtsound1			; FA36A4
	moveq	#100,d3				; FA36A8  101-iteration dbra per step
LFA36AA:
	dbra	d3,LFA36AA			; FA36AA
	movea.l	#tonetb3,a0			; FA36AE
	move.b	(a0,d2.w),$ffff8800.w		; FA36B4
	move.b	#0,psgwr.w			; FA36BA
	subq.b	#1,d6				; FA36C0
	bcc.s	LFA36C6				; FA36C2
	subq.b	#1,d7				; FA36C4
LFA36C6:
	tst.w	d7				; FA36C6
	bne.s	swep				; FA36C8
	cmpi.b	#9,d6				; FA36CA
	bne.s	swep				; FA36CE
	addq.b	#1,d2				; FA36D0
	cmpi.b	#3,d2				; FA36D2
	blt.s	swep0				; FA36D6
	bsr.w	nospeak				; FA36D8
	rts					; FA36DC

; nospeak: PSG port A (reg 14) bit 6 := 1.  Read via $FF8800.  The
; TT diag uses bit 6 (GI_GPO) as internal-speaker control, 1 = off.
nospeak:
	lea.l	psgwr.w,a1			; FA36DE
	lea.l	psgsel.w,a0			; FA36E2
	move.b	#$e,(a0)			; FA36E6  PSG reg 14: port A
	move.b	(a0),d0				; FA36EA  read port A ($FF8800)
	bset	#6,d0				; FA36EC  bit 6 = 1: speaker off
	move.b	#$e,(a0)			; FA36F0
	move.b	d0,(a1)				; FA36F4  write port A
	rts					; FA36F6

; yespeak: PSG port A bit 6 := 0 (internal speaker on).
yespeak:
	lea.l	psgwr.w,a1			; FA36F8
	lea.l	psgsel.w,a0			; FA36FC
	move.b	#$e,(a0)			; FA3700
	move.b	(a0),d0				; FA3704
	bclr	#6,d0				; FA3706  bit 6 = 0: speaker on
	move.b	#$e,(a0)			; FA370A
	move.b	d0,(a1)				; FA370E
	rts					; FA3710

; mwwrite: write d0 to the microwire (LMC1992 at address 10).
; mwmask ($FF8924) = $7FF, mwdata ($FF8922) = d0, then wait until mwdata
; reads 0 and mwmask reads $7FF again.  NO time-out: if the microwire
; does not shift out, this hangs (also at power-up, $FA039E).
mwwrite:
	move.w	#$7ff,mwmask.w			; FA3712  mwmask = $7FF (11 bits)
	move.w	d0,mwdata.w			; FA3718  mwdata = command
mwwait1:
	tst.w	mwdata.w			; FA371C  wait: data shifted out (reads 0)
	bne.s	mwwait1				; FA3720
mwwait2:
	cmpi.w	#$7ff,mwmask.w			; FA3722  wait: mask rotated back to $7FF
	bne.s	mwwait2				; FA3728
	rts					; FA372A

; voltone: d0 |= $400 (LMC1992 device address %10), mwwrite.
voltone:
	or.w	#$400,d0			; FA372C  LMC1992 address %10 in bits 10-9
	bra.s	mwwrite				; FA3730

; sound: play DMA sound (Allan Pratt).  No interrupts are taken:
; IERA bits 5/0 set, IMRA bits 5/0 clear, IPRA polled.
; in : a0 -> {long length, bytes}, d0 = mode ($FF8920), d1 = cycles
; out: Z=1 done; Z=0 time-out (d0 is restored by movem, only the CCR
;      carries the result)
; Timer A: event count on TAI (DMA sound frame end, AER bit 4 = 0,
; falling edge), reloaded with min(256, cycles left).  Timer B: /200,
; data 0 (256) = 48 Hz; 240 periods = 5.0 s time-out.
; DMA: control $FF8900 = 3 (play, repeat); at the end = 1 (play once
; more) or 0 on time-out.
sound:
	movem.l	d0-d7/a0-a6,-(sp)		; FA3732
	lea.l	sndctrl.w,a5			; FA3736
	move.w	#0,(a5)				; FA373A  $FF8900 = 0: stop DMA sound
	move.w	d0,$20(a5)			; FA373E  $FF8920 mode: rate (b1-0), mono (b7)
	move.l	(a0)+,d3			; FA3742  length in bytes
	move.l	a0,d2				; FA3744
	add.l	d2,d3				; FA3746  d3 = end address
	lea.l	mfp.w,a0			; FA3748
	move.b	#$10,$18(a0)			; FA374C  TACR = $10: reset/stop timer A
	move.b	#$10,$1a(a0)			; FA3752  TBCR = $10: reset/stop timer B
	andi.b	#$de,6(a0)			; FA3758  IERA: timer A, B disabled
	andi.b	#$de,$12(a0)			; FA375E  IMRA: timer A, B masked (polled only)
	move.b	#$de,$a(a0)			; FA3764  IPRA: clear timer A, B pending
	ori.b	#$21,6(a0)			; FA376A  IERA: timer A, B enabled (still masked)
	andi.b	#$ef,2(a0)			; FA3770  AER bit 4 = 0: TAI on falling edge
	move.b	#8,$18(a0)			; FA3776  TACR = 8: event count (DMA frame end)
	subq.l	#1,d1				; FA377C  last cycle is the 'play once more'
	move.l	#$100,d6			; FA377E
	cmp.l	d6,d1				; FA3784
	bpl.s	settimera			; FA3786
	move.l	d1,d6				; FA3788
settimera:
	move.b	d6,mfptadr.w			; FA378A  TADR = min(256, cycles)
	movep.l	d3,$d(a5)			; FA378E  end addr $FF890F/11/13 (+$FF890D)
	asl.l	#8,d2				; FA3792
	movep.l	d2,3(a5)			; FA3794  start addr $FF8903/05/07 (+$FF8909)
	move.w	#3,(a5)				; FA3798  $FF8900 = 3: play, repeat
	move.b	#0,mfptbdr.w			; FA379C  TBDR = 0 (256)
	move.w	#$f0,d7				; FA37A2  240 x 256 x 200 / 2.4576 MHz = 5.0 s
	move.b	#7,mfptbcr.w			; FA37A6  TBCR = 7: /200, start
sndloop:
	btst	#5,mfpipra.w			; FA37AC  IPRA bit 5: timer A (frames) done?
	beq.s	notimera			; FA37B2
	move.b	#$df,mfpipra.w			; FA37B4  clear timer A pending
	sub.l	d6,d1				; FA37BA
	bne.s	notzero				; FA37BC
	move.b	#0,mfptacr.w			; FA37BE  stop timer A
	move.b	#0,mfptbcr.w			; FA37C4  stop timer B
	move.w	#1,sndctrl.w			; FA37CA  $FF8900 = 1: play once more, then stop
	moveq	#0,d0				; FA37D0  Z=1: success
	bra.w	sndrtn				; FA37D2
notzero:
	cmp.l	d6,d1				; FA37D6
	bpl.s	used6				; FA37D8
	move.l	d1,d6				; FA37DA
used6:
	move.b	#0,mfptacr.w			; FA37DC  stop timer A before reload
	move.b	d6,mfptadr.w			; FA37E2  reload count
	move.b	#8,mfptacr.w			; FA37E6  TACR = 8: event count again
notimera:
	btst	#0,mfpipra.w			; FA37EC  IPRA bit 0: timer B (time base)?
	beq.s	sndloop				; FA37F2
	move.b	#$fe,mfpipra.w			; FA37F4  clear timer B pending
	subq.l	#1,d7				; FA37FA
	bne.s	sndloop				; FA37FC
	move.b	#0,mfptacr.w			; FA37FE  time-out: stop timer A

; BUG (also in the Falcon source): reads absolute address $1E, not
; TADR, so the 'cycles not played' count is garbage (and discarded).
	move.b	$1e.w,d6			; FA3804  BUG: absolute $1E, not TADR
	move.w	#0,sndctrl.w			; FA3808  $FF8900 = 0: stop sound
	move.b	#0,mfptbcr.w			; FA380E  stop timer B
	move.l	#$100,d0			; FA3814
	sub.l	d6,d0				; FA381A
	sub.l	d0,d1				; FA381C
	move.l	d1,d0				; FA381E  Z=0 (normally): time-out
sndrtn:
	movem.l	(sp)+,d0-d7/a0-a6		; FA3820  movem keeps the CCR
	rts					; FA3824

	.data			; $FAC99E-$FACD34
sndmono:
	dc.b	0,4,0,0,0,0,3,' ',0,$83		; FAC99E
sndster:
	dc.b	0,4,0,'4',0,0,3,' ',0,2		; FAC9A8
sndtrb:
	dc.b	0,4,0,$98,0,0,$b,$b8,0,$83	; FAC9B2
sndbas:
	dc.b	0,4,0,$a4,0,0,0,$a,0,$80,0,4	; FAC9BC
	dc.b	1,' ',0,0,0,$a,0,$81
m1k3:
	dc.b	0,0,0,'0',0,$11,'!1@MZent{~',$7f,'~{tneZM@1!',$11,0,$ef ; FAC9D0
	dc.b	$df,$cf,$c0,$b3,$a6,$9c,$92,$8c,$85,$82,$81,$82
	dc.b	$85,$8b,$92,$9b,$a6,$b3,$c0,$cf,$df,$ef,0,0
	dc.b	0,'`',0,0,$10,'!!?1Z?nM{Z',$7f,'e{nnuZ{?}!',$7f,0,'~',$df
	dc.b	'|',$c1,'u',$a6,'n',$92,'e',$85,'Z',$80,'M',$85
	dc.b	'?',$92,'1',$a6,'!',$c1,$10,$df,0,0,$f0,'!',$df
	dc.b	'?',$cf,'Z',$c1,'n',$b3,'{',$a6,$7f,$9b,'{',$92
	dc.b	'n',$8b,'Z',$85,'?',$83,'!',$80,0,$82,$df,$84
	dc.b	$c1,$89,$a6,$91,$92,$9c,$85,$a6,$80,$b3,$85,$c1
	dc.b	$92,$cc,$a6,$df,$c1,$f0,$df,0,0,0,8,$7f
	dc.b	$7f,$80,$80,$7f,$7f,$80,$80,0,0,0,'x',0
	dc.b	7,$d,$14,$1a,'!',$27,'-4:?EKPUZ^cgknqtvy{|}~~',$7f,$7f,'~}|{yvtqnkgc^ZUPKE?:4-',$27,'!',$1a
	dc.b	$14,$d,7,0,$f9,$f3,$ec,$e6,$df,$d9,$d3,$cc
	dc.b	$c6,$c1,$bb,$b5,$b0,$ab,$a6,$a2,$9d,$99,$95,$92
	dc.b	$8f,$8c,$8a,$87,$85,$83,$82,$81,$81,$80,$80,$81
	dc.b	$82,$83,$84,$85,$87,$8a,$8c,$92,$95,$99,$9d,$a2
	dc.b	$a6,$ab,$b0,$b5,$bb,$c1,$c6,$cc,$d3,$d9,$df,$e6
	dc.b	$ec,$f3,$f9,0,0,0,$f0,0,3,7,$a,$d
	dc.b	$11,$14,$17,$1a,$1e,'!$',$27,'*-047:=?AEHKMPSUXZ',$5c,'^`ceghkmnpqrtuvwxyzz{{||}}~~',$7f,$7f
	dc.b	'~~}}||{{yxwvutrqponmkhgec`^',$5c,'ZXUSPMKHEA?=:740-*',$27,'$!',$1e,$1a,$17,$14,$11,$d,$a
	dc.b	7,3,0,$fd,$f9,$f6,$f3,$ef,$ec,$e9,$e6,$e2
	dc.b	$df,$dc,$d9,$d6,$d3,$d0,$cc,$c9,$c6,$c3,$c1,$bf
	dc.b	$bb,$b8,$b5,$b3,$b0,$ad,$ab,$a8,$a6,$a4,$a2,$a0
	dc.b	$9d,$9b,$99,$98,$95,$93,$92,$90,$8f,$8e,$8c,$8b
	dc.b	$8a,$89,$88,$87,$86,$86,$85,$85,$84,$84,$83,$83
	dc.b	$82,$82,$81,$81,$82,$82,$83,$83,$84,$84,$85,$85
	dc.b	$87,$88,$89,$8a,$8b,$8c,$8e,$8f,$90,$91,$92,$93
	dc.b	$95,$98,$99,$9b,$9d,$a0,$a2,$a4,$a6,$a8,$ab,$ad
	dc.b	$b0,$b3,$b5,$b8,$bb,$bf,$c1,$c3,$c6,$c9,$cc,$d0
	dc.b	$d3,$d6,$d9,$dc,$df,$e2,$e6,$e9,$ec,$ef,$f3,$f6
	dc.b	$f9,$fd
tonetb1:
	dc.b	$fe,$fd,$fb			; FACBE4
tonetb2:
	dc.b	0,2,4				; FACBE7
tonetb3:
	dc.b	8,9,$a,0			; FACBEA
mstvol:
	dc.b	0,$c0,0,$d0,0,$d8,0,$e0,0,$e4,0,$e8 ; FACBEE
	dc.b	0,$e8,0,$e8
vol_lf:
	dc.b	1,'@',1,'H',1,'J',1,'L',1,'P',1,'T',1 ; FACBFE
	dc.b	'T',1,'T'
vol_rt:
	dc.b	1,$14,1,$14,1,$14,1,$10,1,$c,1,$a ; FACC0E
	dc.b	1,8,1,0
tontrb:
	dc.b	0,7,0,7,0,7,0,7,0,6,0,5		; FACC1E
	dc.b	0,4,0,3,0,2,0,1
tonbas:
	dc.b	0,6,0,6,0,6,0,6,0,6,0,5		; FACC32
	dc.b	0,4,0,3,0,2,0,1
audiom:
	dc.b	'Listen for low to high sweep:',$d,$a,0 ; FACC46
audmsg:
	dc.l	chn1				; FACC66
	dc.l	chn2
	dc.l	chn3
chn1:
	dc.b	'Channel A',0			; FACC72
chn2:
	dc.b	'Channel B',0			; FACC7C
chn3:
	dc.b	'Channel C',0			; FACC86
dsndm:
	dc.b	'Testing DMA sound. Check waveforms with oscilloscope.',$d,$a,0 ; FACC90
snderm:
	dc.b	'DMA sound timed-out',$d,$a,0	; FACCC8
snd4mm:
	dc.b	'Mono 1 kHz tone',$d,$a,0	; FACCDE
snd4sm:
	dc.b	'Stereo 1 kHz/500 Hz tones',$d,$a,0 ; FACCF0
bassm:
	dc.b	'Bass attenuation',$d,$a,0	; FACD0C
trebm:
	dc.b	'Treble attenuation',$d,$a,0	; FACD1F

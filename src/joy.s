;----------------------------------------------------------------------------
; joy.s : P: printer and joystick port test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; P: printer port and joystick ports, using Atari's port test fixture.
; Menu 'P' enters at portst; the cartridge jump table entry $FA0032 goes
; to joytst ($FA401C) in the middle of the routine (see BLOCK there).
; Falcon equivalent: JOY.S portst up to the STE game-port tests, which
; the TT does not have.
; Fixture wiring implied by the code: printer data D0-D7 (PSG port B,
; reg 15) is latched by the fixture (latch strobed by MFP GPIP0 driven as
; an output) and fed back; printer STROBE (port A bit 5) controls the
; latch; port data is routed to the joystick direction and fire lines,
; which the IKBD reports on command $16 (interrogate joysticks).
; P0 printer data bit error (bits printed), P1 BUSY (GPIP0) line error,
; J3/J4 left/right fire button, J0/J1 joystick 0/1 directions, J2 IKBD
; time-out (sending to the ACIA or no joystick report).

	.include	"hdr.s"

	.globl	joytst,portst
	.extern	ascii_out,crlf,dspmsg,dsppf,dsptst,falmsg
	.extern	ikbdput,pasmsg,wait

	.text			; $FA3F9A-$FA4200

; portst: P - printer port and joystick port test (Falcon JOY.S).
; IPL 7 for the printer part.  Error flags: erflg0 ($4A6) bad printer
; data bits, erflg1 bit0/1 BUSY stuck low/high, erflg2 bit0/1 fire
; buttons, erflg3 direction bits (low nibble joy 0, high joy 1).
; Printer: for each bit 1,2,4..$80: PSG reg 7 = $C0 (ports A and B
; output), port A = $27 (strobe high), port B = bit, platch, then read
; port B back via $FF8800: must equal the bit written.
portst:
	movea.l	#portmsg,a5			; FA3F9A
	bsr.w	dsptst				; FA3FA0  dsptst
	move.w	#$2700,sr			; FA3FA4  no interrupts during printer test
	clr.b	erflg0.w			; FA3FA8
	clr.b	erflg1.w			; FA3FAC
	clr.b	erflg2.w			; FA3FB0
	clr.b	erflg3.w			; FA3FB4
	lea.l	psgwr.w,a0			; FA3FB8
	lea.l	psgsel.w,a1			; FA3FBC
	move.b	#1,d0				; FA3FC0
wrpp:
	move.b	#7,(a1)				; FA3FC4  PSG reg 7: mixer/port direction
	move.b	#$c0,(a0)			; FA3FC8  $C0: ports A and B output
	move.b	#$e,(a1)			; FA3FCC  PSG reg 14: port A
	move.b	#$27,(a0)			; FA3FD0  $27: strobe high, drives deselected
	move.b	#$f,(a1)			; FA3FD4  PSG reg 15: port B = printer data
	move.b	d0,(a0)				; FA3FD8  output test bit
	bsr.w	platch				; FA3FDA  latch it in the fixture
	move.b	#$f,(a1)			; FA3FDE
	move.b	(a1),d1				; FA3FE2  read port B ($FF8800)
	cmp.b	d0,d1				; FA3FE4
	beq.s	wrpp0				; FA3FE6
	or.b	d0,erflg0.w			; FA3FE8  erflg0: bad printer data bit
wrpp0:
	lsl.b	#1,d0				; FA3FEC
	bne.s	wrpp				; FA3FEE

; tcbusy test: port B = $80 then 0 through the fixture onto BUSY.
; After $80 GPIP0 must read 0, after 0 it must read 1 (fixture inverts).
	move.b	#$80,d0				; FA3FF0
	bsr.w	tcbusy				; FA3FF4
	btst	#0,mfp.w			; FA3FF8  GPIP0 = BUSY: must be 0 after $80
	beq.s	tcblo				; FA3FFE
	bset	#0,erflg1.w			; FA4000  erflg1 bit 0
tcblo:
	move.b	#0,d0				; FA4006
	bsr.w	tcbusy				; FA400A
	btst	#0,mfp.w			; FA400E  GPIP0 must be 1 after 0
	bne.s	joytst				; FA4014
	bset	#1,erflg1.w			; FA4016  erflg1 bit 1

; joytst: joystick part.  IPL 4.  IKBD $15 (joystick interrogation
; mode), then each fixture setting is followed by joystat ($16).
; Port B $80 -> fire bit 7 of $23B must be set (else J3); $40 -> bit 7
; of $23A must be set (else J4); then port B = joytbl[i] must give
; (low nibble $23B) | (joytbl[i] << 4) = joyval[i] (walking 1).
; NOTE: the cartridge jump table ($FA0032) enters here directly, with
; a0/a1 not pointing at the PSG and error flags not cleared.
joytst:
	move.w	#$2400,sr			; FA401C
	moveq	#21,d1				; FA4020  IKBD $15: joystick interrogation mode
	bsr.w	ikbdput				; FA4022  ikbdput
	bne.w	jkbdf				; FA4026  ACIA time-out -> J2
	move.b	#7,(a1)				; FA402A  PSG reg 7
	move.b	#$c0,(a0)			; FA402E  ports A and B output
	move.b	#$e,(a1)			; FA4032  port A
	move.b	#$27,(a0)			; FA4036  strobe high: latch disabled
	move.b	#$f,(a1)			; FA403A  port B
	move.b	#$80,(a0)			; FA403E  $80: fire button joystick 1
	bsr.w	joystat				; FA4042  joystat: IKBD $16
	beq.w	jkbdf				; FA4046
	btst	#7,d0				; FA404A  bit 7 of $23B = fire
	bne.s	j1				; FA404E
	bset	#0,erflg2.w			; FA4050  erflg2 bit 0: J3 left button
j1:
	move.b	#$40,(a0)			; FA4056  $40: other fire button
	bsr.w	joystat				; FA405A
	beq.w	jkbdf				; FA405E
	btst	#7,d1				; FA4062  bit 7 of $23A = fire
	bne.s	j2				; FA4066
	bset	#1,erflg2.w			; FA4068  erflg2 bit 1: J4 right button
j2:
	move.b	#$f,(a1)			; FA406E
	moveq	#0,d2				; FA4072
	movea.l	#joytbl,a2			; FA4074
	movea.l	#joyval,a3			; FA407A
jlp:
	move.b	(a2,d2.w),d1			; FA4080
	move.b	d1,(a0)				; FA4084  out port B, through fixture to joystick
	bsr.w	joystat				; FA4086
	beq.w	jkbdf				; FA408A
	andi.b	#$f,d0				; FA408E  direction bits of $23B
	lsl.b	#4,d1				; FA4092
	or.b	d1,d0				; FA4094
	cmp.b	(a3,d2.w),d0			; FA4096  expected walking-1 value
	beq.s	jlp1				; FA409A
	bset	d0,erflg3.w			; FA409C  erflg3: bit number = value read
jlp1:
	addq.w	#1,d2				; FA40A0
	cmpi.b	#8,d2				; FA40A2
	bne.s	jlp				; FA40A6

; End: port B $C0, IKBD $1A (disable joysticks), 301 x wait.
; BUG: Falcon clears the IKBD buffer head/tail via a0 = iorec; here a0
; is still psgwr, so clr.w 6(a0)/8(a0) write words to $FF8808 and
; $FF880A (PSG mirrors: select reg 0, write 0 = channel A fine tune).
	move.b	#$c0,(a0)			; FA40A8  $C0: fixture multiplexer off
	move.b	#$1a,d1				; FA40AC  IKBD $1A: disable joysticks
	bsr.w	ikbdput				; FA40B0
	move.w	#$12c,d0			; FA40B4  301 x wait
jlp2:
	bsr.w	wait				; FA40B8
	dbra	d0,jlp2				; FA40BC
	clr.w	6(a0)				; FA40C0  BUG: a0 = psgwr: word to $FF8808
	clr.w	8(a0)				; FA40C4  BUG: word to $FF880A
	tst.b	erflg0.w			; FA40C8
	beq.s	pf1				; FA40CC
	movea.l	#pportf,a5			; FA40CE  'P0 Printer port error '
	bsr.w	dspmsg				; FA40D4
	moveq	#7,d0				; FA40D8
prte1:
	move.b	#$30,d1				; FA40DA  '0' good bit
	btst	d0,erflg0.w			; FA40DE
	beq.s	prte2				; FA40E2
	move.b	#$31,d1				; FA40E4  '1' bad bit
prte2:
	bsr.w	ascii_out			; FA40E8  ascii_out
	lsr.b	#1,d0				; FA40EC
	bne.s	prte1				; FA40EE
	bsr.w	crlf				; FA40F0
pf1:
	tst.b	erflg1.w			; FA40F4
	beq.s	pf2				; FA40F8
	movea.l	#cbusyf,a5			; FA40FA  'P1 Busy line error'
	bsr.w	dspmsg				; FA4100
pf2:
	btst	#0,erflg2.w			; FA4104
	beq.s	pf21				; FA410A
	movea.l	#joybl,a5			; FA410C  'J3 Left button line error'
	bsr.w	dspmsg				; FA4112
pf21:
	btst	#1,erflg2.w			; FA4116
	beq.s	pf3				; FA411C
	movea.l	#joybr,a5			; FA411E  'J4 Right button line error'
	bsr.w	dspmsg				; FA4124
pf3:
	move.b	erflg3.w,d0			; FA4128
	andi.b	#$f,d0				; FA412C
	beq.s	pf4				; FA4130
	movea.l	#joydf0,a5			; FA4132  'J0 Joystick Port 0 error'
	bsr.w	dspmsg				; FA4138
pf4:
	move.b	erflg3.w,d0			; FA413C
	andi.b	#$f0,d0				; FA4140
	beq.s	portend				; FA4144
	movea.l	#joydf1,a5			; FA4146  'J1 Joystick Port 1 error'
	bsr.w	dspmsg				; FA414C
portend:
	moveq	#0,d0				; FA4150
	or.b	erflg0.w,d0			; FA4152
	or.b	erflg1.w,d0			; FA4156
	or.b	erflg2.w,d0			; FA415A
	or.b	erflg3.w,d0			; FA415E
	beq.s	portpas				; FA4162
portfal:
	move.w	#$500,palette.w			; FA4164  red background
	movea.l	#falmsg,a5			; FA416A
portpf:
	bsr.w	dsppf				; FA4170
	move.w	#$2400,sr			; FA4174
	rts					; FA4178
portpas:
	movea.l	#pasmsg,a5			; FA417A
	bra.s	portpf				; FA4180
jkbdf:
	movea.l	#joyto,a5			; FA4182  'J2 Joystick time-out'
	bsr.w	dspmsg				; FA4188
	bra.s	portfal				; FA418C

; platch: pulse MFP GPIP0 low then high as an output (DDR bit 0),
; latching port B in the fixture; GPIP0 back to input.  Then PSG reg 7 =
; $40 (port A output, port B input) and port A (reg 14) = 0 (strobe
; low: fixture drives the data lines back).
platch:
	bset	#0,mfpddr.w			; FA418E  DDR bit 0: GPIP0 output
	bclr	#0,mfp.w			; FA4194  GPIP0 low
	bset	#0,mfp.w			; FA419A  GPIP0 high: latch edge
	bclr	#0,mfpddr.w			; FA41A0  GPIP0 back to input (BUSY)
	move.b	#7,(a1)				; FA41A6  PSG reg 7
	move.b	#$40,(a0)			; FA41AA  $40: port A output, port B input
	move.b	#$e,(a1)			; FA41AE  port A
	move.b	#0,(a0)				; FA41B2  = 0: strobe low, fixture drives port B
	rts					; FA41B6

; tcbusy: port A = $20 (strobe high), reg 7 = $C0, port B = d0,
; platch.
tcbusy:
	move.b	#$e,(a1)			; FA41B8  port A
	move.b	#$20,(a0)			; FA41BC  $20: strobe high
	move.b	#7,(a1)				; FA41C0  PSG reg 7
	move.b	#$c0,(a0)			; FA41C4  ports A and B output
	move.b	#$f,(a1)			; FA41C8  port B
	move.b	d0,(a0)				; FA41CC
	bsr.s	platch				; FA41CE
	rts					; FA41D0

; joystat: ask the IKBD for joystick state.
; $23A.w = $FFFF, 10001-iteration dbra, send $16 (ikbdput), another
; 10001-iteration dbra, then d0 = byte $23B, d1 = byte $23A (stored by
; the keyboard ISR from the $FD joystick report).
; out: Z=1 (eq) if $23A.w is still $FFFF: no report = time-out.  Only
; the two dbra loops (no timer) bound the IKBD reply time.
joystat:
	move.w	#$2710,d0			; FA41D2  10001-iteration dbra
	move.w	#$ffff,jstat1.w			; FA41D6  mark: no joystick report yet
joywt1:
	dbra	d0,joywt1			; FA41DC
	moveq	#22,d1				; FA41E0  IKBD $16: interrogate joysticks
	bsr.w	ikbdput				; FA41E2
	bne.s	joystx				; FA41E6
	move.w	#$2710,d0			; FA41E8  10001-iteration dbra for the reply
joywt2:
	dbra	d0,joywt2			; FA41EC
	move.b	jstat0.w,d0			; FA41F0  joystick byte at $23B
	move.b	jstat1.w,d1			; FA41F4  joystick byte at $23A
joystx:
	cmpi.w	#$ffff,jstat1.w			; FA41F8  eq: no report = time-out
	rts					; FA41FE

	.data			; $FACF54-$FAD033
joytbl:
	dc.b	$f8,$f9,$fa,$fb,$fc,$fd,$fe,$ff	; FACF54
joyval:
	dc.b	1,2,4,8,$10,' @',$80		; FACF5C
portmsg:
	dc.b	'Printer/Joystick Port test',$d,$a,0 ; FACF64
pportf:
	dc.b	'P0 Printer port error ',0	; FACF81
cbusyf:
	dc.b	'P1 Busy line error',$d,$a,0	; FACF98
joybr:
	dc.b	'J4 Right button line error',$d,$a,0 ; FACFAD
joybl:
	dc.b	'J3 Left button line error',$d,$a,0 ; FACFCA
joydf0:
	dc.b	'J0 Joystick Port 0 error',$d,$a,0 ; FACFE6
joydf1:
	dc.b	'J1 Joystick Port 1 error',$d,$a,0 ; FAD001
joyto:
	dc.b	'J2 Joystick time-out',$d,$a,0	; FAD01C

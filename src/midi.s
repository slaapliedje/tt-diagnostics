;----------------------------------------------------------------------------
; midi.s : M: MIDI loopback test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; M: MIDI loopback test (needs a cable from MIDI OUT to MIDI IN).
; Falcon equivalent: MIDI.S miditst (same code).
;  1. Copy the MIDI buffer record (minit) to $650: input ring $550
;     (128 bytes), output ring $5D0 (128 bytes), status byte at $66C.
;  2. MIDI ACIA ($FFFFFC04): master reset ($03), then $95 = /16 clock
;     (31250 baud from 500 kHz), 8 data bits, no parity, 1 stop bit,
;     RTS low, transmit interrupt off, receive interrupt on.
;  3. 8 times: send bytes $00-$FF one at a time (polling TDRE) and wait
;     for each to come back through the ACIA interrupt handler (excep
;     $FA121A, MFP channel 6) into the $550 ring.
; Errors (erflg2 $4A8 bits):
;  M0 not received (bit 4)    - 10000 polls with an empty input ring
;  M1 data mismatch (bit 3)   - received byte <> sent byte
;  M2 framing (bit 2), M3 parity (bit 1), M4 overrun (bit 0) - from the
;     status byte saved by aciastat / the interrupt handler.
; On failure, if the ACIA still has IRQ (bit 7) set it is master-reset
; ($03) and left in reset.

	.include	"hdr.s"

	.globl	aciastat,midiptr,miditst
	.extern	dspmsg,dsppf,dsptst,falmsg,lbmove,pasmsg

	.text			; $FA2DA4-$FA2F9A

; miditst: M - MIDI loopback test (menu entry)
; out: Pass/Fail; erflg2 ($4A8) error bits (see module header)
; Falcon MIDI.S miditst.  Relies on the MFP ACIA interrupt (channel 6,
; handler $FA121A set up by init) being enabled.
miditst:
	movea.l	#midim,a5			; FA2DA4
	bsr.w	dsptst				; FA2DAA  dsptst: title
	clr.b	erflg2.w			; FA2DAE  clear erflg2
	movea.l	#$650,a0			; FA2DB2  MIDI buffer record
	movea.l	#minit,a1			; FA2DB8  initial values
	moveq	#29,d0				; FA2DBE  30 bytes
	bsr.w	lbmove				; FA2DC0  lbmove
	bsr.w	midiptr				; FA2DC4
	move.b	#3,0(a1)			; FA2DC8  ACIA master reset
	move.b	#$95,0(a1)			; FA2DCE  RIE, 8N1, /16 (31250 baud)
	move.b	#8,index1.w			; FA2DD4  index1: 8 passes
mrepet:
	moveq	#0,d2				; FA2DDA  first byte $00
mxmt:
	bsr.w	midout				; FA2DDC  send d2
	bsr.w	midin				; FA2DE0  receive into d0
	tst.b	erflg2.w			; FA2DE4
	bne.s	miderr				; FA2DE8
	cmp.b	d0,d2				; FA2DEA  same byte back?
	bne.s	mdaterr				; FA2DEC
	add.b	#1,d2				; FA2DEE  next byte
	bcc.s	mxmt				; FA2DF2  until $FF done
	subi.b	#1,index1.w			; FA2DF4
	bne.s	mrepet				; FA2DFA
	movea.l	#pasmsg,a5			; FA2DFC
	bsr.w	dsppf				; FA2E02
	rts					; FA2E06

; miderr: decode the saved ACIA status byte (record +$1C):
; bit 4 FE -> M2, bit 5 OVRN -> M4, bit 6 PE -> M3 (message pointer set
; but, as in the Falcon, not printed); no error bit -> M0.
miderr:
	move.b	0(a1),d3			; FA2E08  saved ACIA status
	btst	#4,d3				; FA2E0C  FE: framing error
	beq.s	mtst1				; FA2E10
	bset	#2,erflg2.w			; FA2E12
	movea.l	#mframe,a5			; FA2E18
	bsr.w	dspmsg				; FA2E1E
mtst1:
	btst	#5,d3				; FA2E22  OVRN: overrun
	beq.s	mtst2				; FA2E26
	bset	#0,erflg2.w			; FA2E28
	movea.l	#mover,a5			; FA2E2E
	bsr.w	dspmsg				; FA2E34
mtst2:
	btst	#6,d3				; FA2E38  PE: parity error
	beq.s	mtst3				; FA2E3C
	bset	#1,erflg2.w			; FA2E3E
	movea.l	#mparity,a5			; FA2E44  set but not printed (as Falcon)
mtst3:
	andi.b	#$70,d3				; FA2E4A  any status error?
	bne.s	midier				; FA2E4E
	movea.l	#mtimsg0,a5			; FA2E50
	bsr.w	dspmsg				; FA2E56
	bset	#4,erflg2.w			; FA2E5A
	bra.s	midier				; FA2E60
mdaterr:
	movea.l	#mdmatch,a5			; FA2E62
	bsr.w	dspmsg				; FA2E68
	bset	#3,erflg2.w			; FA2E6C
midier:
	movea.l	#falmsg,a5			; FA2E72
	bsr.w	dsppf				; FA2E78
	move.w	#$500,palette.w			; FA2E7C  red background
	btst	#7,midi.w			; FA2E82  ACIA IRQ still asserted?
	beq.s	midie1				; FA2E88
	move.b	#3,midi.w			; FA2E8A  master reset (ACIA left in reset)
midie1:
	rts					; FA2E90

; midout: send d2 on the MIDI ACIA
; Polls the status register ($FFFFFC04) until TDRE (bit 1), then writes
; the data register ($FFFFFC06).  No timeout.
midout:
	movem.l	d7/a0-a1,-(sp)			; FA2E92
	bsr.w	midiptr				; FA2E96
midput1:
	bsr.w	aciastat			; FA2E9A  read ACIA status
	btst	#1,d7				; FA2E9E  TDRE: transmit data register empty?
	beq.s	midput1				; FA2EA2
	move.b	d2,2(a1)			; FA2EA4  write MIDI data $FFFFFC06
	movem.l	(sp)+,d7/a0-a1			; FA2EA8
	rts					; FA2EAC

; midstat: d0 = -1 if the MIDI input ring is not empty, else 0
midstat:
	bsr.w	midiptr				; FA2EAE
	moveq	#-1,d0				; FA2EB2
	lea.l	6(a0),a2			; FA2EB4
	lea.l	8(a0),a3			; FA2EB8
	cmpm.w	(a3)+,(a2)+			; FA2EBC  head <> tail?
	bne.s	midist1				; FA2EBE
	moveq	#0,d0				; FA2EC0
midist1:
	rts					; FA2EC2

; midin: wait for a received byte
; out: d0 = byte; erflg2 bit 4 on timeout or status error
; Timeout: 10000 midstat polls (loop count; one byte at 31250 baud
; takes 320 us).  Then checks status bits 4-6, takes the byte from the
; ring and writes 0 to MFP timer A data ($FFFFFA1F) - inherited from
; the Falcon ('reset data count for next time').
midin:
	move.b	d2,-(sp)			; FA2EC4
	move.w	#$2710,d3			; FA2EC6  timeout count
midin0:
	subi.w	#1,d3				; FA2ECA
	beq.s	midto				; FA2ECE
	bsr.s	midstat				; FA2ED0
	tst.w	d0				; FA2ED2
	beq.s	midin0				; FA2ED4
	move.b	$1c(a0),d0			; FA2ED6  status byte
	andi.b	#$70,d0				; FA2EDA  FE/OVRN/PE?
	bne.s	midto				; FA2EDE
	bsr.w	getchr				; FA2EE0  take the byte
midin1:
	move.b	#0,mfptadr.w			; FA2EE4  MFP timer A data = 0 (Falcon legacy)
	move.b	(sp)+,d2			; FA2EEA
	rts					; FA2EEC
midto:
	bset	#4,erflg2.w			; FA2EEE  erflg2 bit 4: not received
	bra.s	midin1				; FA2EF4

; putchr: put d1 into the output ring of record a0 (not called)
putchr:
	movem.l	d1-d2/a0-a1,-(sp)		; FA2EF6
	move.w	sr,-(sp)			; FA2EFA
	ori.w	#$700,sr			; FA2EFC
	move.w	$16(a0),d2			; FA2F00
	bsr.w	wrapout				; FA2F04
	cmp.w	$14(a0),d2			; FA2F08
	beq.s	pc2				; FA2F0C
	movea.l	$e(a0),a1			; FA2F0E
	move.b	d1,(a1,d2.w)			; FA2F12
	move.w	d2,$16(a0)			; FA2F16
	move.w	(sp)+,sr			; FA2F1A
	andi.b	#$fe,ccr			; FA2F1C
	bra.s	pc3				; FA2F20
pc2:
	move.w	(sp)+,sr			; FA2F22
	ori.b	#1,ccr				; FA2F24
pc3:
	movem.l	(sp)+,d1-d2/a0-a1		; FA2F28
	rts					; FA2F2C

; getchr: d0 = next byte of the input ring of record a0 (head +1)
getchr:
	movem.l	d1/a0-a1,-(sp)			; FA2F2E
	move.w	sr,-(sp)			; FA2F32
	ori.w	#$700,sr			; FA2F34
	move.w	6(a0),d1			; FA2F38  head
	cmp.w	8(a0),d1			; FA2F3C  = tail: empty
	beq.s	gc5				; FA2F40
	bsr.w	wrapin				; FA2F42
	movea.l	0(a0),a1			; FA2F46
	move.b	(a1,d1.w),d0			; FA2F4A
	move.w	d1,6(a0)			; FA2F4E
	move.w	(sp)+,sr			; FA2F52
	andi.b	#$fe,ccr			; FA2F54
	bra.s	gc4				; FA2F58
gc5:
	move.w	(sp)+,sr			; FA2F5A
	ori.b	#1,ccr				; FA2F5C
gc4:
	movem.l	(sp)+,d1/a0-a1			; FA2F60
	rts					; FA2F64

; wrapin: advance an input-ring index with wrap at ibufsiz
wrapin:
	addq.w	#1,d1				; FA2F66
	cmp.w	4(a0),d1			; FA2F68
	bcs.w	LFA2F72				; FA2F6C
	moveq	#0,d1				; FA2F70
LFA2F72:
	rts					; FA2F72

; wrapout: advance an output-ring index with wrap (not called)
wrapout:
	addq.w	#1,d2				; FA2F74
	cmp.w	$12(a0),d2			; FA2F76
	bcs.w	LFA2F80				; FA2F7A
	moveq	#0,d2				; FA2F7E
LFA2F80:
	rts					; FA2F80

; midiptr: a0 = MIDI buffer record ($650), a1 = MIDI ACIA
; ($FFFFFC04).  Also used by init and the ACIA interrupt handler.
midiptr:
	movea.l	#$650,a0			; FA2F82
	movea.l	#midi,a1			; FA2F88  MIDI ACIA control/status
	rts					; FA2F8E

; aciastat: d7 = ACIA status (0(a1)), copy to record +$1C
aciastat:
	move.b	0(a1),d7			; FA2F90  read ACIA status
	move.b	d7,$1c(a0)			; FA2F94  save in record +$1C
	rts					; FA2F98

	.data			; $FAC668-$FAC6FE

; minit: MIDI buffer record image (30 bytes, copied to $650):
; ibufptr $550, ibufsiz $80, head 0, tail 0, low $10, high $30,
; obufptr $5D0, obufsiz $80, head 0, tail 0, low $20, high $60, status 0
minit:
	dc.b	0,0,5,'P',0,$80,0,0,0,0,0,$10	; FAC668
	dc.b	0,'0',0,0,5,$d0,0,$80,0,0,0,0
	dc.b	0,' ',0,'`',0,0
midim:
	dc.b	'Testing MIDI',$d,$a,0		; FAC686
mover:
	dc.b	'M4 MIDI data overrun',$d,$a,0	; FAC695
mparity:
	dc.b	'M3 MIDI parity',$d,$a,0	; FAC6AC
mframe:
	dc.b	'M2 MIDI framing',$d,$a,0	; FAC6BD
mdmatch:
	dc.b	'M1 MIDI data mismatch',$d,$a,0	; FAC6CF
mtimsg0:
	dc.b	'M0 MIDI not received',$d,$a,0	; FAC6E7

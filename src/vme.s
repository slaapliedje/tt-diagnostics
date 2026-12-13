;----------------------------------------------------------------------------
; vme.s : V: VME bus tests
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; V: VME bus tests.  Two mutually exclusive tests, chosen by the flag that
; init leaves in $238 (set when a word write to VME A24 $7F0000 at $FA0308
; did not bus-error):
;
; 1. $238 <> 0: "VME RAM test".  Word pattern test ($AAAA/$5555 then
;    $5555/$AAAA) of VME A24 $7F0000-$8EFFFF (CPU $FE7F0000-$FE8EFFFF)
;    with the ram module's SFA1BB8; errors logged at $538-$5FF, printed
;    by SFA1DE6 as "R1 RAM address=...".
; 2. $238 = 0: Xycom SCC card test.  Probe A16 $000D (bus error -> "No VME
;    board found in system"), hardware-reset two Z8530s, program all four
;    channels, put chip 1 channel A in local loopback at the card's own
;    baud rate, vector base $C0 with status-low vector modification,
;    enable SCU VME IRQ6, send $2000 bytes polled, count the vectored
;    level-6 interrupts per vector, and expect exactly $2000 channel A
;    receive interrupts and no others.
;
; The strings "To complete this test ... Install the other VME test PCB"
; ($FAE098) and "This ends the VME tests" ($FAE132) are never referenced
; (not in 1.4 either): the two-board procedure they describe is done by
; hand.  No Falcon equivalent exists (the Falcon has no VME); only its
; VAR.S keeps the variable block oldvecs/oldpsw/oldVIM/nPassNo/icnt0-7.
; See docs/modules/vme.md for the complete VME access table.

	.include	"hdr.s"

	.globl	vmetst
	.extern	ascii_out,chkstk,crlf,dspmsg,dsppf,dsptst
	.extern	excep2,falmsg,hilo,pasmsg,vblkram,wait

	.text			; $FA7DAC-$FA82A2

; vmetst: V - VME bus test (menu entry, also in the auto sequences)
; in : $238 = VME RAM flag from init ($FA030A: low byte of $FA5E if the
;      word write to A24 $7F0000 did not bus-error, else 0)
; out: -  (PASS/FAIL printed; failure turns the background red)
; If VME RAM was found, test it; otherwise run the Xycom SCC card test.
; VME RAM test: A24 $7F0000-$8EFFFF (1 MB) with the ram module's word
; pattern test SFA1BB8 (d7=1: $AAAA/$5555, then $5555/$AAAA, D16 word
; cycles only).  Errors (max 20, 10 bytes each) are logged downwards from
; $600 to $538 and printed by SFA1DE6.  No bus-error handler of its own:
; a fault here goes to whatever busvec holds (normally LFA0F8A).
; Fail if any word reads back different ($4a6 bit 0 set by SFA1DCC).
vmetst:
	move.b	vmeramf.w,d0			; FA7DAC  VME RAM flag from init
	beq.w	xyctst				; FA7DB0
	lea.l	vmerammsg.l,a5			; FA7DB4  "VME RAM test"
	bsr.w	dsptst				; FA7DBA  clear screen, print test title
	lea.l	vblkram.l,a0			; FA7DBE  VBL handler: blink '*' every 30 VBLs
	move.l	a0,vblvec.w			; FA7DC4
	move.w	#$1e,blkcnt.w			; FA7DC8  VBL countdown
	clr.b	blkstat.w			; FA7DCE
	move.w	#$2200,sr			; FA7DD2  IPL 2: VBL (level 4) allowed
	movea.l	#$fe7f0000,a0			; FA7DD6  start: VME A24 $7F0000
	movea.l	#$fe8f0000,a1			; FA7DDC  end (excl.): VME A24 $8F0000, 1 MB
	clr.w	erflg0.w			; FA7DE2  clear error flags
	movea.l	#$538,a4			; FA7DE6  error log low limit
	movea.l	#$600,a6			; FA7DEC  error log pointer (grows down from $600)
	bsr.w	hilo				; FA7DF2  word pattern test, d7=1 'R1'
	bsr.w	chkstk				; FA7DF6  print logged errors
	lea.l	pasmsg.l,a5			; FA7DFA
	tst.b	erflg0.w			; FA7E00  any miscompare?
	beq.s	vmeramr				; FA7E04
	move.w	#$500,palette.w			; FA7E06  red background
	movea.l	#falmsg,a5			; FA7E0C

; vmeramr: print PASS or "Fail at cycle:" and drop to IPL 4.
vmeramr:
	bsr.w	dsppf				; FA7E12
	move.w	#$2400,sr			; FA7E16  back to IPL 4
	rts					; FA7E1A

; xyctst: Xycom SCC card test (no VME RAM board present)
; Probe: byte read of A16 $000D (CPU $FEFF000D) with busvec -> xycnobd.
; NOTE: busvec is NOT restored on the success path, so for the rest of
; this test (and afterwards) any bus error lands in xycnobd, which
; reloads sp from a6 (still the sp of vmetst's entry) and returns to the
; menu with "No VME board found in system".
xyctst:
	movea.l	sp,a6				; FA7E1C  sp to restore after a bus error
	move.l	#xycnobd,busvec.w		; FA7E1E  bus error -> no board
	move.b	$feff000d.l,d0			; FA7E26  PROBE: A16 $000D byte read (chip1 A RR0)
	bra.s	xycfound			; FA7E2C

; xycnobd: bus error on the VME probe (or any later VME access)
; Restores sp and busvec, prints "No VME board found", red, returns.
xycnobd:
	movea.l	a6,sp				; FA7E2E
	move.l	#excep2,busvec.w		; FA7E30  restore default bus-error handler
	lea.l	novmemsg.l,a5			; FA7E38  "No VME board found in system"
	bsr.w	dspmsg				; FA7E3E
	move.w	#$500,palette.w			; FA7E42  red background
	rts					; FA7E48

; xycfound: card answered.  Reset both Z8530s: a dummy read of the
; control port first (re-syncs the WR0 pointer), then WR9=$C0 (force
; hardware reset) on $0D (chip 1) and on $05 (chip 2).
xycfound:
	lea.l	xycmsg.l,a5			; FA7E4A  "Generate VMEbus Interrupts ..."
	bsr.w	dspmsg				; FA7E50
	move.b	$feff000d.l,d0			; FA7E54  chip 1: dummy read, resyncs WR0 pointer
	nop					; FA7E5A
	nop					; FA7E5C
	move.b	#9,$feff000d.l			; FA7E5E  chip 1 WR0: point to WR9
	nop					; FA7E66
	nop					; FA7E68
	move.b	#$c0,$feff000d.l		; FA7E6A  chip 1 WR9=$C0: force hardware reset
	move.b	$feff0005.l,d0			; FA7E72  chip 2: dummy read of A16 $0005
	nop					; FA7E78
	nop					; FA7E7A
	move.b	#9,$feff0005.l			; FA7E7C  chip 2 WR0: point to WR9
	nop					; FA7E84
	nop					; FA7E86
	move.b	#$c0,$feff0005.l		; FA7E88  chip 2 WR9=$C0: force hardware reset
	lea.l	xyinim.l,a5			; FA7E90  " initializing 8530s"
	bsr.w	dspmsg				; FA7E96

; Write the 40-byte xyinitab to each of the four control ports:
; $0D (chip 1 ch A), $09 (chip 1 ch B), $05 and $01 (chip 2).  The
; writes are back to back (no recovery NOPs).
	lea.l	xyinitab.l,a0			; FA7E9A
	movea.l	#$feff000d,a1			; FA7EA0  chip 1 ch A control
	move.w	#$27,d0				; FA7EA6  40 bytes = 20 register writes
xyini1:
	move.b	(a0)+,(a1)			; FA7EAA  A16 byte write
	dbra	d0,xyini1			; FA7EAC
	lea.l	xyinitab.l,a0			; FA7EB0
	movea.l	#$feff0009,a1			; FA7EB6  chip 1 ch B control
	move.w	#$27,d0				; FA7EBC
xyini2:
	move.b	(a0)+,(a1)			; FA7EC0  A16 byte write
	dbra	d0,xyini2			; FA7EC2
	lea.l	xyinitab.l,a0			; FA7EC6
	movea.l	#$feff0005,a1			; FA7ECC  chip 2 control (ch A?)
	move.w	#$27,d0				; FA7ED2
xyini3:
	move.b	(a0)+,(a1)			; FA7ED6  A16 byte write
	dbra	d0,xyini3			; FA7ED8
	lea.l	xyinitab.l,a0			; FA7EDC
	movea.l	#$feff0001,a1			; FA7EE2  chip 2 control (ch B?)
	move.w	#$27,d0				; FA7EE8
xyini4:
	move.b	(a0)+,(a1)			; FA7EEC  A16 byte write
	dbra	d0,xyini4			; FA7EEE

; Save vectors $C0,$C2..$CE ($300,$308..$338) in oldvecs and install
; xyvectb: one handler per Z8530 status-low vector (base $C0 | V3-V1).
	move.w	#7,d4				; FA7EF2  8 vectors
	lea.l	oldvecs.w,a3			; FA7EF6  save area
	lea.l	xyvectb.l,a4			; FA7EFA  Xycom handler table
	lea.l	$300.w,a1			; FA7F00  vector $C0
xysetvec:
	move.l	(a1),(a3)+			; FA7F04  save old vector
	move.l	(a4)+,(a1)+			; FA7F06  install handler
	adda.l	#4,a1				; FA7F08  next even vector (status in bits 3-1)
	dbra	d4,xysetvec			; FA7F0E

; Chip 1 channel A ($0D): local loopback at BRG rate.
; WR14=$02 BRG off, src PCLK; WR3=$C0 Rx off; WR5=$E2 Tx off DTR RTS;
; WR14=$12 local loopback; WR14=$13 + BRG on; WR3=$C1 Rx on 8 bit;
; WR5=$EA Tx on 8 bit DTR RTS.  Two NOPs follow every write.
	lea.l	xyvecm.l,a5			; FA7F12  " interrupt vectors established"
	bsr.w	dspmsg				; FA7F18
	move.b	#$e,$feff000d.l			; FA7F1C  ch A: WR14
	nop					; FA7F24
	nop					; FA7F26
	move.b	#2,$feff000d.l			; FA7F28  = $02 BRG source PCLK, BRG off
	nop					; FA7F30
	nop					; FA7F32
	move.b	#3,$feff000d.l			; FA7F34  WR3
	nop					; FA7F3C
	nop					; FA7F3E
	move.b	#$c0,$feff000d.l		; FA7F40  = $C0 Rx 8 bit, Rx off
	nop					; FA7F48
	nop					; FA7F4A
	move.b	#5,$feff000d.l			; FA7F4C  WR5
	nop					; FA7F54
	nop					; FA7F56
	move.b	#$e2,$feff000d.l		; FA7F58  = $E2 DTR, Tx 8 bit, RTS, Tx off
	nop					; FA7F60
	nop					; FA7F62
	move.b	#$e,$feff000d.l			; FA7F64  WR14
	nop					; FA7F6C
	nop					; FA7F6E
	move.b	#$12,$feff000d.l		; FA7F70  = $12 local loopback, PCLK
	nop					; FA7F78
	nop					; FA7F7A
	move.b	#$e,$feff000d.l			; FA7F7C  WR14
	nop					; FA7F84
	nop					; FA7F86
	move.b	#$13,$feff000d.l		; FA7F88  = $13 local loopback, PCLK, BRG on
	nop					; FA7F90
	nop					; FA7F92
	move.b	#3,$feff000d.l			; FA7F94  WR3
	nop					; FA7F9C
	nop					; FA7F9E
	move.b	#$c1,$feff000d.l		; FA7FA0  = $C1 Rx 8 bit, Rx on
	nop					; FA7FA8
	nop					; FA7FAA
	move.b	#5,$feff000d.l			; FA7FAC  WR5
	nop					; FA7FB4
	nop					; FA7FB6
	move.b	#$ea,$feff000d.l		; FA7FB8  = $EA DTR, Tx 8 bit, Tx on, RTS
	nop					; FA7FC0
	nop					; FA7FC2

; Interrupts: WR2=$C0 vector base, WR1=$10 Rx int on all characters
; or special condition (no Tx, no ext/status), WR15=$B8 (break, CTS,
; sync, DCD ext/status sources; inert because WR1 bit 0 = 0),
; WR9=$09 MIE + VIS (status low: vector bits 3-1 = source).
	lea.l	xylpbm.l,a5			; FA7FC4  " 8530 in loopback mode"
	bsr.w	dspmsg				; FA7FCA
	move.b	#2,$feff000d.l			; FA7FCE  ch A: WR2 (vector, shared by both channels)
	nop					; FA7FD6
	nop					; FA7FD8
	move.b	#$c0,$feff000d.l		; FA7FDA  = $C0 vector base
	nop					; FA7FE2
	nop					; FA7FE4
	move.b	#1,$feff000d.l			; FA7FE6  WR1
	nop					; FA7FEE
	nop					; FA7FF0
	move.b	#$10,$feff000d.l		; FA7FF2  = $10 Rx int on all chars/special only
	nop					; FA7FFA
	nop					; FA7FFC
	move.b	#$f,$feff000d.l			; FA7FFE  WR15
	nop					; FA8006
	nop					; FA8008
	move.b	#$b8,$feff000d.l		; FA800A  = $B8 ext/status sources (not enabled)
	nop					; FA8012
	nop					; FA8014
	move.b	#9,$feff000d.l			; FA8016  WR9
	nop					; FA801E
	nop					; FA8020
	move.b	#9,$feff000d.l			; FA8022  = $09 MIE + VIS, status low
	nop					; FA802A
	nop					; FA802C

; Print "interrupt vector set to 0x" + RR2 read via channel A ($0D).
; Channel A RR2 returns WR2 unmodified, so a working card shows C0.
; The value is only displayed, never checked.
	lea.l	xyvecsm.l,a5			; FA802E  " interrupt vector set to 0x"
	bsr.w	dspmsg				; FA8034
	move.b	#2,$feff000d.l			; FA8038  point to RR2
	move.b	$feff000d.l,d5			; FA8040  read RR2 ch A: unmodified vector ($C0)
	bsr.w	vhexb				; FA8046  print 2 hex digits (not checked)
	bsr.w	crlf				; FA804A

; Enable VME IRQ6 at the SCU: save svmeim in oldVIM, set bit 6
; (init already wrote $40 there, so normally no change), save SR in
; oldpsw and drop to IPL 1.  sim ($14: levels 2 and 4) is untouched,
; so HBL (level 2) and VBL (level 4) interrupts keep firing too.
; "Pass: 0x" prints nPassNo, which is cleared and never incremented.
	lea.l	xyl6m.l,a5			; FA804E  " enable level 6 VME interrupts"
	bsr.w	dspmsg				; FA8054
	move.b	svmeimw.w,oldVIM.w		; FA8058  save SCU VME interrupt mask
	bset	#6,svmeimw.w			; FA805E  SCU: enable VME IRQ6 (1 = enabled)
	move.w	sr,oldpsw.w			; FA8064  save SR
	move.w	#$2100,sr			; FA8068  IPL 1: accept levels 2-7
	move.l	#0,nPassNo.w			; FA806C  pass counter, never incremented
	lea.l	xypassm.l,a5			; FA8074  "Pass: 0x"
	bsr.w	dspmsg				; FA807A
	move.l	nPassNo.w,d5			; FA807E
	bsr.w	vhexl				; FA8082  always prints 00000000

; Clear the eight interrupt counters icnt0-icnt7.
	move.w	#7,d0				; FA8086
	lea.l	icnt0.w,a0			; FA808A
xyclrcnt:
	clr.l	(a0)+				; FA808E
	dbra	d0,xyclrcnt			; FA8090

; Send $2000 bytes on chip 1 channel A: wait for RR0 bit 2 (Tx buffer
; empty) - NO TIMEOUT, a card that never shows TBE hangs here - then
; write the low byte of d3 ($FF,$FE..$00, 32 times) to the A data port.
; Each looped-back byte raises one level-6 vectored interrupt with
; vector $CC -> xyrxa -> icnt6.
	move.w	#$1fff,d3			; FA8094  $2000 characters
xytxloop:
	btst	#2,$feff000d.l			; FA8098  ch A RR0 bit 2: Tx buffer empty? (no t-o)
	beq.s	xytxloop			; FA80A0
	move.b	d3,$feff000f.l			; FA80A2  ch A data: send low byte of count
	dbra	d3,xytxloop			; FA80A8

; Short delay (SFA0810: 1000 x subq/bne) for the last bytes to arrive,
; then compare icnt0-icnt7 with xyexpcnt: all 0 except icnt6 = $2000.
; Timing: the last one or two characters are still being shifted when
; the loop ends; the delay must cover them (see vme.md section 5).
	bsr.w	wait				; FA80AC  ~1000-iteration delay for the tail
	move.w	#7,d3				; FA80B0
	lea.l	icnt0.w,a3			; FA80B4
	lea.l	xyexpcnt.l,a4			; FA80B8  expected counts
xychkcnt:
	move.l	(a3)+,d5			; FA80BE
	cmp.l	(a4)+,d5			; FA80C0  count matches?
	bne.s	xyfail				; FA80C2
	dbra	d3,xychkcnt			; FA80C4
	bra.s	xypass				; FA80C8

; xyfail: print the 8 counters as 8-digit hex, red, "Fail at cycle:".
xyfail:
	bsr.w	crlf				; FA80CA
	move.w	#7,d3				; FA80CE
	lea.l	icnt0.w,a3			; FA80D2
xyprtcnt:
	move.l	(a3)+,d5			; FA80D6
	bsr.w	vhexl				; FA80D8
	move.w	#$20,d1				; FA80DC  space
	bsr.w	ascii_out			; FA80E0
	dbra	d3,xyprtcnt			; FA80E4
	bsr.w	crlf				; FA80E8
	move.w	#$500,palette.w			; FA80EC  red background
	movea.l	#falmsg,a5			; FA80F2  "Fail at cycle:"
	bsr.w	dsppf				; FA80F8
	bra.s	xyclean				; FA80FC

; xypass: print "Pass".
xypass:
	bsr.w	crlf				; FA80FE
	movea.l	#pasmsg,a5			; FA8102  "Pass"
	bsr.w	dsppf				; FA8108

; xyclean: channel A WR9=0 (MIE off), WR1=0, WR15=0, WR14=$12, $02,
; $03 (loopback off, BRG on); restore svmeim, SR and vectors $C0-$CE.
xyclean:
	move.b	#9,$feff000d.l			; FA810C  ch A: WR9
	nop					; FA8114
	nop					; FA8116
	move.b	#0,$feff000d.l			; FA8118  = 0 interrupts off (MIE clear)
	nop					; FA8120
	nop					; FA8122
	move.b	#1,$feff000d.l			; FA8124  WR1
	nop					; FA812C
	nop					; FA812E
	move.b	#0,$feff000d.l			; FA8130  = 0
	nop					; FA8138
	nop					; FA813A
	move.b	#$f,$feff000d.l			; FA813C  WR15
	nop					; FA8144
	nop					; FA8146
	move.b	#0,$feff000d.l			; FA8148  = 0
	nop					; FA8150
	nop					; FA8152
	move.b	#$e,$feff000d.l			; FA8154  WR14
	nop					; FA815C
	nop					; FA815E
	move.b	#$12,$feff000d.l		; FA8160  = $12
	nop					; FA8168
	nop					; FA816A
	move.b	#$e,$feff000d.l			; FA816C  WR14
	nop					; FA8174
	nop					; FA8176
	move.b	#2,$feff000d.l			; FA8178  = $02 loopback off
	nop					; FA8180
	nop					; FA8182
	move.b	#$e,$feff000d.l			; FA8184  WR14
	nop					; FA818C
	nop					; FA818E
	move.b	#3,$feff000d.l			; FA8190  = $03 BRG on
	nop					; FA8198
	nop					; FA819A
	move.b	oldVIM.w,svmeimw.w		; FA819C  restore SCU VME interrupt mask
	move.w	oldpsw.w,sr			; FA81A2  restore SR
	move.w	#7,d4				; FA81A6
	movea.l	#$830,a3			; FA81AA  saved vectors
	lea.l	$300.w,a1			; FA81B0  vector $C0
xyrstvec:
	move.l	(a3)+,(a1)+			; FA81B4  restore
	adda.l	#4,a1				; FA81B6
	dbra	d4,xyrstvec			; FA81BC
	rts					; FA81C0

; Xycom Z8530 interrupt handlers, installed at vectors $C0-$CE.
; Each counts its source in icntN and clears the cause; all end at xyidn
; which sends Reset Highest IUS to chip 1.  Only xyrxa should run.
; xytxb: vector $C0, ch B Tx buffer empty -> icnt0, reset Tx int pending.
xytxb:
	addq.l	#1,icnt0.w			; FA81C2  count ch B Tx empty
	move.b	#$28,$feff0009.l		; FA81C6  ch B WR0=$28: reset Tx int pending
	bra.w	xyidn				; FA81CE

; xystb: vector $C2, ch B external/status -> icnt1, reset ext/status.
xystb:
	addq.l	#1,icnt1.w			; FA81D2  count ch B ext/status
	move.b	#$10,$feff0009.l		; FA81D6  ch B WR0=$10: reset ext/status ints
	bra.w	xyidn				; FA81DE

; xyspb: vector $C6, ch B special receive condition -> icnt3.
xyspb:
	addq.l	#1,icnt3.w			; FA81E2  count ch B special receive
	bra.s	xyrxbf				; FA81E6

; xyrxb: vector $C4, ch B receive character available -> icnt2.
; Common B part: read RR1, error-reset if parity/overrun/framing, then a
; dummy read of the B data port.
xyrxb:
	addq.l	#1,icnt2.w			; FA81E8  count ch B receive
xyrxbf:
	move.w	d0,-(sp)			; FA81EC
	move.b	#1,$feff0009.l			; FA81EE  ch B: point to RR1
	move.b	$feff0009.l,d0			; FA81F6  read RR1
	andi.b	#$70,d0				; FA81FC  framing, overrun, parity
	beq.s	xyrxbd				; FA8200
	move.b	#$30,$feff0009.l		; FA8202  ch B WR0=$30: error reset
xyrxbd:
	tst.b	$feff000b.l			; FA820A  ch B data: read and discard
	move.w	(sp)+,d0			; FA8210
	bra.s	xyidn				; FA8212

; xytxa: vector $C8, ch A Tx buffer empty -> icnt4.
xytxa:
	addq.l	#1,icnt4.w			; FA8214  count ch A Tx empty
	move.b	#$28,$feff000d.l		; FA8218  ch A WR0=$28: reset Tx int pending
	bra.s	xyidn				; FA8220

; xysta: vector $CA, ch A external/status -> icnt5.
xysta:
	addq.l	#1,icnt5.w			; FA8222  count ch A ext/status
	move.b	#$10,$feff000d.l		; FA8226  ch A WR0=$10: reset ext/status ints
	bra.s	xyidn				; FA822E

; xyspa: vector $CE, ch A special receive condition -> icnt7.
xyspa:
	addq.l	#1,icnt7.w			; FA8230  count ch A special receive
	bra.s	xyrxaf				; FA8234

; xyrxa: vector $CC, ch A receive character available -> icnt6.
; This is the only interrupt the test expects ($2000 of them).
xyrxa:
	addq.l	#1,icnt6.w			; FA8236  count ch A receive (expected)
xyrxaf:
	move.w	d0,-(sp)			; FA823A
	move.b	#1,$feff000d.l			; FA823C  ch A: point to RR1
	move.b	$feff000d.l,d0			; FA8244  read RR1
	andi.b	#$70,d0				; FA824A  framing, overrun, parity
	beq.s	xyrxad				; FA824E
	move.b	#$30,$feff000d.l		; FA8250  ch A WR0=$30: error reset
xyrxad:
	tst.b	$feff000f.l			; FA8258  ch A data: read and discard
	move.w	(sp)+,d0			; FA825E

; xyidn: WR0=$38 Reset Highest IUS (chip 1, via channel A), rte.
xyidn:
	move.b	#$38,$feff000d.l		; FA8260  WR0=$38: reset highest IUS
	rte					; FA8268

; vhexl/vhexw/vhexb/vhexn: print d5 as 8/4/2/1 hex digits
; in : d5 = value     uses SFA49D2 (print char in d1)
vhexl:
	move.w	d5,-(sp)			; FA826A
	swap	d5				; FA826C
	bsr.w	vhexw				; FA826E
	move.w	(sp)+,d5			; FA8272
vhexw:
	move.w	d5,-(sp)			; FA8274
	asr.w	#8,d5				; FA8276
	bsr.w	vhexb				; FA8278
	move.w	(sp)+,d5			; FA827C
vhexb:
	move.w	d5,-(sp)			; FA827E
	asr.w	#4,d5				; FA8280
	bsr.w	vhexn				; FA8282
	move.w	(sp)+,d5			; FA8286
vhexn:
	andi.b	#$f,d5				; FA8288  low nibble
	addi.b	#$30,d5				; FA828C
	cmpi.b	#$39,d5				; FA8290  above '9'?
	ble.s	vhexout				; FA8294
	addi.b	#7,d5				; FA8296  -> 'A'..'F'
vhexout:
	move.w	d5,d1				; FA829A
	bsr.w	ascii_out			; FA829C  print char
	rts					; FA82A0

	.data			; $FADF7E-$FAE19A

; xyvectb: vme module, Xycom card handlers for vectors $C0..$CE.
xyvectb:
	dc.l	xytxb				; FADF7E
	dc.l	xystb
	dc.l	xyrxb
	dc.l	xyspb
	dc.l	xytxa
	dc.l	xysta
	dc.l	xyrxa
	dc.l	xyspa

; xyexpcnt: vme module, expected icnt0-icnt7: only icnt6 = $2000.
xyexpcnt:
	dc.b	0,0,0,0,0,0,0,0,0,0,0,0		; FADF9E
	dc.b	0,0,0,0,0,0,0,0,0,0,0,0
	dc.b	0,0,' ',0,0,0,0,0
xycmsg:
	dc.b	'Generate VMEbus Interrupts using a Xycom SCC Card',$d,$a,0 ; FADFBE
xyinim:
	dc.b	' initializing 8530s',$d,$a,0	; FADFF2
xyvecm:
	dc.b	' interrupt vectors established',$d,$a,0 ; FAE008
xylpbm:
	dc.b	' 8530 in loopback mode',$d,$a,0 ; FAE029
xyvecsm:
	dc.b	' interrupt vector set to 0x',0	; FAE042
xyl6m:
	dc.b	' enable level 6 VME interrupts',$d,$a,0 ; FAE05E
xypassm:
	dc.b	'Pass: 0x',0			; FAE07F
vmerammsg:
	dc.b	'VME RAM test ',$d,$a,0		; FAE088

; Unreferenced (also unreferenced in Rev 1.4): operator instructions
; for the two-board procedure, and the closing message.
vmeswapm:
	dc.b	$d,$a,$a,$a,9,9,'To complete this test',$d,$a,9,9,9 ; FAE098
	dc.b	'1.) Power down the system',$d,$a,9,9,9,'2.) Install the other VME test PCB',$d,$a,9,9,9
	dc.b	'3.) Power the system up and the test will continue',$d,$a,0
vmeendm:
	dc.b	$d,$a,$a,$a,9,9,'This ends the VME tests',$d,$a,0 ; FAE132
novmemsg:
	dc.b	'No VME board found in system',$d,$a,0 ; FAE152

; xyinitab: (register, value) pairs written to every Xycom control port.
; 4,$44 x16 clock 1 stop no parity | 3,$C0 Rx 8 bit off
; 5,$E2 DTR, Tx 8 bit off, RTS     | 1,$44 W/REQ=request, parity special
; 6,0 / 7,0 sync chars             | 9,0 no MIE | 10,0 NRZ
; 11,$56 Rx+Tx clock = BRG, TRxC = BRG output
; 12,4 / 13,0 BRG time constant 4  | 14,2 BRG src PCLK | 14,3 BRG on
; 3,$C1 Rx on | 5,$EA Tx on DTR RTS | 15,0 | 0,$10 0,$10 reset ext/status
; 9,0 | 1,0 no interrupts.  The 41st byte (0) is alignment padding.
xyinitab:
	dc.b	4,'D',3,$c0,5,$e2,1,'D',6,0,7,0	; FAE171
	dc.b	9,0,$a,0,$b,'V',$c,4,$d,0,$e,2
	dc.b	$e,3,3,$c1,5,$ea,$f,0,0,$10,0,$10
	dc.b	9,0,1,0,0

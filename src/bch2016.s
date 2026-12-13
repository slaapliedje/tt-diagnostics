;----------------------------------------------------------------------------
; bch2016.s : Black Cat Hardware 2016 patch: TT RAM sizing beyond 16 MB
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; Black Cat Hardware's 2016 binary patch (Rev 1.6).  It is not a rebuild:
; four call sites were overwritten with "jsr $FA82xx" + NOP padding and
; three routines were put in the free space after the vme module.
; 1. TT-RAM sizing ($FA02C6 -> bchsize): probe up to $40FFFFFF (1 GB) in
;    1 MB steps instead of stopping at $01FFFFFF (16 MB), 4 NOPs between
;    write and read-back instead of 1.
; 2. TT-RAM size printing ($FA08EC banner, $FA1B70 R test -> bchttmb):
;    full decimal conversion; 1.5 used SFA4858, which prints 0-19 only.
; 3. ST-RAM size printing in the R test ($FA1A6A -> bchstmb): same
;    conversion, at column 35 row 0, without restoring the cursor.
; 4. "Mbytes" -> "MBytes" ($FAB1D5, $FAB1E7), banner "Rev. 1.6" with
;    "Parts (c) 2016, Black Cat Hardware" moved to $FAEDA0, old banner at
;    $FAB1F7 zero-filled.  Nothing else differs between the two ROMs.
; Decimal digits are built in a scratch buffer at $2EF-$2F4 (unused by
; Rev 1.5).  See docs/modules/bch2016.md.

	.include	"hdr.s"

	.if	BCH2016
	.globl	bchbanner,bchsize,bchstmb,bchttmb
	.extern	dspmsg,move_cursor,stmbmsg1,ttmbmsg1

	.text			; $FA82A2-$FA8372

; bchttmb: print TT-RAM size as "<n> MBytes TT RAM.<cr><lf>" (Rev 1.6)
; in : d1 = TT-RAM size in bytes ($208 - $01000000)
; Replaces "swap d1 / lsr.w #4,d1 / bsr SFA4858 / print a5" at $FA08EC
; (banner) and $FA1B70 (R test, inside SFA1B5E, which saves and
; restores the cursor).  Digits are written right to left below $2F3:
; "    ",0 at $2F0-$2F4, so up to 3 digits fit in the buffer; 1024
; (the maximum) also writes $2EF.  Always prints DFAB1E6 ("MBytes TT
; RAM."), ignoring the caller's a5 (same string in both callers).
bchttmb:
	movem.l	d1/a0,-(sp)			; FA82A2  d1 = TT-RAM bytes
	movea.l	#$2f0,a0			; FA82A6  scratch buffer
	move.l	#$20202020,(a0)+		; FA82AC  four spaces
	move.b	#0,(a0)				; FA82B2  terminator at $2F4
	suba.l	#1,a0				; FA82B6  a0 = $2F3: keep one trailing space
	lsr.l	#8,d1				; FA82BC  bytes -> MB (>> 20)
	lsr.l	#8,d1				; FA82BE
	lsr.l	#4,d1				; FA82C0
bchttdig:
	divu.w	#$a,d1				; FA82C2  d1 = MB / 10, remainder in high word
	swap	d1				; FA82C6
	add.b	#$30,d1				; FA82C8  remainder -> ASCII digit
	move.b	d1,-(a0)			; FA82CC  store right to left
	swap	d1				; FA82CE
	andi.l	#$ffff,d1			; FA82D0  keep quotient
	tst.w	d1				; FA82D6
	bne.s	bchttdig			; FA82D8
	movea.l	a0,a5				; FA82DA  a5 = first digit
	movem.l	(sp)+,d1/a0			; FA82DC
	jsr	dspmsg.l			; FA82E0  print number
	lea.l	ttmbmsg1.l,a5			; FA82E6  "MBytes TT RAM."
	jsr	dspmsg.l			; FA82EC
	rts					; FA82F2

; bchsize: TT-RAM sizing loop (Rev 1.6), called from $FA02C6
; in : a0 = $01000000, d0 = $FA5E, busvec = LFA02DC (init)
; out: a0 = first address that failed, or $41000000
; Writes d0 at each 1 MB step, 4 NOPs, compares.  Stops at the first
; mismatch (rts) or at $41000000 (1 GB of TT-RAM).  A bus error goes to
; init's LFA02DC, which reloads sp from a6 and so drops this jsr's return
; address.  Rev 1.5 stopped at $02000000 (16 MB) with one NOP.
; No aliasing check: TT-RAM space above the fitted RAM must bus-error or
; fail the read-back, or the size is overstated.
bchsize:
	move.w	d0,(a0)				; FA82F4  write $FA5E
	nop					; FA82F6
	nop					; FA82F8
	nop					; FA82FA
	nop					; FA82FC
	cmp.w	(a0),d0				; FA82FE  read back
	bne.s	bchszx				; FA8300  no RAM here: done
	adda.l	#$100000,a0			; FA8302  next MB
	cmpa.l	#$41000000,a0			; FA8308  1 GB of TT-RAM probed?
	bne.s	bchsize				; FA830E
bchszx:
	rts					; FA8310

; bchstmb: print ST-RAM size "<n> MBytes ST RAM.  " (Rev 1.6)
; in : d0 = 35 (column), d1 = 0 (row) set by the caller at $FA1A66
; Replaces "lea DFAB1D3,a5 / move.l $204,d2 / bsr SFA1B5E" at $FA1A6A.
; Converts $204 (ST-RAM top) >> 20 to decimal at $2F0 down, then moves
; the cursor to (35,0) with SFA4E18.  Unlike SFA1B5E it does not save
; and restore the cursor ($2CA/$2CC), and the "subi.w #1,$2cc" is dead:
; SFA4E18 overwrites $2CC with d1 (0 after the digit loop).
bchstmb:
	movem.l	d1/a0,-(sp)			; FA8312
	movea.l	#$2f0,a0			; FA8316  scratch buffer
	move.l	#$20200000,(a0)			; FA831C  "  ",0,0 at $2F0-$2F3
	adda.l	#1,a0				; FA8322  a0 = $2F1: keep one trailing space
	move.l	topram.l,d1			; FA8328  ST-RAM top
	lsr.l	#8,d1				; FA832E  bytes -> MB (>> 20)
	lsr.l	#8,d1				; FA8330
	lsr.l	#4,d1				; FA8332
bchstdig:
	divu.w	#$a,d1				; FA8334  d1 = MB / 10, remainder in high word
	swap	d1				; FA8338
	add.b	#$30,d1				; FA833A  remainder -> ASCII digit
	move.b	d1,-(a0)			; FA833E  store right to left
	swap	d1				; FA8340
	andi.l	#$ffff,d1			; FA8342
	tst.w	d1				; FA8348
	bne.s	bchstdig			; FA834A
	movea.l	a0,a5				; FA834C  a5 = first digit
	subi.w	#1,v_cur_cy.w			; FA834E  dead store: SFA4E18 rewrites $2CC
	jsr	move_cursor.l			; FA8354  cursor to (35,0); not restored
	movem.l	(sp)+,d1/a0			; FA835A
	jsr	dspmsg.l			; FA835E  print number
	lea.l	stmbmsg1.l,a5			; FA8364  "MBytes ST RAM.  "
	jsr	dspmsg.l			; FA836A
	rts					; FA8370

	.data			; $FAED9A-$FAEE0B

; Rev 1.6 data.  Six $FF bytes of Rev 1.5 padding stay in front.
	dc.b	$ff,$ff,$ff,$ff,$ff,$ff		; FAED9A

; bchbanner: replaces DFAB1F7 in the menu banner ($FA08B6).
bchbanner:
	dc.b	$d,$a,9,9,'TT Field Service Diagnostic Rev. 1.6',$d,$a,9,9,9,9,6 ; FAEDA0
	dc.b	' 1991, Atari Corp.',$d,$a,9,9,'  Parts ',6,' 2016, Black Cat Hardware',$d,$a,$a,0
	.endif			; BCH2016

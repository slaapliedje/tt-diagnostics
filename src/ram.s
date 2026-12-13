;----------------------------------------------------------------------------
; ram.s : R: ST RAM and TT RAM test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; R: ST RAM and TT RAM test.  Entered from the menu dispatcher with the
; return address on the stack (popped into d5, because the test moves sp).
; Falcon equivalent: RAM.S ramtst (same routine names; TT version adds a
; TT-RAM pass and has no DSP RAM test or size-message table).
;
; ST RAM, in this order:
;  1. Error stack: find a good 256-byte block in $500-$FFF (complement
;     test), a6 = top, a4 = bottom+$38 (20 entries of 10 bytes).
;  2. Low:  copy $10-$3FF to $1000 (or $1400/$1800/$1C00), test $10 to
;     a6-$400 with interrupts masked, restore.
;  3. Mid:  save screen $10000-$17FFF at $20000, show it from there,
;     sp=$500, test a6..$1FFFF, copy screen back.
;  4. High: test $20000..topram ($204) with the '*' blinker on VBL.
;  5. 64K boundary: write block number into the last 256 bytes of each
;     64K block ($xFF00-$xFFFF) up to topram, read back.
; Each tstblk = hilo (checkerboard $AAAA/$5555), addrtst (address and
; byte-swapped address), vidtst (32K blocks displayed by the shifter
; while an ascending/descending pattern is checked).
; TT RAM ($1000000..$208): skipped if $208 = $1000000; first copies 4K of
; ROM to $1020000 and verifies; then hilo + addrtst with the 68030
; caches and burst fills on (CACR |= $1111).  No vidtst, no 64K test.
;
; Errors (R0-R4, address, W: written, R: read, bad bits):
;  R0 no usable error-stack block in $500-$FFF (address = $1000)
;  R1 checkerboard mismatch, or low-RAM/TT-RAM copy verify failure
;  R2 address / byte-swapped address mismatch
;  R3 video-block pattern mismatch, AND (TT bug) 64K-boundary mismatch
;  R4 never produced in this ROM (Falcon used it for the 64K test)

	.include	"hdr.s"

	.globl	chkstk,hilo,ramtst,tstblk,vblkram
	.extern	bchstmb,bchttmb,constat,crlf,dspadd,dspdec
	.extern	dspmsg,dsppf,dsppos,dspspc,dsptst,dspwrd
	.extern	escp,escq,falmsg,move_cursor,pasmsg,stmbmsg
	.extern	ttmbmsg,vblank

	.text			; $FA18BA-$FA1EF0

; ramtst: R - ST RAM and TT RAM test (menu entry)
; in : return address on stack (popped to d5: sp is moved during test)
; out: erflg0 ($4A6) bit 0 set on any error; Pass/Fail displayed twice
;      (ST RAM line, then TT RAM line if TT RAM present)
; Falcon RAM.S ramtst.  Error stack a6 (top) / a4 (bottom) lives in one
; 256-byte block of $500-$FFF; each entry is 10 bytes (stacker).
; Low RAM test runs with SR=$2700 and the MFP ACIA interrupt masked.
ramtst:
	move.l	(sp)+,d5			; FA18BA  return address (sp is moved during the test)
	move.l	topram.w,d6			; FA18BC  d6 = topram (ST RAM top, exclusive)
	movea.l	#rammsg,a5			; FA18C0
	bsr.w	dsptst				; FA18C6  dsptst: title at top of screen
	clr.b	erflg0.w			; FA18CA  clear erflg0
	clr.b	erflg1.w			; FA18CE  clear erflg1
	bclr	#6,mfpimrb.w			; FA18D2  IMRB bit 6: mask keyboard/MIDI ACIA interrupt
	ori.w	#$700,sr			; FA18D8  IPL 7: all interrupts off
	movea.l	#$500,a6			; FA18DC  first error-stack block

; Test the error stack: $500-5FF, 600-6FF, ... F00-FFF.  Each word
; at a6+$100 down to a6+2 is complemented, written, read back.  The
; complement is left in place (not restored).
chkes:
	move.w	#$100,d2			; FA18E2  bytes per block
chkslp:
	move.w	(a6,d2.w),d0			; FA18E6  read
	eori.w	#$ffff,d0			; FA18EA  complement
	move.w	d0,(a6,d2.w)			; FA18EE  write
	move.w	(a6,d2.w),d1			; FA18F2  read back
	cmp.w	d0,d1				; FA18F6
	beq.s	nxtcell				; FA18F8
	adda.l	#$100,a6			; FA18FA  bad cell: try next block
	cmpa.l	#$1000,a6			; FA1900  all blocks up to $FFF bad?
	bge.w	estkfail			; FA1906
	bra.s	chkes				; FA190A
nxtcell:
	subq.w	#2,d2				; FA190C
	bne.s	chkslp				; FA190E

; Found a block: a4 = bottom+$38, a6 = top (bottom+$100).
; Copy system RAM $10-$3FF ($1F8 words) to $1000 and verify; on failure
; try $1400, $1800, $1C00; if all fail skip the low test.
	movea.l	a6,a4				; FA1910  a4 = bottom of block
	adda.l	#$100,a6			; FA1912  a6 = top of error stack
	adda.l	#$38,a4				; FA1918  a4 = bottom + 56 spare bytes
	movea.l	#$10,a0				; FA191E  copy from $10 (bus/address error vectors kept)
	movea.l	#$1000,a1			; FA1924  to $1000
	clr.l	d0				; FA192A
	ori.w	#$1f8,d0			; FA192C  $1F8 words = $10-$3FF
copylow:
	bsr.w	copyver				; FA1930
	beq.s	testlow				; FA1934
	adda.l	#$400,a1			; FA1936  copy failed: try next 1K
	cmpa.l	#$2000,a1			; FA193C  up to $1C00
	bne.s	copylow				; FA1942
	bra.s	testmid				; FA1944  no place to save low RAM: skip low test

; testlow: test $10 .. (a6-$400) (= $10-$1FF with the stack at $500).
; Exception vectors $10-$1FF are overwritten (bus/address error kept),
; so no interrupt or exception other than bus/address error may occur.
testlow:
	movea.l	a1,a5				; FA1946  a5 = saved copy
	movea.l	#$10,a0				; FA1948
	movea.l	a6,a1				; FA194E  end = top of error stack - $400
	suba.l	#$400,a1			; FA1950
	bsr.w	tstblk				; FA1956
	movea.l	a5,a0				; FA195A
	movea.l	#$10,a1				; FA195C
	clr.l	d0				; FA1962
	move.w	#$1f8,d0			; FA1964
	bsr.w	copyver				; FA1968  restore $10-$3FF
	bsr.w	chkstk				; FA196C
	bset	#6,mfpimrb.w			; FA1970  IMRB bit 6: unmask ACIA interrupt
	move.w	#$2400,sr			; FA1976  IPL 4

; testmid: screen $10000-$17FFF copied to $20000 and the shifter moved
; there (v_bas_h=2), sp=$500 (stack in $400-$4FF), test a6..$1FFFF.
; Then sp=$20000 (hard-coded; Falcon restored the saved sp), screen
; copied back and v_bas_h=1.  Assumes a 32000-byte ST-mode screen.
testmid:
	movea.l	#$10000,a0			; FA197A  save current screen $10000-$17FFF
	movea.l	#$20000,a1			; FA1980  to $20000
	move.l	#$4000,d0			; FA1986  16K words
	bsr.w	copyram				; FA198C
	move.b	#2,v_bas_h.w			; FA1990  shifter now displays $02xx00
	movea.l	#$500,sp			; FA1996  stack in $400-$4FF during mid test
	movea.l	a6,a0				; FA199C  test from top of error stack
	movea.l	#$20000,a1			; FA199E  to $1FFFF
	bsr.w	tstblk				; FA19A4
	movea.l	#$20000,sp			; FA19A8  new stack top $20000 (tested area)
	movea.l	#$20000,a0			; FA19AE  copy screen back $20000 -> $10000
	movea.l	#$10000,a1			; FA19B4
	move.l	#$4000,d0			; FA19BA
	bsr.w	copyram				; FA19C0
	move.b	#1,v_bas_h.w			; FA19C4  shifter back to $01xx00
	bsr.w	chkstk				; FA19CA  print errors

; Multiple-test mode (consol bit 7 set): quit to ramdone if a key
; is waiting (constat).
	btst	#7,consol.w			; FA19CE  consol bit 7: multiple-test mode?
	beq.s	ramhi				; FA19D4
	bsr.w	constat				; FA19D6  constat: key waiting?
	tst.b	d0				; FA19DA
	bne.w	ramdone				; FA19DC

; ramhi: VBL vector -> vblkram (blinking '*'), SR=$2200, test
; $20000..topram.  Then the 64K-boundary test.
ramhi:
	lea.l	vblkram.l,a0			; FA19E0  VBL handler: blink '*'
	move.l	a0,vblvec.w			; FA19E6  VBL vector $70
	move.w	#$1e,blkcnt.w			; FA19EA  blkcnt = 30 VBLs
	clr.b	blkstat.w			; FA19F0  blkstat
	move.w	#$2200,sr			; FA19F4  IPL 2: allow VBL
	movea.l	#$20000,a0			; FA19F8  test $20000..topram
	movea.l	topram.w,a1			; FA19FE
	bsr.w	tstblk				; FA1A02

; 64K boundary test: for a0 = $FF00, $1FF00, ... while a0 <= topram,
; fill $xFF00-$xFFFF with the block number (0,1,2...) then verify.  Finds
; address lines that alias 64K blocks.  TT bug: d7=3, so failures are
; reported as R3 (Falcon: R4).  sp = $20000 here, so a stacker call on
; an error pushes into $1FFFC and can corrupt the $1FF00 block.
	move.w	#3,d7				; FA1A06  type 3 (Falcon: 4) - TT reports 64K errors as R3
	movea.l	#$ff00,a0			; FA1A0A  last 256 bytes of first 64K block
	moveq	#0,d0				; FA1A10  data = block number
	moveq	#0,d1				; FA1A12
bound:
	move.w	d0,(a0)+			; FA1A14  write block number
	move.w	a0,d1				; FA1A16  until low word wraps to 0
	cmpi.w	#0,d1				; FA1A18
	bne.s	bound				; FA1A1C
	addq.w	#1,d0				; FA1A1E  next block number
	adda.l	#$ff00,a0			; FA1A20  +$FF00: last 256 bytes of next 64K
	cmpa.l	topram.w,a0			; FA1A26  while a0 <= topram
	ble.s	bound				; FA1A2A
	movea.l	#$ff00,a0			; FA1A2C
	moveq	#0,d0				; FA1A32
bound1:
	cmp.w	(a0)+,d0			; FA1A34  read back
	beq.s	boundok				; FA1A36
	suba.l	#2,a0				; FA1A38
	move.w	(a0),d1				; FA1A3E  data read
	bsr.w	stacker				; FA1A40  stacker
	adda.l	#2,a0				; FA1A44
boundok:
	move.w	a0,d1				; FA1A4A
	cmpi.w	#0,d1				; FA1A4C
	bne.s	bound1				; FA1A50
	addq.w	#1,d0				; FA1A52
	adda.l	#$ff00,a0			; FA1A54
	cmpa.l	topram.w,a0			; FA1A5A
	ble.s	bound1				; FA1A5E

; ramdone: print pending errors, ST RAM size at row 0 col 35, then
; Pass/Fail for ST RAM.
ramdone:
	move.l	d5,-(sp)			; FA1A60
	bsr.w	chkstk				; FA1A62  print errors
	moveq	#35,d0				; FA1A66  column 35
	moveq	#0,d1				; FA1A68  row 0
	.if	BCH2016
	jsr	bchstmb.l			; FA1A6A  1.5 ' Mbytes ST RAM.'; 1.6 bch2016 $FA8312
	nop					; FA1A70  1.5: size = topram
	nop					; FA1A72
	nop					; FA1A74  1.5: print ST RAM size
	nop					; FA1A76
	.else
	lea.l	stmbmsg.l,a5			; FA1A6A  1.5 ' Mbytes ST RAM.'; 1.6 bch2016 $FA8312
	move.l	topram.w,d2			; FA1A70  1.5: size = topram
	bsr.w	dspramsz			; FA1A74  1.5: print ST RAM size
	.endif
	lea.l	pasmsg.l,a5			; FA1A78  'Pass'
	move.b	erflg0.w,erflg1.w		; FA1A7E  erflg1 = erflg0
	tst.b	erflg0.w			; FA1A84  any ST RAM error?
	beq.s	ramstpf				; FA1A88
	move.w	#$500,palette.w			; FA1A8A  red background
	movea.l	#falmsg,a5			; FA1A90  'Fail at cycle:'
ramstpf:
	bsr.w	dsppf				; FA1A96  dsppf: Pass/Fail for ST RAM

; TT RAM: skipped when $208 (TT RAM top) = $1000000.  Quick check:
; copy $800 words of ROM (from tstblk) to $1020000 and verify; on
; failure an R1 is printed and the TT RAM test is abandoned without a
; Pass/Fail line.
	movea.l	#$1000000,a0			; FA1A9A  TT RAM start
	movea.l	ttramtop.w,a1			; FA1AA0  TT RAM top (exclusive), set by init
	cmpa.l	a0,a1				; FA1AA4
	beq.w	ramexit				; FA1AA6  no TT RAM: done
	lea.l	tstblk.l,a0			; FA1AAA  source: 4K of ROM code
	movea.l	#$1020000,a1			; FA1AB0  dest: TT RAM + 128K
	move.l	#$800,d0			; FA1AB6  $800 words
	bsr.w	copyver				; FA1ABC  copy and verify
	bne.w	ramexit				; FA1AC0  TT RAM unusable: give up (R1 printed)
	lea.l	vblkram.l,a0			; FA1AC4  VBL handler: blink '*'
	move.l	a0,vblvec.w			; FA1ACA
	move.w	#$1e,blkcnt.w			; FA1ACE
	clr.b	blkstat.w			; FA1AD4
	move.w	#$2200,sr			; FA1AD8  IPL 2: allow VBL

; CACR |= $1111: instruction cache + burst, data cache + burst.  The
; TT RAM test (hilo + addrtst only, see tstblk) therefore exercises
; 68030 burst line fills from TT RAM.  Restored from $4DC afterwards.
	movec	cacr,d0				; FA1ADC  save CACR
	move.l	d0,cacrsav.w			; FA1AE0  in $4DC
	ori.w	#$1111,d0			; FA1AE4  EI+IBE+ED+DBE: both caches and bursts on
	movec	d0,cacr				; FA1AE8
	movea.l	#$1000000,a0			; FA1AEC  test $1000000..TT RAM top
	movea.l	ttramtop.w,a1			; FA1AF2
	bsr.w	tstblk				; FA1AF6
	move.l	cacrsav.w,d0			; FA1AFA  restore CACR
	movec	d0,cacr				; FA1AFE
	bsr.w	chkstk				; FA1B02  print errors
	moveq	#35,d0				; FA1B06  column 35
	moveq	#1,d1				; FA1B08  row 1
	lea.l	ttmbmsg.l,a5			; FA1B0A  ' Mbytes TT RAM.'
	move.l	ttramtop.w,d2			; FA1B10  size = top - $1000000
	sub.l	#$1000000,d2			; FA1B14
	bsr.w	dspramsz			; FA1B1A
	lea.l	pasmsg.l,a5			; FA1B1E
	tst.b	erflg0.w			; FA1B24  any error (ST or TT)?
	beq.s	retram				; FA1B28
	move.w	#$500,palette.w			; FA1B2A  red background
	movea.l	#falmsg,a5			; FA1B30
retram:
	bsr.w	dsppf				; FA1B36  dsppf: Pass/Fail
ramexit:
	move.w	#$2400,sr			; FA1B3A  IPL 4
	rts					; FA1B3E

; estkfail: no good error-stack block: R0 at the failing block
; address ($1000), red screen, Fail.
estkfail:
	movea.l	a6,a0				; FA1B40  a0 = failing block ($1000)
	movem.l	d0-d1/a0,-(sp)			; FA1B42
	movem.l	(sp)+,d0-d1/a0			; FA1B46
	moveq	#0,d7				; FA1B4A  type 0 (R0)
	bsr.w	dsprame				; FA1B4C
	move.w	#$500,palette.w			; FA1B50  red background
	movea.l	#falmsg,a5			; FA1B56
	bra.s	retram				; FA1B5C

; dspramsz: print RAM size in Mbytes at (d0,d1), cursor restored
; in : d0 = column, d1 = row, d2 = size in bytes, a5 = ' Mbytes ...' text
; Rev 1.5 prints size>>20 with dspdec, which only handles 0-19 (wrong
; for >= 20 MB TT RAM).  Rev 1.6 calls bch2016 $FA82A2: full decimal.
dspramsz:
	move.w	v_cur_cx.w,savx.w		; FA1B5E  save cursor x
	move.w	v_cur_cy.w,savy.w		; FA1B64  save cursor y
	bsr.w	move_cursor			; FA1B6A  gotoxy(d0,d1)
	move.l	d2,d1				; FA1B6E
	.if	BCH2016
	jsr	bchttmb.l			; FA1B70  1.5 size>>20; 1.6 bch2016 $FA82A2 (decimal)
	nop					; FA1B76
	nop					; FA1B78  1.5: dspmsg ' Mbytes ...'
	nop					; FA1B7A
	.else
	swap	d1				; FA1B70  1.5 size>>20; 1.6 bch2016 $FA82A2 (decimal)
	lsr.w	#4,d1				; FA1B72
	bsr.w	dspdec				; FA1B74  dspdec: valid for 0-19 only
	bsr.w	dspmsg				; FA1B78  1.5: dspmsg ' Mbytes ...'
	.endif
	move.w	savx.w,d0			; FA1B7C
	move.w	savy.w,d1			; FA1B80
	bsr.w	move_cursor			; FA1B84  gotoxy: restore cursor
	rts					; FA1B88

; tstblk: test a block of RAM
; in : a0 = start, a1 = end+1, a6/a4 = error stack
; out: a0 preserved; errors on the error stack
; hilo, then addrtst, then (unless the error stack is full, or a0 =
; $1000000 i.e. TT RAM) vidtst with VBL vector -> excep vblank ($FA105A)
; and SR=$2600 (vidtst lowers it to $2200 itself).
tstblk:
	move.l	a0,-(sp)			; FA1B8A
	bsr.w	hilo				; FA1B8C
	cmpa.l	a4,a6				; FA1B90  error stack full?
	ble.s	tstblk1				; FA1B92
	bsr.w	addrtst				; FA1B94
	cmpa.l	a4,a6				; FA1B98
	ble.s	tstblk1				; FA1B9A
	move.w	#$2600,sr			; FA1B9C  IPL 6 (vidtst drops to 2)
	move.l	#vblank,vblvec.w		; FA1BA0  VBL -> excep vblank: clears lcount
	cmpa.l	#$1000000,a0			; FA1BA8  TT RAM: no video test
	beq.s	tstblk1				; FA1BAE
	bsr.w	vidtst				; FA1BB0
tstblk1:
	movea.l	(sp)+,a0			; FA1BB4
	rts					; FA1BB6

; hilo: checkerboard test, type 1 (R1)
; Pass 1 writes $AAAA,$5555 alternately over a0..a1, verifies; pass 2
; writes $5555,$AAAA.  Word accesses only.
hilo:
	moveq	#1,d7				; FA1BB8  type 1 (R1)
	move.w	#$aaaa,d0			; FA1BBA  pattern word 1
	move.w	#$5555,d2			; FA1BBE  pattern word 2
	bsr.w	chkbd1				; FA1BC2
	lsr.w	#1,d0				; FA1BC6  $5555
	lsl.w	#1,d2				; FA1BC8  $AAAA
	bsr.w	chkbd1				; FA1BCA
	rts					; FA1BCE

; chkbd1: write d0/d2 alternately over a0..a1 (a1-a0 must be a
; multiple of 4), then read back and stack mismatches.
chkbd1:
	movea.l	a0,a2				; FA1BD0
chkbd2:
	move.w	d0,(a0)+			; FA1BD2  write even word
	move.w	d2,(a0)+			; FA1BD4  write odd word
	cmpa.l	a0,a1				; FA1BD6
	bne.s	chkbd2				; FA1BD8
	movea.l	a2,a0				; FA1BDA
chkbd3:
	move.w	(a0)+,d1			; FA1BDC  read even word
	cmp.w	d0,d1				; FA1BDE
	beq.s	chkbd4				; FA1BE0
	suba.l	#2,a0				; FA1BE2
	bsr.w	stacker				; FA1BE8
	adda.l	#2,a0				; FA1BEC
chkbd4:
	move.w	(a0)+,d1			; FA1BF2  read odd word
	cmp.w	d1,d2				; FA1BF4
	beq.s	chkbd5				; FA1BF6
	suba.l	#2,a0				; FA1BF8
	swap	d0				; FA1BFE  keep pattern 1 in high word
	move.w	d2,d0				; FA1C00  d0 = data written
	bsr.w	stacker				; FA1C02
	swap	d0				; FA1C06
	adda.l	#2,a0				; FA1C08
chkbd5:
	cmpa.l	a0,a1				; FA1C0E
	bne.s	chkbd3				; FA1C10
	movea.l	a2,a0				; FA1C12
	rts					; FA1C14

; addrtst: address test, type 2 (R2)
; Write the low word of each word's address (A15-A1), verify; then the
; same word byte-swapped (rol.w #8), verify.  Only A1-A15 are encoded,
; so aliasing on A16+ is only caught by the 64K test (ST RAM only).
addrtst:
	movea.l	a0,a2				; FA1C16
	moveq	#2,d7				; FA1C18  type 2 (R2)
wrtaddr:
	move.w	a0,(a0)+			; FA1C1A  write address low word
	cmpa.l	a0,a1				; FA1C1C
	bgt.s	wrtaddr				; FA1C1E
	movea.l	a2,a0				; FA1C20
rdaddr:
	move.w	(a0),d1				; FA1C22
	cmp.w	a0,d1				; FA1C24
	beq.s	rdaddr1				; FA1C26
	move.w	a0,d0				; FA1C28
	bsr.w	stacker				; FA1C2A
rdaddr1:
	adda.l	#2,a0				; FA1C2E
	cmpa.l	a0,a1				; FA1C34
	bgt.s	rdaddr				; FA1C36
	movea.l	a2,a0				; FA1C38
wrtadrs:
	move.w	a0,d0				; FA1C3A
	rol.w	#8,d0				; FA1C3C  byte-swapped address
	move.w	d0,(a0)+			; FA1C3E
	cmpa.l	a0,a1				; FA1C40
	bgt.s	wrtadrs				; FA1C42
	movea.l	a2,a0				; FA1C44
rdadrs:
	move.w	a0,d0				; FA1C46
	rol.w	#8,d0				; FA1C48
	move.w	(a0)+,d1			; FA1C4A
	cmp.w	d1,d0				; FA1C4C
	beq.s	rdadrs1				; FA1C4E
	suba.l	#2,a0				; FA1C50
	bsr.w	stacker				; FA1C56
	adda.l	#2,a0				; FA1C5A
rdadrs1:
	cmpa.l	a0,a1				; FA1C60
	bgt.s	rdadrs				; FA1C62
	movea.l	a2,a0				; FA1C64
	rts					; FA1C66

; vidtst: video RAM test, type 3 (R3).  Skipped for a0 < $400 or a
; block shorter than 32K.  For each 32K block a0..a0+$8000 that fits:
; point the shifter at it (newdsp, waits for VBL), write an ascending
; word count from the bottom and descending from the top (wrtblk),
; compare (cmpblk) while the video DMA is reading the block.  Stops at
; the first failing block.  Video base restored from templ ($21E).
vidtst:
	cmpa.l	#$400,a0			; FA1C68  below $400: skip
	blt.s	skipv				; FA1C6E
	adda.l	#$8000,a0			; FA1C70  at least 32K left?
	cmpa.l	a0,a1				; FA1C76
	bge.s	tstvid				; FA1C78
	suba.l	#$8000,a0			; FA1C7A
skipv:
	rts					; FA1C80
tstvid:
	moveq	#3,d7				; FA1C82  type 3 (R3)
	suba.l	#$8000,a0			; FA1C84
	move.l	a0,d3				; FA1C8A
	move.l	a1,d4				; FA1C8C
	movea.l	a0,a1				; FA1C8E
	adda.l	#$8000,a1			; FA1C90
	move.w	#$2200,sr			; FA1C96  IPL 2: allow VBL
	move.b	v_bas_h.w,d0			; FA1C9A  save video base high
	lsl.w	#8,d0				; FA1C9E
	move.b	v_bas_m.w,d0			; FA1CA0  and mid
	move.l	d0,templ.w			; FA1CA4  templ
scanmem:
	move.l	a0,d0				; FA1CA8
	bsr.w	newdsp				; FA1CAA  display this 32K block
	bsr.w	wrtblk				; FA1CAE  write pattern
	bsr.w	cmpblk				; FA1CB2  verify
	tst.l	d7				; FA1CB6  bit 31 set by cmpblk on error
	bmi.s	tstdone				; FA1CB8
	adda.l	#$8000,a0			; FA1CBA
	adda.l	#$8000,a1			; FA1CC0
	cmpa.l	d4,a1				; FA1CC6  block within the range?
	ble.s	scanmem				; FA1CC8
tstdone:
	move.l	templ.w,d0			; FA1CCA
	move.b	d0,v_bas_m.w			; FA1CCE  restore video base mid
	lsr.l	#8,d0				; FA1CD2
	move.b	d0,v_bas_h.w			; FA1CD4  restore video base high
	move.w	#$2400,sr			; FA1CD8  IPL 4
	movea.l	d4,a1				; FA1CDC
	movea.l	d3,a0				; FA1CDE
	rts					; FA1CE0

; wrtblk: write 0,1,2.. upward from a0 and $FFFF,$FFFE.. downward
; from a1 until the pointers meet (32K block).
wrtblk:
	movea.l	a0,a2				; FA1CE2
	movea.l	a1,a3				; FA1CE4
	moveq	#0,d0				; FA1CE6
	moveq	#-1,d1				; FA1CE8
wrtbk1:
	move.w	d0,(a2)+			; FA1CEA
	move.w	d1,-(a3)			; FA1CEC
	add.w	#1,d0				; FA1CEE
	sub.w	#1,d1				; FA1CF2
	cmpa.l	a2,a3				; FA1CF6
	bgt.s	wrtbk1				; FA1CF8
	rts					; FA1CFA

; cmpblk: verify wrtblk pattern; lower 16K from the bottom, upper 16K
; from the top.  On error: stack it, set d7 bit 31, stop.
cmpblk:
	movea.l	a0,a2				; FA1CFC
	movea.l	a1,a3				; FA1CFE
	suba.l	#$4000,a1			; FA1D00  a1 = midpoint
	moveq	#0,d0				; FA1D06
cmpbk1:
	move.w	(a0)+,d1			; FA1D08
	cmp.w	d0,d1				; FA1D0A
	bne.s	cmpbk5				; FA1D0C
	add.l	#1,d0				; FA1D0E
	cmpa.l	a0,a1				; FA1D14
	bne.s	cmpbk1				; FA1D16
	movea.l	a3,a0				; FA1D18
	movea.l	a2,a1				; FA1D1A
	adda.l	#$4000,a1			; FA1D1C
	moveq	#-1,d0				; FA1D22
cmpbk3:
	move.w	-(a0),d1			; FA1D24
	cmp.w	d0,d1				; FA1D26
	bne.s	cmpbk6				; FA1D28
	sub.w	#1,d0				; FA1D2A
	cmpa.l	a0,a1				; FA1D2E
	bne.s	cmpbk3				; FA1D30
cmpbk8:
	movea.l	a2,a0				; FA1D32
	movea.l	a3,a1				; FA1D34
	rts					; FA1D36
cmpbk5:
	suba.l	#2,a0				; FA1D38
	bsr.w	stacker				; FA1D3E
	adda.l	#2,a0				; FA1D42
	bra.s	cmpbk7				; FA1D48
cmpbk6:
	adda.l	#2,a0				; FA1D4A
	bsr.w	stacker				; FA1D50
	suba.l	#2,a0				; FA1D54
cmpbk7:
	bset	#$1f,d7				; FA1D5A  flag error, stop the video test
	bra.s	cmpbk8				; FA1D5E

; newdsp: wait for the next VBL (lcount $29E cleared by the VBL
; handler, SR=$2200), then set v_bas_m / v_bas_h from d0.
; Hangs forever if no VBL (level 4 autovector $70) interrupt arrives.
newdsp:
	move.w	#$2200,sr			; FA1D60  IPL 2: allow VBL
	move.b	#1,lcount.w			; FA1D64  lcount = 1
newds1:
	tst.b	lcount.w			; FA1D6A  wait until the VBL handler clears it
	bne.s	newds1				; FA1D6E
	move.w	#$2400,sr			; FA1D70  IPL 4
	lsr.l	#8,d0				; FA1D74
	move.b	d0,v_bas_m.w			; FA1D76  video base mid = bits 15-8
	lsr.l	#8,d0				; FA1D7A
	move.b	d0,v_bas_h.w			; FA1D7C  video base high = bits 23-16
	rts					; FA1D80

; copyver: copy d0 words a0 -> a1, verify
; out: Z=1 ok; Z=0 after printing an R1 error (immediately, red screen)
copyver:
	movem.l	a0-a1,-(sp)			; FA1D82
	bsr.w	copyram				; FA1D86
	subq.w	#1,d0				; FA1D8A
copyv1:
	cmpm.w	(a0)+,(a1)+			; FA1D8C  verify copy
	bne.s	copyer				; FA1D8E
	dbra	d0,copyv1			; FA1D90
	movem.l	(sp)+,a0-a1			; FA1D94
	ori.w	#4,sr				; FA1D98  Z=1: success
	rts					; FA1D9C
copyer:
	move.w	#$500,palette.w			; FA1D9E  red at once in case we die
	move.w	(a0),d0				; FA1DA4  data written
	move.w	(a1),d1				; FA1DA6  data read
	movea.l	a1,a0				; FA1DA8
	moveq	#1,d7				; FA1DAA  type 1 (R1)
	bsr.w	dsprame				; FA1DAC
	movem.l	(sp)+,a0-a1			; FA1DB0
	andi.w	#$fffb,sr			; FA1DB4  Z=0: failure
	rts					; FA1DB8

; copyram: copy d0 words a0 -> a1 (word moves)
copyram:
	movem.l	d0/a0-a1,-(sp)			; FA1DBA
	subq.w	#1,d0				; FA1DBE
copyr1:
	move.w	(a0)+,(a1)+			; FA1DC0
	dbra	d0,copyr1			; FA1DC2
	movem.l	(sp)+,d0/a0-a1			; FA1DC6
	rts					; FA1DCA

; stacker: push an error (d7 type, a0 address, d0 written, d1
; read; 10 bytes) unless the stack is full; set erflg0 bit 0, red.
stacker:
	cmpa.l	a4,a6				; FA1DCC  error stack full?
	ble.s	stackx				; FA1DCE
	move.w	d7,-(a6)			; FA1DD0  type
	move.l	a0,-(a6)			; FA1DD2  address
	move.w	d0,-(a6)			; FA1DD4  data written
	move.w	d1,-(a6)			; FA1DD6  data read
	bset	#0,erflg0.w			; FA1DD8  erflg0 bit 0
	move.w	#$500,palette.w			; FA1DDE  red background
stackx:
	rts					; FA1DE4

; chkstk: pop and print every stacked error (dsprame).
chkstk:
	move.l	a4,d0				; FA1DE6
	add.w	#$c8,d0				; FA1DE8  +200: top of error stack
	cmpa.w	d0,a6				; FA1DEC  empty?
	bge.s	chkstkx				; FA1DEE
	move.w	(a6)+,d1			; FA1DF0
	move.w	(a6)+,d0			; FA1DF2
	movea.l	(a6)+,a0			; FA1DF4
	move.w	(a6)+,d7			; FA1DF6
	bsr.w	dsprame				; FA1DF8
	bra.s	chkstk				; FA1DFC
chkstkx:
	rts					; FA1DFE

; dsprame: print 'Rn RAM address=aaaaaaaa W:wwww R:rrrr  bad bits: ..'
; in : d7 = type 0-4, a0 = address, d0 = written, d1 = read
dsprame:
	movem.l	d0-d1/a0,-(sp)			; FA1E00
	move.l	a6,-(sp)			; FA1E04
	cmpi.w	#0,d7				; FA1E06
	bne.s	dsprm1				; FA1E0A
	movea.l	#err10,a5			; FA1E0C
	bra.s	dsprm5				; FA1E12
dsprm1:
	cmpi.w	#1,d7				; FA1E14
	bne.s	dsprm2				; FA1E18
	movea.l	#err11,a5			; FA1E1A
	bra.s	dsprm5				; FA1E20
dsprm2:
	cmpi.w	#2,d7				; FA1E22
	bne.s	dsprm3				; FA1E26
	movea.l	#err12,a5			; FA1E28
	bra.s	dsprm5				; FA1E2E
dsprm3:
	cmpi.w	#3,d7				; FA1E30
	bne.s	dsprm4				; FA1E34
	movea.l	#err13,a5			; FA1E36
	bra.s	dsprm5				; FA1E3C
dsprm4:
	movea.l	#err14,a5			; FA1E3E
dsprm5:
	bsr.w	dspmsg				; FA1E44  dspmsg error code
	move.w	d0,d7				; FA1E48  d7 = written XOR read
	eor.w	d1,d7				; FA1E4A
	move.w	d1,-(sp)			; FA1E4C
	move.w	d0,-(sp)			; FA1E4E
	bsr.w	dspadd				; FA1E50  dspadd: address
	bsr.w	dspspc				; FA1E54  dspspc
	lea.l	wdatam.l,a5			; FA1E58
	bsr.w	dspmsg				; FA1E5E
	move.w	(sp)+,d1			; FA1E62
	bsr.w	dspwrd				; FA1E64  dspwrd: data written
	bsr.w	dspspc				; FA1E68
	lea.l	rdatam.l,a5			; FA1E6C
	bsr.w	dspmsg				; FA1E72
	move.w	(sp)+,d1			; FA1E76
	bsr.w	dspwrd				; FA1E78  dspwrd: data read
	bsr.w	dspbadb				; FA1E7C
	movea.l	(sp)+,a6			; FA1E80
	movem.l	(sp)+,d0-d1/a0			; FA1E82
	rts					; FA1E86

; dspbadb: print the bit numbers (0-15, decimal) set in d7
; (= written XOR read), then CR/LF.
dspbadb:
	lea.l	badbitm.l,a5			; FA1E88
	bsr.w	dspmsg				; FA1E8E
	moveq	#0,d1				; FA1E92
binlp:
	btst	d1,d7				; FA1E94
	beq.s	dbad1				; FA1E96
	move.w	d1,-(sp)			; FA1E98
	bsr.w	dspdec				; FA1E9A
	bsr.w	dspspc				; FA1E9E
	move.w	(sp)+,d1			; FA1EA2
dbad1:
	addq.w	#1,d1				; FA1EA4
	cmpi.w	#$10,d1				; FA1EA6
	bne.s	binlp				; FA1EAA
	bsr.w	crlf				; FA1EAC  crlf
	rts					; FA1EB0

; vblkram: VBL handler during the high-RAM test; every 30 VBLs
; toggles reverse video and prints '*' at row 0, column 13.
vblkram:
	subi.w	#1,blkcnt.w			; FA1EB2  every 30 VBLs
	bne.s	vblkrx				; FA1EB8
	move.w	#$1e,blkcnt.w			; FA1EBA
	movem.l	d0-d7/a0-a6,-(sp)		; FA1EC0
	bsr.w	escp				; FA1EC4  escp: reverse video on
	eori.w	#$ff,blkstat.w			; FA1EC8  toggle blkstat
	bne.s	blkon				; FA1ECE
	bsr.w	escq				; FA1ED0  escq: reverse video off
blkon:
	lea.l	starmsg.l,a5			; FA1ED4
	move.w	#$d,d0				; FA1EDA
	move.w	#0,d1				; FA1EDE
	bsr.w	dsppos				; FA1EE2  dsppos '*' at column 13, row 0
	bsr.w	escq				; FA1EE6
	movem.l	(sp)+,d0-d7/a0-a6		; FA1EEA
vblkrx:
	rte					; FA1EEE

	.data			; $FABD56-$FABDCC
rammsg:
	dc.b	'Testing Ram',$d,$a,0		; FABD56
err10:
	dc.b	'R0 RAM address=',0		; FABD64
err11:
	dc.b	'R1 RAM address=',0		; FABD74
err12:
	dc.b	'R2 RAM address=',0		; FABD84
err13:
	dc.b	'R3 RAM address=',0		; FABD94
err14:
	dc.b	'R4 RAM address=',0		; FABDA4
wdatam:
	dc.b	' W:',0				; FABDB4
rdatam:
	dc.b	' R:',0				; FABDB8
badbitm:
	dc.b	'  bad bits: ',0		; FABDBC
starmsg:
	dc.b	'*',0,0				; FABDC9

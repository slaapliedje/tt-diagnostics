;----------------------------------------------------------------------------
; hires.s : H: high-resolution monitor test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; H: high-resolution (monochrome monitor) test.  Menu 'H', cartridge
; jump table $FA0046.  Falcon equivalent: HIRES.S hires.
; The operator is asked to connect a monochrome monitor; the test polls
; MFP GPIP7 (monochrome monitor detect, 0 = mono connected) until it
; reads 0 (ESC quits).  Meanwhile MFP channel 15 (GPIP7) is vectored to
; hiresi ($FA107A), which on the monitor change waits for a VBL, writes
; long $00000600 to $FF8260 ($FF8260 = 0, TT shift mode $FF8262 = $0600:
; TT high 1280x960) and palette 0 = 3.  The test then draws a pattern at
; $20000 (screen base $020000): one 160-byte TT-high line of $FFFF, then
; 4 lines of $F0F0 and 4 lines of $FFFF alternately up to $45800
; ($25800 = 153600 bytes = 1280 x 960 / 8).  If the previous mode
; was ST high it waits for a key; otherwise it waits until GPIP7 reads 1
; (monitor removed), then restores the shift mode and screen base $010000.
; There is no pass/fail.  The string 'HIGH RESOLUTION TEST NOT IMPLAMENTED
; AT THIS TIME' ($FAD033) is not referenced.  The Falcon-style VBL blink
; routine vbhires ($FA42EC) is present but never installed.

	.include	"hdr.s"

	.globl	hires
	.extern	conin,constat,dsptst,hiresi,initint,monomon
	.extern	wait

	.text			; $FA4200-$FA4314

; hires: H - monochrome monitor test (Falcon HIRES.S hires).
; Installs hiresi ($FA107A) for MFP channel 15 (GPIP7, vector $13C),
; saves ST shift mode bits 1-0 (resmod $4DA) and palette 0 (colsav $4BA).
; Waits for GPIP7 = 0 (mono monitor connected); ESC returns at once.
hires:
	moveq	#15,d0				; FA4200  channel 15: GPIP7 monochrome detect
	movea.l	#hiresi,a2			; FA4202  hiresi: switch to TT high on change
	bsr.w	initint				; FA4208  initint: vector $13C, enable
	movea.l	#monomsg,a5			; FA420C  'Connect monochrome monitor'
	bsr.w	dsptst				; FA4212
	move.b	v_shf_mod.w,d0			; FA4216  ST shift mode
	andi.b	#3,d0				; FA421A
	move.b	d0,resmod.w			; FA421E  resmod
	move.w	palette.w,d0			; FA4222  palette 0
	andi.w	#$777,d0			; FA4226
	move.w	d0,colsav.w			; FA422A  colsav
monotst:
	btst	#7,mfp.w			; FA422E  GPIP7 = 0: mono monitor connected
	beq.s	go_hi				; FA4234
	bsr.w	constat				; FA4236  constat
	tst.w	d0				; FA423A
	beq.s	monotst				; FA423C
	bsr.w	conin				; FA423E  conin
	cmpi.b	#$1b,d0				; FA4242  ESC: quit
	bne.s	monotst				; FA4246
	rts					; FA4248

; go_hi: draw the test pattern at $20000 and point the screen at it.
; The mode switch itself is done by the GPIP7 interrupt (hiresi).
go_hi:
	move.w	#3,palette.w			; FA424A  palette 0 = 3
	movea.l	#$20000,a0			; FA4250  pattern buffer
	move.b	#2,v_bas_h.w			; FA4256  v_bas_h = 2: screen at $020000
	clr.b	v_bas_m.w			; FA425C  v_bas_m = 0
	moveq	#79,d0				; FA4260  80 words: one 1280-pixel line solid
mono0:
	move.w	#$ffff,(a0)+			; FA4262
	dbra	d0,mono0			; FA4266
mono1:
	move.l	#$13f,d0			; FA426A  320 words: 4 lines
mono2:
	move.w	#$f0f0,(a0)+			; FA4270  vertical bars
	dbra	d0,mono2			; FA4274
	move.l	#$13f,d0			; FA4278  320 words
mono3:
	move.w	#$ffff,(a0)+			; FA427E  solid
	dbra	d0,mono3			; FA4282
	cmpa.l	#$45800,a0			; FA4286  end of pattern
	blt.s	mono1				; FA428C

; Wait for the operator: from ST high, a key; otherwise GPIP7 = 1
; (monitor unplugged).  The vblvec save/restore is a leftover of the
; Falcon blink code; no VBL handler is installed.
	move.l	vblvec.w,-(sp)			; FA428E  save VBL vector
	cmpi.b	#2,resmod.w			; FA4292  previous mode ST high?
	bne.s	mono5				; FA4298
	bsr.w	conin				; FA429A  conin: wait for a key
	move.w	#$2700,sr			; FA429E
	move.b	#1,v_bas_h.w			; FA42A2  screen back at $010000
	bne.s	nrmres				; FA42A8  always taken (Z=0 after move #1)
mono5:
	btst	#7,mfp.w			; FA42AA  wait for GPIP7 = 1: monitor removed
	beq.s	mono5				; FA42B0
	move.w	#$2700,sr			; FA42B2
	bsr.w	wait				; FA42B6  wait
	move.b	resmod.w,v_shf_mod.w		; FA42BA  restore ST shift mode
	move.b	#1,v_bas_h.w			; FA42C0  screen back at $010000

; nrmres: restore the default GPIP7 handler monomon ($FA1066, which
; restarts the diagnostic on a monitor change), consol bit 7 unless
; bit 4 is set, palette 0, IPL 4.
nrmres:
	move.l	(sp)+,vblvec.w			; FA42C6  restore VBL vector
	move.l	#monomon,mfpv_mono.w		; FA42CA  monomon: default GPIP7 handler
	btst	#4,consol.w			; FA42D2  consol bit 4 set: several tests running
	bne.s	nrmrs0				; FA42D8
	bset	#7,consol.w			; FA42DA  consol bit 7: back to menu at once
nrmrs0:
	move.w	colsav.w,palette.w		; FA42E0  restore palette 0
	move.w	#$2400,sr			; FA42E6
	rts					; FA42EA

; vbhires: Falcon VBL handler that inverts palette 0 every 120 VBLs
; (templ $21E).  Unreferenced on the TT (dead code).
vbhires:
	move.w	d0,-(sp)			; FA42EC
	clr.b	lcount.w			; FA42EE  lcount = 0
	subi.l	#1,templ.w			; FA42F2  templ - 1
	bne.s	vbhrs				; FA42FA
	move.w	palette.w,d0			; FA42FC
	eori.w	#1,d0				; FA4300  invert
	move.w	d0,palette.w			; FA4304
	move.l	#$78,templ.w			; FA4308  120 VBLs
vbhrs:
	move.w	(sp)+,d0			; FA4310
	rte					; FA4312

	.data			; $FAD033-$FAD0C6
hinotimp:
	dc.b	'HIGH RESOLUTION TEST NOT IMPLAMENTED AT THIS TIME',$d,$a,0 ; FAD033
monomsg:
	dc.b	'Connect monochrome monitor',$d,$a,0,'Disconnect monochrome monitor',$d,$a,0,'Press any key to return to menu',$d,$a,0 ; FAD067

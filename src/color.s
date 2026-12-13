;----------------------------------------------------------------------------
; color.s : C: colour display test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; C: colour display test.  Visual only: never reports Pass/Fail.
; Falcon equivalent: COLOR.S colortst (screen 1 and its timer-B handler
; chblank, coltb0 table) plus TT-only screens 2 and 3.  Caches are turned
; off (CACR=0) for the whole test.
;  Screen 1 (ST low, 320x200x4, at $20000): 16 vertical bars (colour 0
;    five groups wide, then colours 1-15).  Timer B (event count, every
;    2nd display-enable edge) runs chblank from RAM at $1000 and writes
;    one colour into all 16 ST palette registers, giving horizontal red,
;    green, blue and grey ramps over the first 138 lines.  The VBL
;    handler colvbl cycles the TT shift-mode palette bank 0-15 every VBL.
;    Wait for SPACE.
;  Screen 2 (TT shift mode $8100 = smear bit + ST medium, at $30000):
;    TT palette 0=$555, 1=$000, 2=$555, 16..128 step 16 = $500; V-shaped
;    lines drawn in plane 0 from both edges.  Wait for any key.
;  Screen 3 (TT shift mode $0700 = TT low 320x480x256, at $30000):
;    16x16 grid of 256 colour cells, TT palette loaded with 16-step ramps.
;    Wait for any key, restore display, CACR, set consol bit 7 (autoky).
; 'No color--Monochrome monitor' exists but is never printed (no check).

	.include	"hdr.s"

	.globl	colortst
	.extern	conin,disint,enabint,wait

	.text			; $FA22EC-$FA294E

; colortst: C - colour display test (menu entry)
; out: consol ($299) bit 7 set (autoky); no Pass/Fail
; Registers touched: CACR, MFP IERA/IERB/ISRA/TBCR/TBDR, vectors $70 and
; $120, video base $FFFF8201/8203 and byte $FFFF820C, ST palette
; $FFFF8240-825E, ST shift mode $FFFF8260 (word write), TT shift mode
; $FFFF8262, TT palette $00FF8400-$00FF85FE (24-bit absolute).
colortst:
	movec	cacr,d0				; FA22EC  save CACR
	move.l	d0,cacrsav.w			; FA22F0  in cacrsav
	clr.l	d0				; FA22F4
	movec	d0,cacr				; FA22F6  CACR = 0: caches off
	clr.w	colbank.w			; FA22FA  palette bank counter for colvbl
	bsr.w	colbars				; FA22FE  draw the bars (at $30000)
	bsr.w	savdsp				; FA2302  save video base, palette, shift mode

; Copy chblank (105 bytes from $FA26BE) to RAM at $1000 and point the
; timer B vector there: the handler must be fast and ROM fetches are
; slow with the caches off.  It still reads coltb0 from ROM.
	lea.l	chblank.l,a0			; FA2306  timer-B handler in ROM
	movea.l	#$1000,a1			; FA230C  copied to $1000
	move.w	#$68,d7				; FA2312  105 bytes
cpyhbl:
	move.b	(a0)+,(a1)+			; FA2316
	dbra	d7,cpyhbl			; FA2318
	move.l	vblvec.w,vblsav.w		; FA231C  save VBL vector
	move.l	mfpv_tmb.w,tmbsav.w		; FA2322  save timer B vector ($120)
	move.l	#colvbl,vblvec.w		; FA2328  VBL -> colvbl

; MFP: IERA=0 (all A-channel interrupts off), IERB=$40 (only the ACIA,
; for the keyboard), TBDR=2, TBCR=8 (timer B event-count mode, input =
; display enable), then enable channel 8 (timer B) in IERA and IMRA.
	movea.l	#mfp,a0				; FA2330
	move.b	6(a0),ierasav.w			; FA2336  save IERA
	move.b	8(a0),ierbsav.w			; FA233C  save IERB
	clr.b	6(a0)				; FA2342  IERA = 0
	move.b	#$40,8(a0)			; FA2346  IERB = $40: ACIA only
	move.b	#2,$20(a0)			; FA234C  TBDR = 2: every 2nd event
	move.b	#8,$1a(a0)			; FA2352  TBCR = 8: event count mode
	move.l	#$1000,mfpv_tmb.w		; FA2358  timer B vector -> RAM copy
	moveq	#8,d0				; FA2360  MFP channel 8 = timer B
	bsr.w	enabint				; FA2362  enabint: set IERA/IMRA bit
	clr.w	$4e6.w				; FA2366
	move.w	#$2200,sr			; FA236A  IPL 2: VBL and MFP on
	clr.w	colors.w			; FA236E
	move.b	#2,v_bas_h.w			; FA2372  video base high = $02
	clr.b	v_bas_m.w			; FA2378  video base mid = 0
	clr.b	v_bas_lw.w			; FA237C  byte $FFFF820C (not v_bas_l $820D)

; Wait for SPACE.  The code at cdelay (Falcon: timed run in multi-test
; mode) is never reached.
ckeywt:
	bsr.w	conin				; FA2380  conin
	cmpi.w	#$20,d0				; FA2384  SPACE?
	bne.s	ckeywt				; FA2388
	bra.s	cret				; FA238A
cdelay:
	move.w	#$1388,d1			; FA238C  unreachable (Falcon cdelay)
cdel0:
	bsr.w	wait				; FA2390  wait
	dbra	d1,cdel0			; FA2394

; Screen 1 done: disable timer B, restore IERA/IERB and vectors.
; Screen 2: TT shift mode $8100 (bit 15 smear/sample-hold + mode 1, ST
; medium), video base $030000, draw it, wait for a key.
; Screen 3: TT shift mode $0700 (mode 7, TT low 256 colours), wait.
cret:
	move.w	#$2400,sr			; FA2398  IPL 4
	moveq	#8,d0				; FA239C
	bsr.w	disint				; FA239E  disint: timer B off
	lea.l	mfp.w,a0			; FA23A2
	move.b	ierasav.w,6(a0)			; FA23A6  restore IERA
	move.b	ierbsav.w,8(a0)			; FA23AC  restore IERB
	move.l	vblsav.w,vblvec.w		; FA23B2  restore VBL vector
	move.l	tmbsav.w,mfpv_tmb.w		; FA23B8  restore timer B vector
	move.w	#$8100,tt_shmod.w		; FA23BE  TT shift: smear (bit 15) + ST medium
	move.b	#3,v_bas_h.w			; FA23C4  video base high = $03
	clr.b	v_bas_m.w			; FA23CA  video base mid = 0
	bsr.w	smearscr			; FA23CE  draw screen 2
	bsr.w	conin				; FA23D2  wait for a key
	bsr.w	ttlowscr			; FA23D6  draw screen 3
	move.w	#$700,tt_shmod.w		; FA23DA  TT shift: mode 7, TT low 256 colours
	bsr.w	ttpalset			; FA23E0  load the 256 TT palette entries
	bsr.w	conin				; FA23E4  wait for a key
	bsr.w	resdsp				; FA23E8  restore display
	move.l	cacrsav.w,d0			; FA23EC  restore CACR
	movec	d0,cacr				; FA23F0
	bset	#7,consol.w			; FA23F4  consol bit 7 (autoky)
	rts					; FA23FA

; smearscr: build screen 2 at $30000 (ST medium layout, 160-byte
; lines): clear 128K, TT palette 0=$555,1=0,2=$555, entries 16,32..128 =
; $500; then 16-line diagonal strokes in plane 0 from the left and right
; edges, stepping 4 bytes inward until they meet.
smearscr:
	lea.l	$30000.l,a0			; FA23FC
	move.l	#$8000,d7			; FA2402
smclr:
	clr.l	(a0)+				; FA2408  clear 128K
	subq.w	#1,d7				; FA240A
	bne.s	smclr				; FA240C
	lea.l	tt_pal.l,a0			; FA240E  TT palette $00FF8400
	clr.w	d0				; FA2414
	move.w	#$555,(a0,d0.w)			; FA2416  entry 0 = grey
	move.w	#0,2(a0,d0.w)			; FA241C  entry 1 = black
	move.w	#$555,4(a0,d0.w)		; FA2422  entry 2 = grey
	move.w	#$500,d1			; FA2428  dark red
smpal:
	add.w	#$20,d0				; FA242C  entries 16, 32, .. 128
	move.w	d1,(a0,d0.w)			; FA2430
	cmp.w	#$100,d0			; FA2434
	bne.s	smpal				; FA2438
	lea.l	$30000.l,a0			; FA243A
	move.w	#0,d2				; FA2440  left offset
	move.w	#$9e,d3				; FA2444  right offset (last word of the line)
smcol:
	move.w	#$8000,d0			; FA2448  leftmost pixel
	move.w	#1,d1				; FA244C  rightmost pixel
	moveq	#15,d7				; FA2450
smline:
	move.w	d0,(a0,d2.w)			; FA2452  left stroke
	move.w	d1,(a0,d3.w)			; FA2456  right stroke
	adda.w	#$a0,a0				; FA245A  next line (160 bytes)
	lsr.w	#1,d0				; FA245E
	lsl.w	#1,d1				; FA2460
	dbra	d7,smline			; FA2462
	addq.w	#4,d2				; FA2466  4 bytes = 16 pixels in 2 planes
	subq.w	#4,d3				; FA2468
	cmp.w	d2,d3				; FA246A
	bgt.s	smcol				; FA246C
	rts					; FA246E

; savdsp: save video base (high/mid/byte $FFFF820C) to $4E8, the 16
; ST palette registers to $4BA, ST shift mode to $4EC.
; Note: reads byte $FFFF820C, not v_bas_l at $FFFF820D.
savdsp:
	movem.l	d0/a0-a1,-(sp)			; FA2470
	clr.l	v_bas_sv.w			; FA2474
	move.b	v_bas_h.w,d0			; FA2478  video base high
	lsl.w	#8,d0				; FA247C
	move.b	v_bas_m.w,d0			; FA247E  video base mid
	lsl.l	#8,d0				; FA2482
	move.b	v_bas_lw.w,d0			; FA2484  byte $FFFF820C (not $820D)
	move.l	d0,v_bas_sv.w			; FA2488
	lea.l	palette.w,a0			; FA248C  ST palette
	lea.l	colsav.w,a1			; FA2490  saved at $4BA
	moveq	#15,d0				; FA2494
savpal:
	move.w	(a0)+,(a1)+			; FA2496
	dbra	d0,savpal			; FA2498
	move.b	v_shf_mod.w,shfmodsv.w		; FA249C  save ST shift mode
	movem.l	(sp)+,d0/a0-a1			; FA24A2
	rts					; FA24A6

; resdsp: wait for a VBL (lcount), restore ST shift mode, video base
; (writes byte $FFFF820C) and the 16 ST palette registers.
resdsp:
	movem.l	d7/a0-a1,-(sp)			; FA24A8
	move.w	#1,lcount.w			; FA24AC  lcount = 1
	move.w	sr,d6				; FA24B2
	move.w	#$2200,sr			; FA24B4  IPL 2: allow VBL
resds0:
	cmpi.b	#0,lcount.w			; FA24B8  wait for VBL
	bne.s	resds0				; FA24BE
	move.b	shfmodsv.w,v_shf_mod.w		; FA24C0  restore ST shift mode
	move.b	v_bas_svh.w,v_bas_h.w		; FA24C6  restore video base high
	move.b	v_bas_svm.w,v_bas_m.w		; FA24CC  restore video base mid
	move.b	v_bas_svl.w,v_bas_lw.w		; FA24D2  byte $FFFF820C
	lea.l	palette.w,a0			; FA24D8  restore 16 ST palette registers
	lea.l	colsav.w,a1			; FA24DC
	moveq	#15,d7				; FA24E0
respal:
	move.w	(a1)+,(a0)+			; FA24E2
	dbra	d7,respal			; FA24E4
	move.w	d6,sr				; FA24E8
	movem.l	(sp)+,d7/a0-a1			; FA24EA
	rts					; FA24EE

; colbars: build the screen-1 bar pattern at $30000
; Clears $8001 longs from $30000, then 200 ST-low lines of 160 bytes:
; 5 groups of colour 0, then one 16-pixel group of each colour 1-15.
; NOTE: the shifter is pointed at $020000 for screen 1 (Falcon drew and
; displayed at $20000), so these bars are not what screen 1 shows.
colbars:
	move.l	d7,-(sp)			; FA24F0
	movea.l	#$30000,a0			; FA24F2
	move.w	#$8000,d7			; FA24F8
LFA24FC:
	clr.l	(a0)+				; FA24FC  $8001 longs
	dbra	d7,LFA24FC			; FA24FE
	movea.l	#$30000,a0			; FA2502
	move.l	#$c7,d0				; FA2508  200 lines
	moveq	#0,d1				; FA250E
scrnln:
	moveq	#1,d2				; FA2510
	add.l	#$28,d1				; FA2512  skip 5 groups of colour 0 (40 bytes)
color16:
	clr.l	d3				; FA2518
tstwrd:
	btst	d3,d2				; FA251A  plane d3 set for this colour?
	beq.s	nxtwrd				; FA251C
	move.w	#$ffff,(a0,d1.w)		; FA251E  16 pixels in this plane
nxtwrd:
	addq.w	#2,d1				; FA2524
	addq.w	#1,d3				; FA2526
	cmpi.b	#4,d3				; FA2528
	bne.s	tstwrd				; FA252C
	addq.w	#1,d2				; FA252E
	cmpi.w	#$10,d2				; FA2530
	bne.s	color16				; FA2534
	dbra	d0,scrnln			; FA2536
	move.l	(sp)+,d7			; FA253A
	rts					; FA253C

; ttlowscr: build screen 3 at $30000 (TT low: 320 bytes per line,
; 8 interleaved planes): clear $9601 longs (153604 bytes), then 16 rows
; x 16 lines, each line 16 cells of 16 pixels, colours 0..255.
ttlowscr:
	movea.l	#$30000,a0			; FA253E
	move.w	#$9600,d7			; FA2544  $9601 longs
LFA2548:
	clr.l	(a0)+				; FA2548
	dbra	d7,LFA2548			; FA254A
	movea.l	#$30000,a0			; FA254E
	moveq	#0,d0				; FA2554
ttlowrow:
	moveq	#15,d1				; FA2556  16 lines per row
LFA2558:
	bsr.w	colcells			; FA2558
	adda.l	#$140,a0			; FA255C  next line (320 bytes)
	dbra	d1,LFA2558			; FA2562
	add.w	#$10,d0				; FA2566  next 16 colours
	cmpi.w	#$100,d0			; FA256A
	bne.s	ttlowrow			; FA256E
	rts					; FA2570

; colcells: one line of 16 cells (16 bytes each) in colours d0..d0+15
; by setting the planes whose bit is set in the colour number.
colcells:
	movem.l	d0-d1/a0,-(sp)			; FA2572
	clr.l	d3				; FA2576
LFA2578:
	clr.l	d1				; FA2578
	clr.l	d2				; FA257A
LFA257C:
	btst	d1,d0				; FA257C  plane d1 set for this colour?
	beq.s	LFA2586				; FA257E
	move.w	#$ffff,(a0,d2.w)		; FA2580
LFA2586:
	addq.w	#2,d2				; FA2586
	addq.w	#1,d1				; FA2588
	cmpi.b	#8,d1				; FA258A  8 planes
	bne.s	LFA257C				; FA258E
	addq.w	#1,d0				; FA2590
	adda.l	#$10,a0				; FA2592  next 16-pixel cell
	addq.w	#1,d3				; FA2598
	cmp.w	#$10,d3				; FA259A
	bne.s	LFA2578				; FA259E
	movem.l	(sp)+,d0-d1/a0			; FA25A0
	rts					; FA25A4

; ttpalset: fill the 256 TT palette entries ($00FF8400) with ramps:
; 2 x (R, G, B, cyan, magenta, yellow) 16-step ramps with a $000/$222
; offset, then $700+$11n, $070+$101n, $007+$110n, grey $111n; finally
; entry 0 = $555.
ttpalset:
	lea.l	tt_pal.l,a0			; FA25A6
	clr.w	d1				; FA25AC
LFA25AE:
	clr.w	d0				; FA25AE
	moveq	#15,d7				; FA25B0
	move.w	d1,d3				; FA25B2
	andi.w	#$ff,d3				; FA25B4  red ramp, keep G/B offset
LFA25B8:
	move.w	d0,d2				; FA25B8
	or.w	d3,d2				; FA25BA
	move.w	d2,(a0)+			; FA25BC
	add.w	#$100,d0			; FA25BE
	dbra	d7,LFA25B8			; FA25C2
	clr.w	d0				; FA25C6
	moveq	#15,d7				; FA25C8
	move.w	d1,d3				; FA25CA
	andi.w	#$f0f,d3			; FA25CC  green ramp
LFA25D0:
	move.w	d0,d2				; FA25D0
	or.w	d3,d2				; FA25D2
	move.w	d2,(a0)+			; FA25D4
	add.w	#$10,d0				; FA25D6
	dbra	d7,LFA25D0			; FA25DA
	clr.w	d0				; FA25DE
	moveq	#15,d7				; FA25E0
	move.w	d1,d3				; FA25E2
	andi.w	#$ff0,d3			; FA25E4  blue ramp
LFA25E8:
	move.w	d0,d2				; FA25E8
	or.w	d3,d2				; FA25EA
	move.w	d2,(a0)+			; FA25EC
	add.w	#1,d0				; FA25EE
	dbra	d7,LFA25E8			; FA25F2
	clr.w	d0				; FA25F6
	moveq	#15,d7				; FA25F8
	move.w	d1,d3				; FA25FA
	andi.w	#$f00,d3			; FA25FC  cyan ramp
LFA2600:
	move.w	d0,d2				; FA2600
	or.w	d3,d2				; FA2602
	move.w	d2,(a0)+			; FA2604
	add.w	#$11,d0				; FA2606
	dbra	d7,LFA2600			; FA260A
	clr.w	d0				; FA260E
	moveq	#15,d7				; FA2610
	move.w	d1,d3				; FA2612
	andi.w	#$f0,d3				; FA2614  magenta ramp
LFA2618:
	move.w	d0,d2				; FA2618
	or.w	d3,d2				; FA261A
	move.w	d2,(a0)+			; FA261C
	add.w	#$101,d0			; FA261E
	dbra	d7,LFA2618			; FA2622
	clr.w	d0				; FA2626
	moveq	#15,d7				; FA2628
	move.w	d1,d3				; FA262A
	andi.w	#$f,d3				; FA262C  yellow ramp
LFA2630:
	move.w	d0,d2				; FA2630
	or.w	d3,d2				; FA2632
	move.w	d2,(a0)+			; FA2634
	add.w	#$110,d0			; FA2636
	dbra	d7,LFA2630			; FA263A
	add.w	#$222,d1			; FA263E  second set with offset $222
	cmp.w	#$444,d1			; FA2642
	bne.w	LFA25AE				; FA2646
	move.w	#$700,d0			; FA264A  red to white
	move.w	#$f,d7				; FA264E
LFA2652:
	move.w	d0,(a0)+			; FA2652
	add.w	#$11,d0				; FA2654
	dbra	d7,LFA2652			; FA2658
	move.w	#$70,d0				; FA265C  green to white
	move.w	#$f,d7				; FA2660
LFA2664:
	move.w	d0,(a0)+			; FA2664
	add.w	#$101,d0			; FA2666
	dbra	d7,LFA2664			; FA266A
	move.w	#7,d0				; FA266E  blue to white
	move.w	#$f,d7				; FA2672
LFA2676:
	move.w	d0,(a0)+			; FA2676
	add.w	#$110,d0			; FA2678
	dbra	d7,LFA2676			; FA267C
	clr.w	d0				; FA2680  grey ramp
	moveq	#15,d7				; FA2682
LFA2684:
	move.w	d0,(a0)+			; FA2684
	add.w	#$111,d0			; FA2686
	dbra	d7,LFA2684			; FA268A
	lea.l	tt_pal.l,a0			; FA268E
	move.w	#$555,(a0)			; FA2694  entry 0 = grey
	rts					; FA2698

; colvbl: VBL handler for screen 1
; Clears lcount (timer-B line counter), increments $4E4 (0..15) and
; writes it to the TT shift mode (ST low, palette bank n), then writes
; word 0 to $FFFF8260 (ST shift mode low).
colvbl:
	clr.b	lcount.w			; FA269A  lcount = 0: top of frame
	addi.w	#1,colbank.w			; FA269E  next palette bank
	cmpi.w	#$10,colbank.w			; FA26A4
	bne.s	LFA26B0				; FA26AA
	clr.w	colbank.w			; FA26AC
LFA26B0:
	move.w	colbank.w,tt_shmod.w		; FA26B0  TT shift: ST low, bank n
	move.w	#0,v_shf_mod.w			; FA26B6  ST shift mode (word write)
	rte					; FA26BC

; chblank: timer B handler, copied to and run from $1000
; Every 2nd display-enable edge.  Lines 0..68 (lcount): busy-wait 76
; dbra loops (to land in the horizontal blank), then write coltb0[collin]
; to all 16 ST palette registers ($FFFF8240-825E) and step collin.
; Clears MFP ISRA bit 0 (software end-of-interrupt) and counts lcount.
; Falcon COLOR.S chblank (coldel=30; TT uses $4B).
chblank:
	movem.l	d0-d1/a0-a1,-(sp)		; FA26BE
	cmpi.b	#$44,lcount.w			; FA26C2  past line 68*2?
	bgt.w	chbquit				; FA26C8
	cmpi.b	#0,lcount.w			; FA26CC  top of screen?
	bne.s	colset				; FA26D2
	clr.b	collin.w			; FA26D4  collin = 0
colset:
	move.w	#$4b,d0				; FA26D8  delay to reach horizontal blank
colst0:
	dbra	d0,colst0			; FA26DC
	movea.l	#v_shf_mod,a0			; FA26E0  end of ST palette ($FFFF8260)
	movea.l	#coltb0,a1			; FA26E6  colour table in ROM
	moveq	#0,d0				; FA26EC
	move.b	collin.w,d0			; FA26EE
	move.w	(a1,d0.w),d1			; FA26F2
	swap	d1				; FA26F6
	move.w	(a1,d0.w),d1			; FA26F8
	move.l	d1,-(a0)			; FA26FC  fill palette 15..0 downwards
	move.l	d1,-(a0)			; FA26FE
	move.l	d1,-(a0)			; FA2700
	move.l	d1,-(a0)			; FA2702
	move.l	d1,-(a0)			; FA2704
	move.l	d1,-(a0)			; FA2706
	move.l	d1,-(a0)			; FA2708
	move.l	d1,-(a0)			; FA270A
	addq.b	#2,collin.w			; FA270C  next colour
chbquit:
	movea.l	#mfp,a0				; FA2710
	bclr	#0,$e(a0)			; FA2716  ISRA bit 0: end of timer-B interrupt
	addq.b	#1,lcount.w			; FA271C  count events
	movem.l	(sp)+,d0-d1/a0-a1		; FA2720
	rte					; FA2724

; coltb0l/coltb1l: linear 4-bit-per-gun versions of coltb0/coltb1
; (red, green, blue, white / cyan, magenta, yellow, white ramps).
; Not referenced.  The first byte is copied with chblank (harmless).
coltb0l:
	dc.w	$0000,$0000,$0100,$0200,$0300,$0400,$0500,$0600 ; FA2726
	dc.w	$0700,$0800,$0900,$0a00,$0b00,$0c00,$0d00,$0e00
	dc.w	$0f00,$0000,$0000,$0010,$0020,$0030,$0040,$0050
	dc.w	$0060,$0070,$0080,$0090,$00a0,$00b0,$00c0,$00d0
	dc.w	$00e0,$00f0,$0000,$0000,$0001,$0002,$0003,$0004
	dc.w	$0005,$0006,$0007,$0008,$0009,$000a,$000b,$000c
	dc.w	$000d,$000e,$000f,$0000,$0000,$0111,$0222,$0333
	dc.w	$0444,$0555,$0666,$0777,$0888,$0999,$0aaa,$0bbb
	dc.w	$0ccc,$0ddd,$0eee,$0fff,$0000
coltb1l:
	dc.w	$0000,$0000,$0011,$0022,$0033,$0044,$0055,$0066 ; FA27B0
	dc.w	$0077,$0088,$0099,$00aa,$00bb,$00cc,$00dd,$00ee
	dc.w	$00ff,$0000,$0000,$0110,$0220,$0330,$0440,$0550
	dc.w	$0660,$0770,$0880,$0990,$0aa0,$0bb0,$0cc0,$0dd0
	dc.w	$0ee0,$0ff0,$0000,$0000,$0101,$0202,$0303,$0404
	dc.w	$0505,$0606,$0707,$0808,$0909,$0a0a,$0b0b,$0c0c
	dc.w	$0d0d,$0e0e,$0f0f,$0000,$0000,$0111,$0222,$0333
	dc.w	$0444,$0555,$0666,$0777,$0888,$0999,$0aaa,$0bbb
	dc.w	$0ccc,$0ddd,$0eee,$0fff,$0000

; coltb0: colours for screen 1, STe nibble order (bit 3 = LSB):
; red, green, blue, white ramps, 17 words each, plus a final 0.  Only
; the first 69 words are used.  coltb1 (cyan, magenta, yellow, white) is
; not referenced (the Falcon showed it on a second screen).
coltb0:
	dc.w	$0000,$0000,$0800,$0100,$0900,$0200,$0a00,$0300 ; FA283A
	dc.w	$0b00,$0400,$0c00,$0500,$0d00,$0600,$0e00,$0700
	dc.w	$0f00,$0000,$0000,$0080,$0010,$0090,$0020,$00a0
	dc.w	$0030,$00b0,$0040,$00c0,$0050,$00d0,$0060,$00e0
	dc.w	$0070,$00f0,$0000,$0000,$0008,$0001,$0009,$0002
	dc.w	$000a,$0003,$000b,$0004,$000c,$0005,$000d,$0006
	dc.w	$000e,$0007,$000f,$0000,$0000,$0888,$0111,$0999
	dc.w	$0222,$0aaa,$0333,$0bbb,$0444,$0ccc,$0555,$0ddd
	dc.w	$0666,$0eee,$0777,$0fff,$0000
coltb1:
	dc.w	$0000,$0000,$0088,$0011,$0099,$0022,$00aa,$0033 ; FA28C4
	dc.w	$00bb,$0044,$00cc,$0055,$00dd,$0066,$00ee,$0077
	dc.w	$00ff,$0000,$0000,$0880,$0110,$0990,$0220,$0aa0
	dc.w	$0330,$0bb0,$0440,$0cc0,$0550,$0dd0,$0660,$0ee0
	dc.w	$0770,$0ff0,$0000,$0000,$0808,$0101,$0909,$0202
	dc.w	$0a0a,$0303,$0b0b,$0404,$0c0c,$0505,$0d0d,$0606
	dc.w	$0e0e,$0707,$0f0f,$0000,$0000,$0888,$0111,$0999
	dc.w	$0222,$0aaa,$0333,$0bbb,$0444,$0ccc,$0555,$0ddd
	dc.w	$0666,$0eee,$0777,$0fff,$0000

	.data			; $FAC189-$FAC1A6
nocolor:
	dc.b	'No color--Monochrome monitor',0 ; FAC189

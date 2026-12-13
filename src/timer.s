;----------------------------------------------------------------------------
; timer.s : T: MFP timer, sync, display enable, video counter, bus timing
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; T: MFP timers, Glue video timing, Memory Controller, bus timing, ROM wait
; states.  Entered from the menu ('T', table $FAB156), from the cartridge
; jump table ($FA002A) and from the power-up sequence ($FA0432).
; Falcon equivalent: TIMER.S timtst ("FROM TIMER.TT"); T0-T6 are the same
; code.  The TT adds a ROM read-time / wait-state test (not in Falcon).
;
; Order:
;  T0  MFP timers A, B, C, D: each at /200, data 4 (325.5 us), must
;      interrupt within the timdel dbra loop, and the ISR must see its own
;      in-service bit set (software end-of-interrupt mode).
;  T1  vertical sync: level-4 VBL autovector clears lcount.  10 passes.
;  T2  horizontal sync: level-2 HBL autovector clears intflg (IPL 0).
;  T3  display enable: MFP timer B event count (TBI = DE) interrupts.
;      NOTE: the T1-T3 time-outs never fire on the TT (timer A interrupt
;      is disabled); a missing VBL/HBL/DE hangs the test.
;  T4  video address counter: for screen bases $2000..$400000 below the top
;      of ST RAM, the counter $FF8205/7/9 read after every 2nd DE edge must
;      lie within the current 2-line window.
;  T5  PSG write executed from RAM must not bus-error.
;  T6  FDC (1772) status read executed from RAM must not bus-error.
;  ROM read time: 512 KB of ROM at $E00000 summed with timer A ticking at
;      24576 Hz; first with wait states on, then with bit 7 of the word at
;      $FF8000 set ("wait states off").  Bit 7 must read back set, the four
;      checksums must match, and the second count must be strictly smaller.
; Error bits in erflg0 ($4A6): 0 T0, 1 T1, 2 T2, 3 T3, 4 T4, 5 T5/T6.

	.include	"hdr.s"

	.globl	timtst
	.extern	be_tst,chksum,crlf,csmsg,d_dsp,disint
	.extern	dspadd,dspmsg,dsppf,dspspc,dsptst,dspwrd
	.extern	enabint,falmsg,horizbl,initint,lbmove,pasmsg
	.extern	romcs,rsinit,setout,timerac,timerin,wait

	.text			; $FA3826-$FA3D5C

; timtst: T - MFP timers, Glue video timing, MCU video counter, bus
; timing, ROM wait states (Falcon TIMER.S timtst, "FROM TIMER.TT").
; in : -
; out: erflg0 ($4A6) bit0 T0, 1 T1, 2 T2, 3 T3, 4 T4, 5 T5/T6
; Fail: red palette + "Fail"; Pass printed only if initflg ($23C) = $EA.
; T0: each MFP timer at /200 with data 4 = 325.5 us must interrupt
; before timdel's 65496-iteration dbra loop ends, and the ISR (timerin
; $FA1582) must find its in-service bit set (MFP VR S bit = software
; EOI).  Keyboard/MIDI ACIA interrupt (IMRB bit 6) masked for the test.
timtst:
	lea.l	timmsg.l,a5			; FA3826
	bsr.w	dsptst				; FA382C  dsptst: title line
	bsr.w	wait				; FA3830  wait: let RS232 output finish before timers change
	movea.l	#mfp,a0				; FA3834
	clr.b	$18(a0)				; FA383A  TACR = 0: timer A stopped
	clr.b	$1a(a0)				; FA383E  TBCR = 0: timer B stopped
	clr.b	$1c(a0)				; FA3842  TCDCR = 0: timers C and D stopped
	bclr	#6,$14(a0)			; FA3846  IMRB bit 6: mask keyboard/MIDI ACIA interrupt
	move.b	#4,$1e(a0)			; FA384C  TADR = 4
	move.b	#4,$20(a0)			; FA3852  TBDR = 4
	move.b	#4,$22(a0)			; FA3858  TCDR = 4
	move.b	#4,$24(a0)			; FA385E  TDDR = 4 (4 x 200 / 2.4576 MHz = 325.5 us)
	movea.l	#timerin,a1			; FA3864  timerin: shared T0 timer ISR
	move.l	a1,mfpv_tmd.w			; FA386A  $110 timer D vector
	move.l	a1,mfpv_tmc.w			; FA386E  $114 timer C vector
	move.l	a1,mfpv_tmb.w			; FA3872  $120 timer B vector
	move.l	a1,mfpv_tma.w			; FA3876  $134 timer A vector
	move.b	keyboard.w,d0			; FA387A  read ACIA status: no pending IRQ
	move.b	keydata.w,d0			; FA387E  read ACIA data: empty the receive buffer
	clr.b	erflg0.w			; FA3882  erflg0 = 0
	moveq	#13,d0				; FA3886  channel 13 = timer A
	bsr.w	enabint				; FA3888  enabint: IERA/IMRA bit 5
	moveq	#24,d1				; FA388C  offset of TACR
	move.b	#7,$18(a0)			; FA388E  TACR = 7: delay mode /200, start
	bsr.w	timdel				; FA3894  timdel: wait for interrupt, stop timer
	moveq	#13,d0				; FA3898
	bsr.w	disint				; FA389A  disint: clear IMR/IER/IPR/ISR bit
	moveq	#8,d0				; FA389E  channel 8 = timer B
	bsr.w	enabint				; FA38A0
	moveq	#26,d1				; FA38A4  offset of TBCR
	move.b	#7,$1a(a0)			; FA38A6  TBCR = 7: delay mode /200, start
	bsr.w	timdel				; FA38AC
	moveq	#8,d0				; FA38B0
	bsr.w	disint				; FA38B2
	moveq	#5,d0				; FA38B6  channel 5 = timer C
	bsr.w	enabint				; FA38B8
	moveq	#28,d1				; FA38BC  offset of TCDCR
	move.b	#$70,$1c(a0)			; FA38BE  TCDCR = $70: timer C /200, D stopped
	bsr.w	timdel				; FA38C4
	moveq	#5,d0				; FA38C8
	bsr.w	disint				; FA38CA
	moveq	#4,d0				; FA38CE  channel 4 = timer D
	bsr.w	enabint				; FA38D0
	moveq	#28,d1				; FA38D4
	move.b	#7,$1c(a0)			; FA38D6  TCDCR = 7: timer D /200, C stopped
	bsr.w	timdel				; FA38DC
	moveq	#4,d0				; FA38E0
	bsr.w	disint				; FA38E2
	bsr.w	rsinit				; FA38E6  rsinit: reprogram timer D baud rate + USART
	tst.b	erflg0.w			; FA38EA  any T0 error?
	beq.s	sync				; FA38EE
	movea.l	#mfptim,a5			; FA38F0  'T0 MFP timer'
	bsr.w	dspmsg				; FA38F6

; sync: T1-T3 are repeated 10 times (index1 $28B).
; NOTE: the time-out flag timout ($20E) is only cleared by timerav
; ($FA155E), which is never installed; timer A's interrupt is disabled
; (disint 13 at $FA389A) so T1-T3 can never report an error on a TT.  A
; missing VBL, HBL or DE interrupt hangs here instead.
sync:
	move.b	#$a,index1.w			; FA38FA  index1 = 10 passes of T1-T3

; vtime: T1 vertical sync.  Timer A /200, data 175 = 14.24 ms
; (intended time-out, not effective).  IPL 2: VBL (level 4 autovector,
; $FA105A clears lcount $29E) must occur.  Then waits for a second VBL.
vtime:
	move.b	#7,d0				; FA3900  TACR value /200 (12288 Hz)
	move.b	#$af,d1				; FA3904  TADR 175 -> 14.24 ms
	bsr.w	setout				; FA3908  setout: start timer A, timout = 1
	move.b	#1,lcount.w			; FA390C  lcount = 1; VBL handler clears it
	move.w	#$2200,sr			; FA3912  IPL 2: VBL (level 4) allowed
vloop:
	tst.b	lcount.w			; FA3916  VBL seen?
	beq.s	vb1				; FA391A
	tst.b	timout.w			; FA391C  timout never clears on TT (no timer A int)
	bne.s	vloop				; FA3920
vserr:
	movea.l	#vsmsg,a5			; FA3922  'T1 Vertical Sync'
	bsr.w	dspmsg				; FA3928
	bset	#1,erflg0.w			; FA392C
	bra.w	vend				; FA3932
vb1:
	clr.b	mfptacr.w			; FA3936  stop timer A
	move.b	#$af,mfptadr.w			; FA393A  TADR = 175
	move.b	#7,mfptacr.w			; FA3940  restart timer A /200 (14.24 ms)
	move.b	#1,lcount.w			; FA3946  wait for the next VBL
	move.b	#1,timout.w			; FA394C
vb2:
	tst.b	lcount.w			; FA3952
	beq.s	hblnk				; FA3956
	tst.b	timout.w			; FA3958
	bne.s	vb2				; FA395C
	bra.s	vserr				; FA395E

; hblnk: T2 horizontal sync.  Timer B set to event count, data 1,
; vector horizbl ($FA1112); IMRA bit 0 set but IERA bit 0 is still off,
; so only the level-2 HBL autovector ($FA1060, clr.w intflg) can end the
; wait.  Intended time-out: timer A /4, data 15 = 24.4 us (not effective).
hblnk:
	move.b	#8,mfptbcr.w			; FA3960  TBCR = 8: event count mode (TBI = DE)
	move.b	#1,mfptbdr.w			; FA3966  TBDR = 1: every event
	move.l	#horizbl,mfpv_tmb.w		; FA396C  horizbl: dec intflg, disable at 0
	bset	#0,mfpimra.w			; FA3974  IMRA bit 0: unmask timer B (IERA still off)
	move.b	#1,d0				; FA397A  TACR value /4 (614400 Hz)
	move.b	#$f,d1				; FA397E  TADR 15 -> 24.4 us
	move.b	#1,intflg.w			; FA3982  intflg = 1; HBL autovector clears it
	bsr.w	setout				; FA3988
	move.w	#$2000,sr			; FA398C  IPL 0: HBL (level 2) allowed
hloop:
	tst.b	intflg.w			; FA3990
	beq.s	hb1				; FA3994
	tst.b	timout.w			; FA3996
	bne.s	hloop				; FA399A
	movea.l	#hsmsg,a5			; FA399C  'T2 Horizontal Sync'
	bset	#2,erflg0.w			; FA39A2
herr:
	bsr.w	dspmsg				; FA39A8
	bra.s	vend				; FA39AC
deerr:
	movea.l	#demsg,a5			; FA39AE  'T3 Display Enable'
	bset	#3,erflg0.w			; FA39B4
	bra.s	herr				; FA39BA

; hb1: T3 display enable.  IPL 4.  Timer B (event count on TBI =
; display enable, data 1) interrupt enabled (IERA bit 0): horizbl
; decrements intflg and disables itself.  Intended time-out timer A /200,
; data 13 = 1.058 ms (IERA bit 5 set but IMRA bit 5 clear: never fires).
hb1:
	move.w	#$2400,sr			; FA39BC  IPL 4: HBL off, MFP (level 6) only
	clr.b	mfptacr.w			; FA39C0  stop timer A
	move.b	#1,intflg.w			; FA39C4  intflg = 1: next DE interrupt clears it
	move.b	#1,timout.w			; FA39CA
	move.b	#$d,mfptadr.w			; FA39D0  TADR = 13 -> 1.058 ms
	move.b	#7,mfptacr.w			; FA39D6  TACR = 7: /200, start
	bset	#0,mfpiera.w			; FA39DC  IERA bit 0: enable timer B (DE) interrupt
	bset	#5,mfpiera.w			; FA39E2  IERA bit 5: timer A, but IMRA bit 5 is clear
hb2:
	tst.b	intflg.w			; FA39E8
	beq.s	vend				; FA39EC
	tst.b	timout.w			; FA39EE
	bne.s	hb2				; FA39F2
	bra.s	deerr				; FA39F4
vend:
	move.w	#$2400,sr			; FA39F6
	moveq	#8,d0				; FA39FA  disable timer B
	bsr.w	disint				; FA39FC
	moveq	#13,d0				; FA3A00  disable timer A
	bsr.w	disint				; FA3A02
	move.l	#timerin,mfpv_tmb.w		; FA3A06  restore timerin as timer B vector
	subi.b	#1,index1.w			; FA3A0E  index1 - 1
	bne.w	vtime				; FA3A14

; vctst: T4 video counter in the memory controller (Falcon vctst).
; For each screen base in vadtbl (entry<<8) while its bits 23-16 are
; below byte $205 (signed compare!): wait VBL, write v_bas_m/v_bas_h and
; clear v_bas_l, wait VBL, then count DE with timer B (data 2, vector
; vcntint, hcount += 2).  After each timer B interrupt read the counter
; $FF8205/$FF8207/$FF8209 and require
;   scrsta <= count <= scrsta + d5   (then scrsta += d5)
; d5 = 160 bytes (ST high: 2 x 80) or 320 (other: 2 x 160).  Stops when
; scrsta reaches start + $7BC0 (198 lines low/med, 396 lines high).
	lea.l	v_bas_h.w,a0			; FA3A18  $FF8201
	lea.l	v_bas_m.w,a1			; FA3A1C  $FF8203
	lea.l	vadcnth.w,a2			; FA3A20  $FF8205: counter high (+2 mid, +4 low)
	move.l	#vcntint,mfpv_tmb.w		; FA3A24  timer B vector: vcntint (hcount += 2)
	move.w	#$2200,sr			; FA3A2C  IPL 2: VBL and MFP allowed
	clr.l	d0				; FA3A30
	clr.l	d4				; FA3A32
	btst	#1,v_shf_mod.w			; FA3A34  shift mode bit 1 = ST high?
	beq.w	vctst1				; FA3A3A
	move.l	#$a0,d5				; FA3A3E  2 lines x 80 bytes
	bra.s	vert				; FA3A44
vctst1:
	move.l	#$140,d5			; FA3A46  2 lines x 160 bytes
vert:
	lea.l	vadtbl.l,a6			; FA3A4C
	clr.l	d1				; FA3A52
	move.w	(a6,d0.w),d1			; FA3A54  next base, address bits 23-8
	move.w	d1,d7				; FA3A58
	lsr.w	#8,d7				; FA3A5A
	cmp.b	topramhi.w,d7			; FA3A5C  bits 23-16 vs byte 1 of top of RAM
	bge.w	vcend				; FA3A60  signed: >= top (or >= $80 top) ends T4
	clr.l	scrend.w			; FA3A64  scrend
	clr.l	scrsta.w			; FA3A68  scrsta
	lsl.l	#8,d1				; FA3A6C
	move.l	d1,scrsta.w			; FA3A6E
	add.l	#$7bc0,d1			; FA3A72  + 32000 - 320: end of screen - 2 lines
	move.l	d1,scrend.w			; FA3A78
	move.l	scrsta.w,d1			; FA3A7C
	lsr.l	#8,d1				; FA3A80
	move.b	#1,lcount.w			; FA3A82  lcount = 1: wait for VBL
vert2:
	tst.b	lcount.w			; FA3A88
	bne.s	vert2				; FA3A8C
	move.b	d1,(a1)				; FA3A8E  v_bas_m
	lsr.w	#8,d1				; FA3A90
	move.b	d1,(a0)				; FA3A92  v_bas_h
	clr.b	$c(a0)				; FA3A94  $FF820D v_bas_l = 0
	move.b	#1,lcount.w			; FA3A98  wait VBL: new base loaded into the counter
vert3:
	tst.b	lcount.w			; FA3A9E
	bne.s	vert3				; FA3AA2
	clr.w	hcount.w			; FA3AA4  hcount = 0
	clr.l	d6				; FA3AA8
	move.b	#2,mfptbdr.w			; FA3AAA  TBDR = 2: interrupt every 2nd DE
	move.b	#8,mfptbcr.w			; FA3AB0  TBCR = 8: event count mode
	bset	#0,mfpimra.w			; FA3AB6  IMRA bit 0: unmask timer B
	bset	#0,mfpiera.w			; FA3ABC  IERA bit 0: enable timer B
	movea.l	#$40000,a6			; FA3AC2  unused (Falcon: 'WHAT's THIS FOR??')
dsplin:
	clr.l	d4				; FA3AC8
	cmp.w	hcount.w,d6			; FA3ACA  wait for the next timer B interrupt
	beq.s	dsplin				; FA3ACE
	move.b	(a2),d4				; FA3AD0  read $FF8205 counter high
	swap	d4				; FA3AD2
	movep.w	2(a2),d4			; FA3AD4  read $FF8207 mid, $FF8209 low
	move.w	hcount.w,d6			; FA3AD8
	cmp.l	scrsta.w,d4			; FA3ADC  count < start of window?
	blt.s	memcntl				; FA3AE0
	add.l	d5,scrsta.w			; FA3AE2  window += 2 lines
	cmp.l	scrsta.w,d4			; FA3AE6  count > end of window?
	bgt.s	memcnth				; FA3AEA
	move.l	scrsta.w,d1			; FA3AEC
	cmp.l	scrend.w,d1			; FA3AF0  end of screen?
	blt.s	dsplin				; FA3AF4
	add.w	#2,d0				; FA3AF6  next vadtbl entry
	bra.w	vert				; FA3AFA

; memcntl/memcnth: T4 failure.  Prints the counter read, scrsta
; and the other window limit as 8-digit hex.
memcntl:
	move.l	scrsta.w,d3			; FA3AFE
	add.l	d5,d3				; FA3B02
	bra.s	memcnte				; FA3B04
memcnth:
	move.l	scrsta.w,d3			; FA3B06
	sub.l	d5,scrsta.w			; FA3B0A
memcnte:
	lea.l	memcntm.l,a5			; FA3B0E  'T4 Video Counter in Memory Controller'
	bsr.w	dspmsg				; FA3B14
	bset	#4,erflg0.w			; FA3B18
	move.l	a0,-(sp)			; FA3B1E
	movea.l	d4,a0				; FA3B20
	bsr.w	dspadd				; FA3B22  dspadd: counter read
	bsr.w	dspspc				; FA3B26
	movea.l	scrsta.w,a0			; FA3B2A
	bsr.w	dspadd				; FA3B2E  dspadd: window limit
	bsr.w	dspspc				; FA3B32
	movea.l	d3,a0				; FA3B36
	bsr.w	dspadd				; FA3B38  dspadd: other window limit
	bsr.w	crlf				; FA3B3C

; vcend: restore screen base $010000, then T5/T6 bus timing:
; bus error vector -> $FA0444 (sets d7=-1, resumes at a6, clears the
; SSW rerun bits).  A bus error during the RAM-resident access = fail.
vcend:
	move.w	#$2400,sr			; FA3B40
	moveq	#8,d0				; FA3B44  disable timer B
	bsr.w	disint				; FA3B46
	move.b	#1,(a0)				; FA3B4A  v_bas_h = 1: screen back at $010000
	move.b	#0,(a1)				; FA3B4E  v_bas_m = 0
	movea.l	busvec.w,a4			; FA3B52  save bus error vector
	move.l	#be_tst,busvec.w		; FA3B56  bus error -> d7 = -1, resume at a6
	lea.l	bus1ms.l,a5			; FA3B5E
	lea.l	bustim1.l,a1			; FA3B64
	move.l	#$e,d0				; FA3B6A  copy 15 bytes
	bsr.w	bustst				; FA3B70  T5: PSG access from RAM
	lea.l	bus2ms.l,a5			; FA3B74
	lea.l	bustim2.l,a1			; FA3B7A
	move.l	#$1c,d0				; FA3B80  copy 29 bytes
	bsr.w	bustst				; FA3B86  T6: 1772 access from RAM
	move.l	a4,busvec.w			; FA3B8A  restore bus error vector

; TT only: ROM read time with wait states on, then off.
; Results of the first run (count, 4 checksums) saved at $2000-$2013.
; Bit 7 of the word at mconfig ($FFFF8000, i.e. bit 7 of $FF8001) is set
; to turn wait states off; it must read back as 1 ("MCU msb (7) never
; set" otherwise), the checksums must be equal ("checksums do not
; match") and the tick count must be strictly lower ("wait states never
; turned off").  On those two failures bit 7 is left SET.
	lea.l	wsonm.l,a5			; FA3B8E  'Wait states on '
	bsr.w	dspmsg				; FA3B94
	bsr.w	romtime				; FA3B98  time ROM read, wait states on
	lea.l	savbuf.w,a0			; FA3B9C
	clr.l	d0				; FA3BA0
	move.w	timout.w,d0			; FA3BA2  tick count
	movem.l	d0-d4,(a0)			; FA3BA6  $2000: count, $2004-$2013: 4 checksums
	move.w	mconfig.w,d0			; FA3BAA  read $FF8000 word (MCU)
	bset	#7,d0				; FA3BAE  bit 7 (= $FF8001 bit 7): wait states off
	move.w	d0,mconfig.w			; FA3BB2  write $FF8000 word
	lea.l	wsoffm.l,a5			; FA3BB6
	bsr.w	dspmsg				; FA3BBC
	move.w	mconfig.w,d0			; FA3BC0  read back
	btst	#7,d0				; FA3BC4  bit 7 must stick
	beq.s	mcufail				; FA3BC8
	bsr.w	romtime				; FA3BCA  time ROM read, wait states off
	lea.l	savbuf.w,a0			; FA3BCE
	cmp.l	4(a0),d1			; FA3BD2  checksums must be unchanged
	bne.w	cksfail				; FA3BD6
	cmp.l	8(a0),d2			; FA3BDA
	bne.w	cksfail				; FA3BDE
	cmp.l	$c(a0),d3			; FA3BE2
	bne.w	cksfail				; FA3BE6
	cmp.l	$10(a0),d4			; FA3BEA
	bne.w	cksfail				; FA3BEE
	clr.l	d0				; FA3BF2
	move.w	timout.w,d0			; FA3BF4
	cmp.l	(a0),d0				; FA3BF8  new count must be < old count
	bge.w	wsfail				; FA3BFA
	move.w	mconfig.w,d0			; FA3BFE  restore wait states: clear bit 7
	bclr	#7,d0				; FA3C02
	move.w	d0,mconfig.w			; FA3C06
	tst.b	erflg0.w			; FA3C0A
	bne.s	timen1				; FA3C0E
	cmpi.b	#$ea,initflg.w			; FA3C10  initflg: print Pass only if $EA
	bne.w	timen3				; FA3C16
	movea.l	#pasmsg,a5			; FA3C1A
	bra.s	timen2				; FA3C20
cksfail:
	lea.l	romcksm.l,a5			; FA3C22  'checksums do not match' (bit 7 left set)
	bsr.w	dspmsg				; FA3C28
	bra.s	timen1				; FA3C2C
wsfail:
	lea.l	wsnotoffm.l,a5			; FA3C2E  'wait states never turned off' (bit 7 set)
	bsr.w	dspmsg				; FA3C34
	bra.s	timen1				; FA3C38
mcufail:
	lea.l	mcubitm.l,a5			; FA3C3A  'MCU msb (7) never set'
	bsr.w	dspmsg				; FA3C40
timen1:
	lea.l	falmsg.l,a5			; FA3C44
	move.w	#$500,palette.w			; FA3C4A  red background
timen2:
	bsr.w	dsppf				; FA3C50  dsppf: Pass/Fail
timen3:
	moveq	#13,d0				; FA3C54
	bsr.w	disint				; FA3C56  disable timer A
	bset	#6,mfpimrb.w			; FA3C5A  IMRB bit 6: unmask ACIA interrupt again
	rts					; FA3C60

; bustst: copy d0+1 bytes from (a1) to $4000 and execute them there
; (code runs from ST RAM).  The routine must return without a bus error
; (d7 stays 0); else print (a5) and set erflg0 bit 5.
; in : a1 = routine, d0 = length-1, a5 = message; busvec = $FA0444
bustst:
	movea.l	#$4000,a0			; FA3C62
	bsr.w	lbmove				; FA3C68  lbmove: copy d0+1 bytes
	movea.l	#busret,a6			; FA3C6C  bus error handler resumes here
	clr.l	d7				; FA3C72  d7 = 0: no bus error yet
	movea.l	#$4000,a0			; FA3C74
	jsr	(a0)				; FA3C7A  execute the copy at $4000
busret:
	tst.w	d7				; FA3C7C
	beq.w	buspas				; FA3C7E
	bsr.w	dspmsg				; FA3C82
	bset	#5,erflg0.w			; FA3C86  erflg0 bit 5
buspas:
	rts					; FA3C8C

; bustim1: T5 - select PSG register 0 and write 0 (byte writes to
; $FF8800 and $FF8802).  Executed from RAM at $4000.
bustim1:
	move.b	#0,psgsel.w			; FA3C8E  PSG: select register 0
	move.b	#0,psgwr.w			; FA3C94  PSG: write 0
	rts					; FA3C9A

; bustim2: T6 - write $80 to the DMA mode register (select 1772
; status register), wait 33 dbra, read $FF8604 (word), wait 33 dbra.
; Executed from RAM at $4000.
bustim2:
	move.w	#$80,dmactl.w			; FA3C9C  DMA mode: select 1772 status register
	move.w	#$20,d6				; FA3CA2
bustm3:
	dbra	d6,bustm3			; FA3CA6  settle: 33 dbra
	move.w	dskctl.w,d0			; FA3CAA  read 1772 status ($FF8604)
	move.w	#$20,d6				; FA3CAE
bustm4:
	dbra	d6,bustm4			; FA3CB2
	rts					; FA3CB6

; vcntint: timer B (DE event count) interrupt for T4: hcount += 2,
; clear ISRA bit 0 (software end-of-interrupt).
vcntint:
	addi.w	#2,hcount.w			; FA3CB8  hcount += 2
	bclr	#0,mfpisra.w			; FA3CBE  clear timer B in-service bit
	rte					; FA3CC4

; timdel: wait for a T0 timer interrupt, then stop that timer.
; in : a0 = mfp, d1 = control register offset (24/26/28)
; d2 = -41: dbra uses the low word $FFD7, so 65496 iterations.  timflg
; ($28A) = 3; timerin clears bit 0 on any entry and bit 1 if the expected
; ISR bit was set.  timflg <> 0 after the loop -> erflg0 bit 0.
timdel:
	moveq	#-41,d2				; FA3CC6  low word $FFD7: 65496 iterations
	move.b	#3,timflg.w			; FA3CC8  timflg: bit0 = any int, bit1 = right ISR bit
wtimer:
	dbra	d2,wtimer			; FA3CCE
	tst.b	timflg.w			; FA3CD2  both bits must be cleared by timerin
	beq.s	nxtimer				; FA3CD6
	bset	#0,erflg0.w			; FA3CD8  erflg0 bit 0: timer error
nxtimer:
	clr.b	(a0,d1.w)			; FA3CDE  stop the timer
	rts					; FA3CE2

; romtime: TT only - time a byte-wise sum of the 512 KB TOS ROM.
; Timer A: delay mode /100 (6), data 1 -> 24576 Hz, one tick = 40.69 us;
; vector 13 = $FA1576 (addq.w #1,$20E).  $20E.w = $FFFF, then wait for
; the first tick (byte $20E becomes 0) so counting starts on a tick edge.
; sum: SFA2292 over $E00000, $20000 longs (4 word sums d1-d4); then stop
; timer A.  Prints the ROM header, the 4 sums and the tick count ($20E.w,
; 16-bit, wraps after 2.67 s).
; out: d1-d4 = checksums, $20E.w = ticks
romtime:
	lea.l	csmsg.l,a5			; FA3CE4  ROM header line (u601-u604)
	bsr.w	dspmsg				; FA3CEA
	lea.l	romcs.l,a5			; FA3CEE  'Calculated ROM checksums'
	bsr.w	dspmsg				; FA3CF4
	move.b	#1,mfptadr.w			; FA3CF8  TADR = 1
	move.w	#$d,d0				; FA3CFE  channel 13 = timer A
	movea.l	#timerac,a2			; FA3D02  ISR: addq.w #1,$20E
	bsr.w	initint				; FA3D08  initint: install vector, enable
	movea.l	#$e00000,a0			; FA3D0C  TOS ROM
	move.l	#$20000,d5			; FA3D12  $20000 x 4 bytes = 512 KB
	move.w	#$ffff,timout.w			; FA3D18  first tick wraps $FFFF to 0
	move.b	#6,mfptacr.w			; FA3D1E  TACR = 6: /100, 24576 Hz (40.69 us/tick)
romtsync:
	tst.b	timout.w			; FA3D24  sync to the first tick
	bne.s	romtsync			; FA3D28
	bsr.w	chksum				; FA3D2A  sum ROM bytes into d1-d4
	move.b	#0,mfptacr.w			; FA3D2E  stop timer A
	movem.l	d1-d4,-(sp)			; FA3D34
	bsr.w	d_dsp				; FA3D38  print the 4 checksums
	lea.l	romtimm.l,a5			; FA3D3C  'Read time for ROM  =  '
	bsr.w	dspmsg				; FA3D42
	move.w	timout.w,d1			; FA3D46  ticks of 40.69 us
	bsr.w	dspwrd				; FA3D4A  dspwrd: 4 hex digits
	movem.l	(sp)+,d1-d4			; FA3D4E
	bsr.w	crlf				; FA3D52
	bsr.w	crlf				; FA3D56
	rts					; FA3D5A

	.data			; $FACD34-$FACEA2
mcubitm:
	dc.b	'MCU msb (7) never set',$d,$a,0	; FACD34
wsnotoffm:
	dc.b	'wait states never turned off',$d,$a,0 ; FACD4C
romcksm:
	dc.b	'checksums do not match',$d,$a,0 ; FACD6B
timmsg:
	dc.b	'Testing MFP, Glue timing, Video',$d,$a,0 ; FACD84
wsonm:
	dc.b	$d,$a,'Wait states on ',0	; FACDA6
wsoffm:
	dc.b	'Wait states off   ',0		; FACDB8
romtimm:
	dc.b	'Read time for ROM  =  ',0	; FACDCB
mfptim:
	dc.b	$d,$a,'T0 MFP timer',$d,$a,0	; FACDE2
vsmsg:
	dc.b	$d,$a,'T1 Vertical Sync',$d,$a,0 ; FACDF3
hsmsg:
	dc.b	$d,$a,'T2 Horizontal Sync',$d,$a,0 ; FACE08
demsg:
	dc.b	$d,$a,'T3 Display Enable',$d,$a,0 ; FACE1F
memcntm:
	dc.b	$d,$a,'T4 Video Counter in Memory Controller ',$d,$a,0 ; FACE35
bus1ms:
	dc.b	'T5 PSG Bus Test ',9,0		; FACE60
bus2ms:
	dc.b	'T6 1772 Bus Test',9,0		; FACE72
vadtbl:
	dc.b	0,' ',0,'@',0,$80,1,0,2,0,3,0	; FACE84
	dc.b	4,0,5,0,6,0,7,0,8,0,$10,0
	dc.b	' ',0,'0',0,'@',0

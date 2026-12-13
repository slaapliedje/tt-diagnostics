;----------------------------------------------------------------------------
; rtc.s : L: real-time clock test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; L: real-time clock (MC146818A) test.  Menu 'L' ($FAB156).  Falcon
; equivalent: RTC.S rtctst, savrtc, disturb, rtcbck, combin, settime,
; setalr, chktime, itime1s, wait1s, resrtc, timer_a, dsp_er1.
; Registers: address $FF8961 (rtcadd), data $FF8963 (rtcdat), byte
; accesses, absolute long.
; 1. savrtc: save time registers 0,2,4,6,7,8,9 and NVRAM 14-63.
;    initmfp2: MFP #2 cleared, VR = $58 (vectors $140-$17F, software EOI).
;    Reg B = $82 (SET, 24 h), reg A = $6F (divider reset, rate 500 ms).
; 2. NVRAM 14-63: per cell, write 0/$FF with all other cells 0 and $FF
;    (disturb), then walking 1 with a neighbour = $FF (combin).  Error ->
;    'RTC RAM error' (bit 0).  Stops at the first bad cell.
; 3. Time/date roll-over: timer A at 192 Hz (2.4576 MHz/64/200), one
;    wait1s = 193 ticks = 1.005 s.  Set 23:59:59 day 7 31.12.(19)99, wait,
;    set it again, wait, expect 00:00:00 day 1 01.01.00; set 23:59:59
;    day 1 09.02.89, wait, expect 00:00:00 day 2 10.02.89.  Error ->
;    'RTC time/date error' (bit 1).
; 4. Interrupts: alarm 00:00:01; for reg B enables $40 (PIE), $20 (AIE),
;    $10 (UIE): set 00:00:00, enable, wait 1.005 s; the RTC interrupt
;    (MFP #2 GPIP6, channel 14, vector $178) must have set intflg.  Error
;    -> 'RTC alarm error' (bit 2).
; 5. resrtc (time + NVRAM restored; regs A/B are not), timer A and MFP #2
;    channel 14 disabled, Pass or error list.

	.include	"hdr.s"

	.globl	rtctst
	.extern	crlf,disint,disint2,dspbyt,dspmsg,dsppf
	.extern	dspspc,dsptst,enabint,enabint2,falmsg,initmfp2
	.extern	pasmsg

	.text			; $FA4314-$FA46AA

; rtctst: L - MC146818A RTC test (Falcon RTC.S rtctst, plus the
; alarm/interrupt test that the Falcon axed).
; out: erflg0 bit0 RAM, bit1 time/date, bit2 interrupt ("alarm")
; IPL is not changed here (the Falcon sets $2400); timer A and the RTC
; interrupt need IPL < 6 from the caller.
rtctst:
	clr.b	erflg0.w			; FA4314  erflg0 = 0
	movea.l	#rtcmsg,a5			; FA4318
	bsr.w	dsptst				; FA431E  dsptst: 'Testing RTC'
	bsr.w	savrtc				; FA4322  save time and NVRAM
	bsr.w	initmfp2			; FA4326  initmfp2: clear MFP #2, VR = $58
	lea.l	rtcadd.l,a0			; FA432A  $FF8961 address, $FF8963 data
	move.b	#$b,(a0)			; FA4330  select register B
	move.b	#$82,2(a0)			; FA4334  $82: SET (updates stopped), 24 h
	move.b	#$a,(a0)			; FA433A  select register A
	move.b	#$6f,2(a0)			; FA433E  $6F: divider reset, rate 500 ms
	move.b	#$e,target.w			; FA4344  target = first NVRAM cell 14
rtcram:
	move.b	#0,filchr.w			; FA434A  filchr = 0
	bsr.w	disturb				; FA4350
	bne.s	frtcram				; FA4354
	move.b	#$ff,filchr.w			; FA4356  filchr = $FF
	bsr.w	disturb				; FA435C
	bne.s	frtcram				; FA4360
	bsr.w	combin				; FA4362  walking 1
	bne.s	frtcram				; FA4366
	addi.b	#1,target.w			; FA4368
	cmpi.b	#$40,target.w			; FA436E  cells 14-63
	bne.s	rtcram				; FA4374
	bra.s	timdat				; FA4376
frtcram:
	bset	#0,erflg0.w			; FA4378  erflg0 bit 0: RAM error

; timdat: time/date roll-over.  settime releases the divider, the
; first update comes 500 ms later; wait1s returns after 0..1.005 s the
; first time (tim_al not cleared), so time0 is set twice: the second
; wait is a full 193 ticks = 1.005 s.  The RTC must have advanced exactly
; one second by then: exactly one update between the last register
; write and the check 1.005 s later (MC146818: at 500 ms).
timdat:
	bsr.w	itime1s				; FA437E  timer A 192 Hz
	lea.l	time0.l,a1			; FA4382
	bsr.w	settime				; FA4388  settime 23:59:59 day 7 31.12.99
	bsr.w	wait1s				; FA438C  wait1s: synchronise to timer tick
	lea.l	time0.l,a1			; FA4390
	bsr.w	settime				; FA4396  set again
	bsr.w	wait1s				; FA439A  wait1s: full 1.005 s
	lea.l	time1.l,a1			; FA439E
	bsr.w	chktime				; FA43A4  expect 00:00:00 day 1 01.01.00
	bne.s	rtctimf				; FA43A8
	lea.l	time2.l,a1			; FA43AA
	bsr.w	settime				; FA43B0  settime 23:59:59 day 1 09.02.89
	bsr.w	wait1s				; FA43B4  wait 1.005 s
	lea.l	time3.l,a1			; FA43B8
	bsr.w	chktime				; FA43BE  expect 00:00:00 day 2 10.02.89
	beq.s	rtctst4				; FA43C2
rtctimf:
	bset	#1,erflg0.w			; FA43C4  erflg0 bit 1: time/date error

; rtctst4: interrupt test (Falcon rtcint_tst, commented out there).
; Alarm = 00:00:01 (setalr).  Vector $178 (MFP #2 channel 14, GPIP6 =
; RTC IRQ, falling edge since AER = 0) = rtcint; enabint2 14.
; For B = $42, $22, $12 (PIE, AIE, UIE; 24 h): intflg = 0, settime
; time3 (00:00:00), write B, wait1s (1.005 s), intflg must be 1.
; NOTE: rtcint reads register B, not C, so PF/AF/UF are never cleared;
; each new edge comes from changing the enable bits (settime writes B =
; $82).  The IRQ pin must follow IRQF = PF.PIE | AF.AIE | UF.UIE.
rtctst4:
	lea.l	time4.l,a1			; FA43CA
	bsr.w	setalr				; FA43D0  alarm 00:00:01
	move.l	#rtcint,mfp2v_rtc.w		; FA43D4  $178: MFP #2 channel 14 (RTC IRQ)
	moveq	#14,d0				; FA43DC
	bsr.w	enabint2			; FA43DE  enabint2: MFP #2 IERA/IMRA bit 6
	move.b	#$40,rtcbint.w			; FA43E2  first enable bit: PIE
rtints:
	clr.b	intflg.w			; FA43E8  intflg = 0
	lea.l	time3.l,a1			; FA43EC
	bsr.w	settime				; FA43F2  settime 00:00:00 10.02.89
	move.b	#$b,(a0)			; FA43F6  select register B
	move.b	rtcbint.w,d0			; FA43FA
	ori.b	#2,d0				; FA43FE  + 24 h mode
	move.b	d0,2(a0)			; FA4402  enable one interrupt source
	bsr.w	wait1s				; FA4406  wait 1.005 s
	cmpi.b	#0,intflg.w			; FA440A  rtcint must have run
	bne.s	nxtrti				; FA4410
	bset	#2,erflg0.w			; FA4412  erflg0 bit 2: 'alarm' error
nxtrti:
	lsr.w	rtcbint.w			; FA4418  next: AIE ($20), UIE ($10) (word shift)
	cmpi.b	#8,rtcbint.w			; FA441C
	bne.s	rtints				; FA4422
	bsr.w	resrtc				; FA4424  restore time and NVRAM
	moveq	#13,d0				; FA4428
	bsr.w	disint				; FA442A  disint: timer A
	moveq	#14,d0				; FA442E
	bsr.w	disint2				; FA4430  disint2: MFP #2 channel 14
	lea.l	rtcerr.l,a0			; FA4434
	move.b	erflg0.w,d0			; FA443A
	beq.s	rtcdone				; FA443E
	bsr.w	dsp_er1				; FA4440  print errors, Fail
	bra.s	rtcdone1			; FA4444
rtcdone:
	movea.l	#pasmsg,a5			; FA4446
	bsr.w	dsppf				; FA444C
rtcdone1:
	rts					; FA4450

; disturb: target cell := filchr; background 0 then $FF (rtcbck).
; in : target ($6AF), filchr ($6AE); a0 = rtcadd
; out: ne if the target cell changed
disturb:
	move.b	target.w,(a0)			; FA4452  select target cell
	move.b	filchr.w,2(a0)			; FA4456  write filchr
	move.b	#0,bckgnd.w			; FA445C  background 0
	bsr.w	rtcbck				; FA4462
	bne.s	distx				; FA4466
	move.b	#$ff,bckgnd.w			; FA4468  background $FF
	bsr.w	rtcbck				; FA446E
distx:
	rts					; FA4472

; rtcbck: write bckgnd ($6B6) to cells 14-63 except target, then
; read target back and compare with filchr.
rtcbck:
	move.b	#$e,d1				; FA4474
dist2:
	cmp.b	target.w,d1			; FA4478
	beq.s	dist1				; FA447C
	move.b	d1,(a0)				; FA447E  select background cell
	move.b	bckgnd.w,2(a0)			; FA4480  write background
dist1:
	addq.w	#1,d1				; FA4486
	cmpi.b	#$40,d1				; FA4488
	bne.s	dist2				; FA448C
	move.b	target.w,(a0)			; FA448E  select target
	move.b	2(a0),d0			; FA4492  read target
	cmp.b	filchr.w,d0			; FA4496
	rts					; FA449A

; combin: walking 1 ($01..$80) in target; after each write cell 14
; (or 15 when target = 14) := $FF; target must read back unchanged.
combin:
	moveq	#1,d1				; FA449C
comb0:
	move.b	target.w,(a0)			; FA449E
	move.b	d1,2(a0)			; FA44A2  write walking-1 value
	move.b	#$e,d0				; FA44A6
	cmpi.b	#$e,target.w			; FA44AA
	bne.s	comb1				; FA44B0
	addq.w	#1,d0				; FA44B2
comb1:
	move.b	d0,(a0)				; FA44B4  select neighbour cell
	move.b	#$ff,2(a0)			; FA44B6  neighbour = $FF
	move.b	target.w,(a0)			; FA44BC
	move.b	2(a0),d0			; FA44C0  read target back
	cmp.b	d0,d1				; FA44C4
	bne.s	combx				; FA44C6
	lsl.w	#1,d1				; FA44C8
	bcc.s	comb0				; FA44CA
combx:
	rts					; FA44CC

; settime: set clock from 7 bytes at (a1) into regs rtcreg[]
; (sec, min, hour, day of week, date, month, year; BCD).
; B = $82 (SET), A = $6F (divider reset), write, B = $82, A = $2F
; (32.768 kHz time base, 500 ms rate), B = $02 (run, 24 h, BCD).
settime:
	lea.l	rtcadd.l,a0			; FA44CE
	lea.l	rtcreg.l,a2			; FA44D4
	moveq	#6,d7				; FA44DA
	move.b	#$b,(a0)			; FA44DC  select register B
	move.b	#$82,2(a0)			; FA44E0  $82: SET, 24 h
	move.b	#$a,(a0)			; FA44E6  select register A
	move.b	#$6f,2(a0)			; FA44EA  $6F: divider reset
stime:
	move.b	(a1)+,d1			; FA44F0
	move.b	(a2)+,(a0)			; FA44F2  select time register
	move.b	d1,2(a0)			; FA44F4  write BCD value
	dbra	d7,stime			; FA44F8
	move.b	#$b,(a0)			; FA44FC  register B
	move.b	#$82,2(a0)			; FA4500  $82: BCD, 24 h, still stopped
	move.b	#$a,(a0)			; FA4506  register A
	move.b	#$2f,2(a0)			; FA450A  $2F: 32.768 kHz base, rate 500 ms
	move.b	#$b,(a0)			; FA4510  register B
	move.b	#2,2(a0)			; FA4514  $02: run (first update after 500 ms)
	rts					; FA451A

; setalr: alarm regs 1, 3, 5 from (a1) (B = $82, A = $6F first;
; the clock is left stopped until the next settime).
setalr:
	lea.l	rtcadd.l,a0			; FA451C
	lea.l	rtcalr.l,a2			; FA4522
	moveq	#2,d7				; FA4528
	move.b	#$b,(a0)			; FA452A  register B
	move.b	#$82,2(a0)			; FA452E  $82: SET
	move.b	#$a,(a0)			; FA4534  register A
	move.b	#$6f,2(a0)			; FA4538  $6F: divider reset
salrm:
	move.b	(a1)+,d1			; FA453E
	move.b	(a2)+,(a0)			; FA4540  select alarm register 1/3/5
	move.b	d1,2(a0)			; FA4542  write alarm value
	dbra	d7,salrm			; FA4546
	rts					; FA454A

; chktime: wait while UIP (A bit 7) is set, at most 65536 reads,
; then compare the 7 time registers with (a1).  Mismatch: print the 7
; values read (hex) and return ne.
chktime:
	lea.l	rtcadd.l,a0			; FA454C
	moveq	#-1,d7				; FA4552  at most 65536 polls
chkuip:
	move.b	#$a,(a0)			; FA4554  register A
	move.b	2(a0),d0			; FA4558
	btst	#7,d0				; FA455C  UIP: update in progress?
	beq.s	rdtime				; FA4560
	dbra	d7,chkuip			; FA4562
rdtime:
	lea.l	rtcreg.l,a2			; FA4566
	moveq	#6,d7				; FA456C
ctime:
	move.b	(a2)+,(a0)			; FA456E  select time register
	move.b	2(a0),d1			; FA4570  read
	cmp.b	(a1)+,d1			; FA4574
	bne.s	ctdsp				; FA4576
	dbra	d7,ctime			; FA4578
	bra.s	ctimx				; FA457C
ctdsp:
	lea.l	rtcreg.l,a2			; FA457E
	moveq	#6,d7				; FA4584
dsptim:
	move.b	(a2)+,(a0)			; FA4586
	move.b	2(a0),d1			; FA4588
	bsr.w	dspbyt				; FA458C  dspbyt
	bsr.w	dspspc				; FA4590
	dbra	d7,dsptim			; FA4594
	bsr.w	crlf				; FA4598
	cmp.b	#4,d7				; FA459C  ne: error for caller
ctimx:
	rts					; FA45A0

; itime1s: timer A = 2457600 / 64 / 200 = 192 Hz, vector $134 =
; timer_a, enabint 13, SCU VME mask bit 6 (MFP interrupt level 6) on.
itime1s:
	move.l	#timer_a,mfpv_tma.w		; FA45A2  $134 timer A vector
	lea.l	mfp.w,a0			; FA45AA
	move.b	#$c8,$1e(a0)			; FA45AE  TADR = 200
	move.b	#5,$18(a0)			; FA45B4  TACR = 5: /64 -> 192 Hz
	moveq	#13,d0				; FA45BA
	bsr.w	enabint				; FA45BC  enabint: IERA/IMRA bit 5
	bset	#6,svmeim.l			; FA45C0  $FF8E0D bit 6: allow MFP interrupts (IRQ6)
	rts					; FA45C8

; wait1s: clear tim_ah and wait until timer_a increments it.  Does
; not clear tim_al (the Falcon does), so the first call returns after
; 0..193 ticks.
wait1s:
	clr.b	tim_ah.w			; FA45CA  tim_ah = 0 (tim_al not cleared)
wt1s:
	cmpi.b	#0,tim_ah.w			; FA45CE
	beq.s	wt1s				; FA45D4
	rts					; FA45D6

; savrtc: save regs 0,2,4,6,7,8,9 and NVRAM 14-63 to rtcbuf
; ($6B9, 57 bytes).
savrtc:
	lea.l	rtcreg.l,a1			; FA45D8
	lea.l	rtcadd.l,a0			; FA45DE
	lea.l	rtcbuf.w,a2			; FA45E4
	move.w	#6,d7				; FA45E8
svrtc:
	move.b	(a1)+,(a0)			; FA45EC  select register
	move.b	2(a0),(a2)+			; FA45EE  save
	dbra	d7,svrtc			; FA45F2
	moveq	#14,d0				; FA45F6
svrtc1:
	move.b	d0,(a0)				; FA45F8  select NVRAM cell
	move.b	2(a0),(a2)+			; FA45FA  save
	addq.w	#1,d0				; FA45FE
	cmp.b	#$40,d0				; FA4600
	bne.s	svrtc1				; FA4604
	rts					; FA4606

; resrtc: write rtcbuf back (time and NVRAM; not regs A/B).
resrtc:
	lea.l	rtcreg.l,a1			; FA4608
	lea.l	rtcadd.l,a0			; FA460E
	lea.l	rtcbuf.w,a2			; FA4614
	move.w	#6,d7				; FA4618
rsrtc:
	move.b	(a1)+,(a0)			; FA461C  select register
	move.b	(a2)+,2(a0)			; FA461E  restore
	dbra	d7,rsrtc			; FA4622
	moveq	#14,d0				; FA4626
rsrtc1:
	move.b	d0,(a0)				; FA4628  select NVRAM cell
	move.b	(a2)+,2(a0)			; FA462A  restore
	addq.w	#1,d0				; FA462E
	cmp.b	#$40,d0				; FA4630
	bne.s	rsrtc1				; FA4634
	rts					; FA4636

; rtcint: RTC interrupt (MFP #2 channel 14, vector $178).
; intflg = 1, read register B (sic: register C would clear the flags),
; clear ISRA bit 6 of MFP #2 (software end-of-interrupt).
rtcint:
	move.l	d0,-(sp)			; FA4638
	move.b	#1,intflg.w			; FA463A  intflg = 1
	move.b	#$b,rtcadd.l			; FA4640  select register B (not C!)
	move.b	rtcdat.l,d0			; FA4648  read: does not clear the RTC flags
	bclr	#6,mfp2isra.w			; FA464E  MFP #2 ISRA bit 6: end of interrupt
	move.l	(sp)+,d0			; FA4654
	rte					; FA4656

; timer_a: 192 Hz tick.  tim_al counts to 193 then tim_ah += 1
; (193 / 192 Hz = 1.0052 s).
timer_a:
	addi.b	#1,tim_al.w			; FA4658  tim_al + 1
	cmpi.b	#$c1,tim_al.w			; FA465E  193 ticks = 1.0052 s
	bne.s	timer_ax			; FA4664
	clr.b	tim_al.w			; FA4666
	addi.b	#1,tim_ah.w			; FA466A  tim_ah + 1
timer_ax:
	bclr	#5,mfpisra.w			; FA4670  end of timer A interrupt
	rte					; FA4676

; dsp_er1: print rtcerr[n] for each set bit n of d0 (loops 4 bits,
; the table has 3 entries), then red palette and 'Fail'.
dsp_er1:
	moveq	#0,d1				; FA4678
	moveq	#0,d2				; FA467A
rtcer1:
	btst	d1,d0				; FA467C
	bne.s	rtcer3				; FA467E
rtcer2:
	addq.w	#4,d2				; FA4680
	addq.w	#1,d1				; FA4682
	cmp.b	#4,d1				; FA4684
	bne.s	rtcer1				; FA4688
	move.w	#$500,palette.w			; FA468A  red background
	movea.l	#falmsg,a5			; FA4690
	bsr.w	dsppf				; FA4696
	rts					; FA469A
rtcer3:
	movea.l	(a0,d2.w),a5			; FA469C
	move.l	a0,-(sp)			; FA46A0
	bsr.w	dspmsg				; FA46A2
	movea.l	(sp)+,a0			; FA46A6
	bra.s	rtcer2				; FA46A8

	.data			; $FAD0C6-$FAD14A
rtcreg:
	dc.b	0,2,4,6,7,8,9			; FAD0C6
rtcalr:
	dc.b	1,3,5,2,$10,2,$89		; FAD0CD
time0:
	dc.b	'YY#',7,'1',$12,$99		; FAD0D4
time1:
	dc.b	0,0,0,1,1,1,0			; FAD0DB
time2:
	dc.b	'YY#',1,9,2,$89			; FAD0E2
time3:
	dc.b	0,0,0,2,$10,2,$89		; FAD0E9
time4:
	dc.b	1,0,0,2,$10,2,$89,0		; FAD0F0
rtcerr:
	dc.l	rtcrmfm				; FAD0F8
	dc.l	rtctimm
	dc.l	rtcalrm
rtcrmfm:
	dc.b	'RTC RAM error',$d,$a,0		; FAD104
rtctimm:
	dc.b	'RTC time/date error',$d,$a,0	; FAD114
rtcalrm:
	dc.b	'RTC alarm error',$d,$a,0	; FAD12A
rtcmsg:
	dc.b	'Testing RTC',$d,$a,0		; FAD13C

;----------------------------------------------------------------------------
; scc.s : J: SCC (Z85C30) serial/LAN test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; J: SCC test.  Falcon equivalent: SCC.S (same routines and messages; the
; TT version still runs the parts the Falcon comments out).
; Order: reset SCC; set up the TT-MFP USART ("D port", 19200 baud);
; init both channels at 9600 baud (PCLK, TC 24); internal loopback A,
; B; D port loopback; break-detect loopback-plug check on A and B; LAN
; loopback and LAN DTR->DCD (PSG port A bit 7 = 0 selects LAN); async
; external loopback A, B; modem lines A, B; interrupt-driven 512-byte
; loop A, B (vectors $60-$6E, SCU svmeim bit 5); SCC DMA pointer
; register read/write; SCC DMA output and DMA input over port A.
; Pass needs loopback plugs on SCC A (Serial 2), SCC B (Modem 2), the
; LAN port and the TT-MFP serial port.  Error flags erflg0-erflg11
; ($4A6-$4B1) are ORed for PASS/FAIL.  See docs/modules/scc.md.

	.include	"hdr.s"

	.globl	nolan,scctst,yeslan
	.extern	crlf,dspmsg,dsppf,dsptst,falmsg,pasmsg
	.extern	wait

	.text			; $FA72D6-$FA7DAC

; scctst: J - SCC test (menu entry; also in auto sequence 'ROLTFIVMDPSJ')
; Falcon SCC.S scctst, with the TT-only D port and DMA parts added.
; out: PASS / "Fail at cycle:" (red) if any of erflg0-erflg11 is set.
; NOTE: a failing DMA pointer register test (sccdmat) prints a message
; but sets no flag, so it cannot make the test fail.
scctst:
	movea.l	#sccmsg,a5			; FA72D6  "Testing SCC"
	bsr.w	dsptst				; FA72DC
	bsr.w	nolan				; FA72E0  SCC A -> RS-232 port
	lea.l	sccbase.l,a0			; FA72E4  port A control
	bsr.w	sccreset			; FA72EA  full SCC reset
	lea.l	erflg0.w,a0			; FA72EE  erflg0..rxstat ($4A6-$4B2)
	moveq	#12,d7				; FA72F2
clrflg:
	clr.b	(a0)+				; FA72F4
	dbra	d7,clrflg			; FA72F6

; Set up the TT-MFP USART for the D port test: timers C and D /4,
; data 2 (2.4576 MHz/4/2/16 = 19200 baud), UCR $88 (/16, 8 data, 1
; stop, no parity), receiver and transmitter on, dummy read of UDR.
	lea.l	mfp2.w,a0			; FA72FA
	move.b	#$11,$1c(a0)			; FA72FE  TT-MFP TCDCR: timers C and D /4
	move.b	#2,$22(a0)			; FA7304  TT-MFP TCDR = 2
	move.b	#2,$24(a0)			; FA730A  TT-MFP TDDR = 2
	move.b	#$88,$28(a0)			; FA7310  TT-MFP UCR: /16, 8 bit, 1 stop, no parity
	move.b	#1,$2a(a0)			; FA7316  TT-MFP RSR: receiver enable
	move.b	#1,$2c(a0)			; FA731C  TT-MFP TSR: transmitter enable
	move.b	$2e(a0),d0			; FA7322  TT-MFP UDR: dummy read
	bsr.w	wait				; FA7326  short delay

; Init both SCC channels (9600 baud), then internal loopback tests:
; WR14=$13 (local loopback, BRG from PCLK, BRG on), 256 bytes polled.
	lea.l	sccbase.l,a0			; FA732A
	bsr.w	sccinit				; FA7330  init channel A
	lea.l	sccbctl.l,a0			; FA7334
	bsr.w	sccinit				; FA733A  init channel B
	lea.l	sccbase.l,a0			; FA733E
	move.b	#$e,(a0)			; FA7344  WR14
	move.b	#$13,(a0)			; FA7348  = $13 local loopback, PCLK, BRG on
	bsr.w	sccasn				; FA734C
	move.b	#$e,(a0)			; FA7350  WR14
	move.b	#3,(a0)				; FA7354  = $03 loopback off
	move.b	d6,erflg0.w			; FA7358  erflg0: A internal loopback
	beq.s	scb				; FA735C
	lea.l	scalper.l,a5			; FA735E
	bsr.w	dspmsg				; FA7364  "SCC A internal loopback: "
	move.b	erflg0.w,d0			; FA7368
	lea.l	sccerr.l,a0			; FA736C
	bsr.w	dsp_er				; FA7372
scb:
	lea.l	sccbctl.l,a0			; FA7376
	move.b	#$e,(a0)			; FA737C
	move.b	#$13,(a0)			; FA7380  B: WR14=$13 local loopback
	bsr.w	sccasn				; FA7384
	move.b	#$e,(a0)			; FA7388
	move.b	#3,(a0)				; FA738C
	move.b	d6,erflg1.w			; FA7390  erflg1: B internal loopback
	beq.s	sccnxt1				; FA7394
	lea.l	scblper.l,a5			; FA7396
	bsr.w	dspmsg				; FA739C  "SCC B internal loopback: "
	move.b	erflg1.w,d0			; FA73A0
	lea.l	sccerr.l,a0			; FA73A4
	bsr.w	dsp_er				; FA73AA

; sccnxt1: D port (TT-MFP USART) loopback, then the break test for a
; loopback plug on port A (erflg2) and port B (erflg3).
sccnxt1:
	bsr.w	dporttst			; FA73AE  D port (TT-MFP USART) test
	lea.l	sccbase.l,a0			; FA73B2
	bsr.w	sccibrk				; FA73B8  A: reset, send break
	bsr.w	scclpbk				; FA73BC
	move.b	d6,erflg2.w			; FA73C0  erflg2: 1 = no plug on A
	beq.s	gotlpa				; FA73C4
	lea.l	nosclpa.l,a5			; FA73C6
	bsr.w	dspmsg				; FA73CC  "Port A has no loopback connector"
gotlpa:
	lea.l	sccbctl.l,a0			; FA73D0
	bsr.w	sccibrk				; FA73D6  B: reset, send break
	bsr.w	scclpbk				; FA73DA
	move.b	d6,erflg3.w			; FA73DE  erflg3: 1 = no plug on B
	beq.s	lanck				; FA73E2
	lea.l	nosclpb.l,a5			; FA73E4
	bsr.w	dspmsg				; FA73EA  "Port B has no loopback connector"

; lanck: route SCC A to the LAN port (PSG port A bit 7 = 0), async
; loopback through the LAN loopback plug (erflg0), then LAN DTR->DCD
; (sccmcl).  nolan switches port A back to RS-232 (Serial 2).
lanck:
	bsr.w	yeslan				; FA73EE  SCC A -> LAN
	lea.l	sccbase.l,a0			; FA73F2
	bsr.w	sccidat				; FA73F8  DTR, RTS on
	bsr.w	sccasn				; FA73FC
	move.b	d6,erflg0.w			; FA7400  erflg0: LAN async
	beq.s	lanck1				; FA7404
	lea.l	lanerr.l,a5			; FA7406
	bsr.w	dspmsg				; FA740C  "LAN has no loopback connector"
	bra.s	lanex				; FA7410
lanck1:
	lea.l	sccbase.l,a0			; FA7412
	bsr.w	sccmcl				; FA7418  LAN DTR -> DCD

; Async external loopback A (erflg4) and B (erflg5), then modem lines
; A (erflg6) and B (erflg7); each skipped if no loopback plug.
lanex:
	bsr.w	nolan				; FA741C  SCC A -> RS-232
	cmpi.b	#1,erflg2.w			; FA7420  plug on A?
	beq.s	sccasnb				; FA7426
	lea.l	sccbase.l,a0			; FA7428
	bsr.w	sccidat				; FA742E
	bsr.w	sccasn				; FA7432
	move.b	d6,erflg4.w			; FA7436  erflg4: A async
	beq.s	sccasnb				; FA743A
	lea.l	asnera.l,a5			; FA743C
	bsr.w	dspmsg				; FA7442  "Port A async mode: "
	lea.l	sccerr.l,a0			; FA7446
	move.b	erflg4.w,d0			; FA744C
	bsr.w	dsp_er				; FA7450
sccasnb:
	cmpi.b	#1,erflg3.w			; FA7454
	beq.s	sccmod				; FA745A
	lea.l	sccbctl.l,a0			; FA745C
	bsr.w	sccidat				; FA7462
	bsr.w	sccasn				; FA7466
	move.b	d6,erflg5.w			; FA746A  erflg5: B async
	beq.s	sccmod				; FA746E
	lea.l	asnerb.l,a5			; FA7470
	bsr.w	dspmsg				; FA7476
	move.b	erflg5.w,d0			; FA747A
	lea.l	sccerr.l,a0			; FA747E
	bsr.w	dsp_er				; FA7484
sccmod:
	cmpi.b	#1,erflg2.w			; FA7488
	beq.s	sccmcb				; FA748E
	lea.l	sccbase.l,a0			; FA7490
	bsr.w	sccidat				; FA7496
	bsr.w	sccmc				; FA749A
	move.b	d6,erflg6.w			; FA749E  erflg6: A modem lines
	beq.s	sccmcb				; FA74A2
	lea.l	mcaerr.l,a5			; FA74A4
	bsr.w	dspmsg				; FA74AA
	move.b	d6,d0				; FA74AE
	lea.l	mcerr.l,a0			; FA74B0
	bsr.w	dsp_er				; FA74B6
	bsr.w	crlf				; FA74BA
sccmcb:
	cmpi.b	#1,erflg3.w			; FA74BE
	beq.s	sccnxt3				; FA74C4
	lea.l	sccbctl.l,a0			; FA74C6
	bsr.w	sccidat				; FA74CC
	bsr.w	sccmc				; FA74D0
	move.b	d6,erflg7.w			; FA74D4  erflg7: B modem lines
	beq.s	sccnxt3				; FA74D8
	lea.l	mcberr.l,a5			; FA74DA
	bsr.w	dspmsg				; FA74E0
	move.b	d6,d0				; FA74E4
	lea.l	mcerr.l,a0			; FA74E6
	bsr.w	dsp_er				; FA74EC
	bsr.w	crlf				; FA74F0

; sccnxt3: interrupt test.  WR2=$60: SCC vectors $60-$6E at $180-$1B8
; (status low: vector bits 3-1 = source, so every second vector).
; Enable the SCC at the SCU (svmeim bit 5 = level 5), 512 bytes A
; (erflg8) and B (erflg9) with Tx/Rx interrupts.
sccnxt3:
	lea.l	sccbase.l,a0			; FA74F4
	move.b	#2,(a0)				; FA74FA  WR2
	move.b	#$60,(a0)			; FA74FE  = $60 vector base
	lea.l	sccvtb.l,a0			; FA7502
	lea.l	$180.w,a1			; FA7508  vector $60
	move.w	#7,d7				; FA750C
setsccv:
	move.l	(a0),(a1)			; FA7510
	adda.l	#4,a0				; FA7512
	adda.l	#8,a1				; FA7518  every second vector
	dbra	d7,setsccv			; FA751E
	bset	#5,svmeim.l			; FA7522  SCU: enable level 5 (SCC) interrupts
	bsr.w	sccbuf				; FA752A  fill txbuf
	cmpi.b	#1,erflg2.w			; FA752E
	beq.s	sccib				; FA7534
	lea.l	sccbase.l,a0			; FA7536
	bsr.w	sccidat				; FA753C
	bsr.w	scci				; FA7540
	move.b	d6,erflg8.w			; FA7544  erflg8: A interrupts
	move.b	d6,d0				; FA7548
	beq.s	sccib				; FA754A
	lea.l	sccinm.l,a5			; FA754C
	bsr.w	dspmsg				; FA7552  "SCC interrupt error:"
	lea.l	sccerr.l,a0			; FA7556
	bsr.w	dsp_er				; FA755C
sccib:
	cmpi.b	#1,erflg3.w			; FA7560
	beq.s	sccdmat				; FA7566
	lea.l	sccbctl.l,a0			; FA7568
	bsr.w	sccidat				; FA756E
	bsr.w	scci				; FA7572
	move.b	d6,erflg9.w			; FA7576  erflg9: B interrupts
	move.b	d6,d0				; FA757A
	beq.s	sccdmat				; FA757C
	lea.l	sccinm.l,a5			; FA757E
	bsr.w	dspmsg				; FA7584
	lea.l	sccerr.l,a0			; FA7588
	bsr.w	dsp_er				; FA758E

; sccdmat: SCC DMA (TT only).  First the DMA pointer register
; ($FF8C01/03/05/07 via movep.l) must read back $FFFFFFFF and 0.
sccdmat:
	bclr	#5,svmeim.l			; FA7592  SCU: disable level 5 again
	lea.l	sccdmab.l,a3			; FA759A
	clr.b	$15(a3)				; FA75A0  sccdmac = 0: DMA off
	moveq	#-1,d0				; FA75A4
	movep.l	d0,1(a3)			; FA75A6  DMA pointer = $FFFFFFFF (4 byte writes)
	movep.l	1(a3),d1			; FA75AA  read back
	cmp.l	d0,d1				; FA75AE
	beq.s	sccdma0				; FA75B0
	lea.l	dmatxm.l,a5			; FA75B2  "SCC DMA output:" (no flag set!)
	bsr.w	dspmsg				; FA75B8
	bra.w	sccdone				; FA75BC
sccdma0:
	clr.l	d0				; FA75C0
	movep.l	d0,1(a3)			; FA75C2  DMA pointer = 0
	movep.l	1(a3),d1			; FA75C6  read back
	cmp.l	d0,d1				; FA75CA
	beq.s	scdmatx				; FA75CC
	lea.l	dmatxm.l,a5			; FA75CE
	bsr.w	dspmsg				; FA75D4
	bra.w	sccdone				; FA75D8

; scdmatx: DMA output (memory -> SCC A Tx, $200 bytes from txbuf)
; with port A plug; received bytes polled into rxbuf (erflg10).
scdmatx:
	cmpi.b	#1,erflg2.w			; FA75DC  plug on A?
	beq.w	sccdone				; FA75E2
	bsr.w	sccbuf				; FA75E6
	bsr.w	sccclr				; FA75EA
	move.l	#$878,d0			; FA75EE  DMA address: txbuf
	move.l	#$200,d1			; FA75F4  byte count $200
	lea.l	sccbase.l,a0			; FA75FA
	bsr.w	sccreset			; FA7600
	bsr.w	sccdmaset			; FA7604
	lea.l	sccbase.l,a0			; FA7608
	bsr.w	sccdmao				; FA760E
	move.b	d6,erflg10.w			; FA7612  erflg10: DMA output
	move.b	d6,d0				; FA7616
	beq.s	scdmarx				; FA7618
	lea.l	dmatxm.l,a5			; FA761A
	bsr.w	dspmsg				; FA7620  "SCC DMA output:"
	lea.l	sccdmam.l,a0			; FA7624
	bsr.w	dsp_er				; FA762A

; scdmarx: DMA input (SCC A Rx -> memory, $200 bytes into rxbuf),
; transmit polled from txbuf (erflg11).
scdmarx:
	bsr.w	sccbuf				; FA762E
	bsr.w	sccclr				; FA7632
	move.l	#$a88,d0			; FA7636  DMA address: rxbuf
	move.l	#$200,d1			; FA763C  byte count $200
	lea.l	sccbase.l,a0			; FA7642
	bsr.w	sccreset			; FA7648
	bsr.w	sccdmaset			; FA764C
	bsr.w	sccdmai				; FA7650
	move.b	d6,erflg11.w			; FA7654  erflg11: DMA input
	move.b	d6,d0				; FA7658
	beq.s	sccdone				; FA765A
	lea.l	dmarxm.l,a5			; FA765C
	bsr.w	dspmsg				; FA7662  "SCC DMA input:"
	lea.l	sccdmam.l,a0			; FA7666
	bsr.w	dsp_er				; FA766C

; sccdone: OR all twelve error flags; PASS or FAIL.
sccdone:
	move.b	erflg0.w,d0			; FA7670
	or.b	erflg1.w,d0			; FA7674
	or.b	erflg2.w,d0			; FA7678
	or.b	erflg3.w,d0			; FA767C
	or.b	erflg4.w,d0			; FA7680
	or.b	erflg5.w,d0			; FA7684
	or.b	erflg6.w,d0			; FA7688
	or.b	erflg7.w,d0			; FA768C
	or.b	erflg8.w,d0			; FA7690
	or.b	erflg9.w,d0			; FA7694
	or.b	erflg10.w,d0			; FA7698
	or.b	erflg11.w,d0			; FA769C
	beq.s	sccnxt4				; FA76A0
	move.w	#$500,palette.w			; FA76A2  red background
	movea.l	#falmsg,a5			; FA76A8
	bsr.w	dsppf				; FA76AE
	bra.s	sccnxt5				; FA76B2
sccnxt4:
	movea.l	#pasmsg,a5			; FA76B4
	bsr.w	dsppf				; FA76BA
sccnxt5:
	rts					; FA76BE

; scclpbk: test for loopback connector (break received?)
; in : a0 = channel control port, channel in break mode (sccibrk)
; out: d6 = 0 plug present, 1 no plug (RR0 bit 7 not seen in 65536 polls)
scclpbk:
	clr.b	d6				; FA76C0
	moveq	#-1,d7				; FA76C2  65536 polls
wtbrk:
	move.b	#0,(a0)				; FA76C4  WR0: point to RR0
	move.b	(a0),d0				; FA76C8
	btst	#7,d0				; FA76CA  RR0 bit 7: break/abort
	bne.s	gotbrk				; FA76CE
	dbra	d7,wtbrk			; FA76D0
	move.b	#1,d6				; FA76D4  no plug
gotbrk:
	rts					; FA76D8

; sccasn: async loop test, bytes 0..255, polled
; in : a0 = channel control port
; out: d6 = bit 0 Tx t-o (TBE not in 65536 polls), 1 Rx t-o (RCA not
;      in $1000000 polls), 4 parity, 5 overrun, 6 framing (RR1), 7 data
;      compare.  Stops at the first time-out.
sccasn:
	moveq	#0,d6				; FA76DA
	moveq	#0,d1				; FA76DC
	bsr.w	scrxmt				; FA76DE  empty Rx FIFO (no time-out)
	move.b	#0,(a0)				; FA76E2  WR0
	move.b	#$30,(a0)			; FA76E6  = $30 error reset
sclpa:
	move.b	d1,2(a0)			; FA76EA  data port (control + 2)
	moveq	#-1,d7				; FA76EE
scst1:
	move.b	#0,(a0)				; FA76F0
	move.b	(a0),d0				; FA76F4
	btst	#2,d0				; FA76F6  RR0 bit 2: Tx buffer empty
	bne.s	scst2				; FA76FA
	dbra	d7,scst1			; FA76FC
	ori.b	#1,d6				; FA7700  Tx time-out
	bra.s	sclpx				; FA7704
scst2:
	move.l	#$ffffff,d7			; FA7706  Rx wait: $1000000 polls
scst2a:
	move.b	(a0),d0				; FA770C  RR0 (pointer is 0)
	btst	#0,d0				; FA770E  bit 0: Rx character available
	bne.s	scst3				; FA7712
	dbra	d7,scst2a			; FA7714
	ori.b	#2,d6				; FA7718  Rx time-out
	bra.s	sclpx				; FA771C
scst3:
	move.b	#1,(a0)				; FA771E  WR0: point to RR1
	move.b	(a0),d0				; FA7722
	andi.b	#$70,d0				; FA7724  framing, overrun, parity
	or.b	d0,d6				; FA7728
	move.b	2(a0),d0			; FA772A  received byte
	cmp.b	d0,d1				; FA772E
	beq.s	sclpgd				; FA7730
	ori.b	#$80,d6				; FA7732  data compare error
sclpgd:
	addi.b	#1,d1				; FA7736
	bne.s	sclpa				; FA773A
sclpx:
	move.b	#0,(a0)				; FA773C
	move.b	#$30,(a0)			; FA7740  WR0=$30 error reset
	rts					; FA7744

; scrxmt: empty the receive FIFO (read data while RR0 bit 0 set).
; This is the OLD Falcon version: NO TIMEOUT, it spins as long as RR0
; bit 0 stays set.
scrxmt:
	move.b	#0,(a0)				; FA7746
	move.b	(a0),d0				; FA774A
	btst	#0,d0				; FA774C  RR0 bit 0: Rx character available
	beq.s	scrmtx				; FA7750
	move.b	2(a0),d0			; FA7752  discard
	bra.s	scrxmt				; FA7756
scrmtx:
	rts					; FA7758

; sccmc: modem control lines through the loopback plug
; out: d6 bit 0 DTR-DCD, 1 DTR-DSR, 2 RTS-CTS error.
; WR5=$68 (DTR, RTS off): RR0 bits 5,3 (CTS, DCD) and bit 4 (SYNC/HUNT,
; the DSR input on this wiring) must be 0; WR5=$E8 (DTR on): bits 4,3
; must be 1; WR5=$6A (RTS on): bit 5 must be 1, others 0.
sccmc:
	moveq	#0,d6				; FA775A
	move.b	#5,(a0)				; FA775C  WR5
	move.b	#$68,(a0)			; FA7760  = $68 DTR off, RTS off
	bsr.w	sccwait				; FA7764
	move.b	#0,(a0)				; FA7768
	move.b	(a0),d0				; FA776C
	andi.b	#$38,d0				; FA776E  CTS, SYNC(DSR), DCD
	beq.s	scmc1				; FA7772
	or.b	d0,d6				; FA7774
scmc1:
	move.b	#5,(a0)				; FA7776
	move.b	#$e8,(a0)			; FA777A  = $E8 DTR on
	bsr.w	sccwait				; FA777E
	move.b	#0,(a0)				; FA7782
	move.b	(a0),d0				; FA7786
	andi.b	#$38,d0				; FA7788
	eori.b	#$18,d0				; FA778C  expect DSR and DCD set
	or.b	d0,d6				; FA7790
	move.b	#5,(a0)				; FA7792
	move.b	#$6a,(a0)			; FA7796  = $6A RTS on
	bsr.w	sccwait				; FA779A
	move.b	#0,(a0)				; FA779E
	move.b	(a0),d0				; FA77A2
	andi.b	#$38,d0				; FA77A4
	eori.b	#$20,d0				; FA77A8  expect CTS only
	or.b	d0,d6				; FA77AC
	lsr.b	#3,d6				; FA77AE  error bits 5-3 -> 2-0
	rts					; FA77B0

; sccwait: delay, 65536 x dbra.
sccwait:
	move.w	#$ffff,d7			; FA77B2
wt1lp:
	dbra	d7,wt1lp			; FA77B6
	rts					; FA77BA

; sccmcl: LAN DTR -> DCD loop.  WR5=$68: RR0 bit 3 (DCD) must be 0,
; else "LAN ERROR: DCD IS ACTIVE WITHOUT RTS ON" (erflg0=8).  WR5=$E8
; (DTR on): DCD must be 1, else "...RTS IS ACTIVE BUT DCD IS NOT
; RESPONDING" (erflg0 |= 1).
sccmcl:
	moveq	#0,d6				; FA77BC
	move.b	#5,(a0)				; FA77BE
	move.b	#$68,(a0)			; FA77C2  = $68 DTR, RTS off
	bsr.s	sccwait				; FA77C6
	move.b	#0,(a0)				; FA77C8
	move.b	(a0),d0				; FA77CC
	andi.b	#8,d0				; FA77CE  RR0 bit 3: DCD
	beq.s	scmcl1				; FA77D2
	move.b	d0,erflg0.w			; FA77D4  erflg0 = 8
	lea.l	landcd.l,a5			; FA77D8  "LAN ERROR: DCD IS ACTIVE WITHOUT RTS ON"
	bsr.w	dspmsg				; FA77DE
scmcl1:
	move.b	#5,(a0)				; FA77E2
	move.b	#$e8,(a0)			; FA77E6  = $E8 DTR on
	bsr.s	sccwait				; FA77EA
	move.b	#0,(a0)				; FA77EC
	move.b	(a0),d0				; FA77F0
	andi.b	#8,d0				; FA77F2  RR0 bit 3: DCD
	bne.s	scmcl2				; FA77F6
	ori.b	#1,erflg0.w			; FA77F8  erflg0 |= 1
	lea.l	landcdn.l,a5			; FA77FE  "LAN ERROR: RTS IS ACTIVE BUT DCD ..."
	bsr.w	dspmsg				; FA7804
scmcl2:
	rts					; FA7808

; scci: interrupt-driven loop of the 512-byte txbuf
; in : a0 = channel control port (channel set up by sccidat)
; out: d6 = 1 Tx t-o (or rxstat), 2 Rx count short, $80 data compare.
; WR15=0, reset ext/status twice, WR1=$13 (Rx int on all chars, Tx int,
; ext int master), WR9=$09 (MIE, VIS).  First byte written here, the
; rest by scctxe.  Waits while txptr still moves (one sccwait per
; check); txptr must end at $A78.  WR9=$01 turns MIE off again.
scci:
	moveq	#0,d6				; FA780A
	move.b	d6,txiflg.w			; FA780C  txiflg = 0
	move.b	d6,rxiflg.w			; FA7810  rxiflg = 0
	bsr.w	scrxmt				; FA7814
	move.l	#$879,txptr.w			; FA7818  txptr = txbuf+1
	move.l	#$a88,rxptr.w			; FA7820  rxptr = rxbuf
	clr.b	rxstat.w			; FA7828  rxstat = 0
	move.b	#$f,(a0)			; FA782C  WR15
	move.b	#0,(a0)				; FA7830  = 0 no ext/status sources
	move.b	#0,(a0)				; FA7834  WR0
	move.b	#$10,(a0)			; FA7838  = $10 reset ext/status ints
	move.b	#0,(a0)				; FA783C  WR0
	move.b	#$10,(a0)			; FA7840  = $10 again
	move.b	#1,(a0)				; FA7844  WR1
	move.b	#$13,(a0)			; FA7848  = $13 Rx all chars, Tx int, ext int
	move.b	#9,(a0)				; FA784C  WR9
	move.b	#9,(a0)				; FA7850  = $09 MIE, VIS (status low)
	lea.l	txbuf.w,a1			; FA7854
	move.b	(a1)+,2(a0)			; FA7858  send first byte
txwt1:
	move.l	txptr.w,templ.w			; FA785C  templ = txptr
	bsr.w	sccwait				; FA7862  one character time and more
	move.l	templ.w,d0			; FA7866
	cmp.l	txptr.w,d0			; FA786A
	bne.s	txwt1				; FA786E  still sending
	cmpi.l	#$a78,templ.w			; FA7870  all 512 bytes sent?
	beq.s	txdone				; FA7878
	move.b	#1,d6				; FA787A  Tx time-out
	cmpi.b	#0,rxstat.w			; FA787E
	beq.s	txdone				; FA7884
	move.b	rxstat.w,d6			; FA7886  receiver error overrides
txdone:
	move.b	#9,(a0)				; FA788A  WR9
	move.b	#1,(a0)				; FA788E  = $01 MIE off
	tst.b	d6				; FA7892
	bne.s	sccix				; FA7894
	move.l	rxptr.w,d0			; FA7896
	cmp.l	#$c88,d0			; FA789A  all 512 bytes received?
	beq.s	sccdcmp				; FA78A0
	or.b	#2,d6				; FA78A2  Rx count short
	bra.s	sccix				; FA78A6
sccdcmp:
	bsr.w	scccmpb				; FA78A8
sccix:
	cmpi.b	#0,txiflg.w			; FA78AC
	bne.s	sccix2				; FA78B2
	lea.l	notxi.l,a5			; FA78B4  "No Tx interrupt"
	bsr.w	dspmsg				; FA78BA
sccix2:
	cmpi.b	#0,rxiflg.w			; FA78BE
	bne.s	sccix3				; FA78C4
	lea.l	norxi.l,a5			; FA78C6  "No Rx interrupt"
	bsr.w	dspmsg				; FA78CC
sccix3:
	rts					; FA78D0

; sccdmao: SCC DMA output test (TT only)
; in : a0 = sccbase; DMA pointer = txbuf, count = $200 (sccdmaset)
; WR1=$C0 (W/REQ enabled, DMA request, on transmit), sccdmac=1 then 3
; (direction out, enable).  Receives polled into rxbuf: each byte must
; arrive within 65536 polls.  Then sccdmac read and cleared:
; bit 7 (bus error) -> d6 bit 3, bit 6 (count zero) clear -> d6 bit 2,
; else compare 512 bytes -> d6 bit 7.  d6 bit 0 = receive time-out.
sccdmao:
	moveq	#0,d6				; FA78D2
	bsr.w	sccidma				; FA78D4  reset + scctbl3
	lea.l	rxbuf.w,a2			; FA78D8
	move.b	#1,(a0)				; FA78DC  WR1
	move.b	#$c0,(a0)			; FA78E0  = $C0 DMA request on transmit, enabled
	move.b	#1,sccdmac.l			; FA78E4  SCC DMA: direction out
	move.b	#3,sccdmac.l			; FA78EC  SCC DMA: direction out + enable
scdorx:
	move.w	#$ffff,d7			; FA78F4
LFA78F8:
	move.b	#0,(a0)				; FA78F8  WR0: point to RR0
	move.b	(a0),d0				; FA78FC
	btst	#0,d0				; FA78FE  Rx character available?
	bne.s	LFA790E				; FA7902
	dbra	d7,LFA78F8			; FA7904
	move.b	#1,d6				; FA7908  Rx time-out
	bra.s	scdoend				; FA790C
LFA790E:
	move.b	2(a0),d0			; FA790E  received byte
	move.b	d0,(a2)+			; FA7912
	cmpa.l	#$c88,a2			; FA7914  rxbuf end?
	bne.s	scdorx				; FA791A
scdoend:
	move.b	sccdmac.l,d0			; FA791C  SCC DMA status
	move.b	#0,sccdmac.l			; FA7922  SCC DMA off
	btst	#7,d0				; FA792A  bit 7: DMA bus error
	beq.s	LFA7936				; FA792E
	bset	#3,d6				; FA7930
	bra.s	scdox				; FA7934
LFA7936:
	btst	#6,d0				; FA7936  bit 6: byte count zero
	bne.s	LFA7942				; FA793A
	bset	#2,d6				; FA793C
	bra.s	scdox				; FA7940
LFA7942:
	bsr.w	scccmpb				; FA7942
scdox:
	move.b	#1,(a0)				; FA7946  WR1
	move.b	#0,(a0)				; FA794A  = 0 W/REQ off
	rts					; FA794E

; sccdmai: SCC DMA input test (TT only)
; in : a0 = sccbase; DMA pointer = rxbuf, count = $200
; sccinit (ch A reset), flush Rx, WR1=$60 then $E0 (DMA request on
; receive, enabled), sccdmac=0 then 2 (direction in, enable).  Send
; txbuf polled (TBE within 65536 polls, else d6=1), wait 65536 dbra,
; sccdmac=0, then read sccdmac: bit 7 -> d6 bit 3, bit 6 clear -> d6
; bit 2, else flush the residue (sccresid) and compare -> d6 bit 7.
; The status bits must survive the write of 0 to sccdmac.
sccdmai:
	moveq	#0,d6				; FA7950
	bsr.w	sccinit				; FA7952  ch A reset + scctbl
	bsr.w	scrxmt				; FA7956  flush Rx
	move.b	#1,(a0)				; FA795A  WR1
	move.b	#$60,(a0)			; FA795E  = $60 DMA request on receive
	move.b	#1,(a0)				; FA7962  WR1
	move.b	#$e0,(a0)			; FA7966  = $E0 ... enabled
	lea.l	txbuf.w,a2			; FA796A
	move.b	#0,sccdmac.l			; FA796E  SCC DMA: direction in, off
	move.b	#2,sccdmac.l			; FA7976  SCC DMA: direction in + enable
scditx:
	cmpa.l	#$a78,a2			; FA797E  all sent?
	beq.s	scdiend				; FA7984
	moveq	#-1,d7				; FA7986
	move.b	(a2)+,2(a0)			; FA7988  send byte
LFA798C:
	move.b	#0,(a0)				; FA798C  WR0: point to RR0
	move.b	(a0),d0				; FA7990
	btst	#2,d0				; FA7992  Tx buffer empty?
	bne.s	scditx				; FA7996
	dbra	d7,LFA798C			; FA7998
	move.b	#1,d6				; FA799C  Tx time-out
scdiend:
	moveq	#-1,d7				; FA79A0
LFA79A2:
	dbra	d7,LFA79A2			; FA79A2  65536 x dbra: let the last bytes arrive
	move.b	#0,sccdmac.l			; FA79A6  SCC DMA off
	move.b	sccdmac.l,d0			; FA79AE  status must survive the write of 0
	btst	#7,d0				; FA79B4  bit 7: DMA bus error
	beq.s	LFA79C0				; FA79B8
	bset	#3,d6				; FA79BA
	bra.s	scdix				; FA79BE
LFA79C0:
	btst	#6,d0				; FA79C0  bit 6: byte count zero
	bne.s	LFA79CC				; FA79C4
	bset	#2,d6				; FA79C6
	bra.s	scdix				; FA79CA
LFA79CC:
	bsr.w	sccresid			; FA79CC  store residue bytes
	bsr.w	scccmpb				; FA79D0
scdix:
	move.b	#1,(a0)				; FA79D4
	move.b	#0,(a0)				; FA79D8  = 0 W/REQ off
	rts					; FA79DC

; scccmpb: compare txbuf with rxbuf, 512 bytes; d6 |= $80 on mismatch.
scccmpb:
	lea.l	txbuf.w,a1			; FA79DE
	lea.l	rxbuf.w,a2			; FA79E2
	move.l	#$1ff,d7			; FA79E6
LFA79EC:
	cmpm.b	(a1)+,(a2)+			; FA79EC
	bne.s	LFA79F6				; FA79EE
	dbra	d7,LFA79EC			; FA79F0
	bra.s	LFA79FA				; FA79F4
LFA79F6:
	ori.b	#$80,d6				; FA79F6
LFA79FA:
	rts					; FA79FA

; sccbuf: txbuf = 256 x $E5, then $FF,$FE..$00 (Falcon: reversed).
sccbuf:
	lea.l	txbuf.w,a0			; FA79FC
	move.w	#$ff,d0				; FA7A00
	move.b	#$e5,d1				; FA7A04
filltx:
	move.b	d1,(a0)+			; FA7A08
	dbra	d0,filltx			; FA7A0A
	move.w	#$ff,d0				; FA7A0E
filtx1:
	move.b	d0,(a0)+			; FA7A12
	dbra	d0,filtx1			; FA7A14
	rts					; FA7A18

; sccclr: clear rxbuf (256 words).
sccclr:
	lea.l	rxbuf.w,a0			; FA7A1A
	clr.w	d0				; FA7A1E
	move.w	#$ff,d7				; FA7A20
scccl1:
	move.w	d0,(a0)+			; FA7A24
	dbra	d7,scccl1			; FA7A26
	rts					; FA7A2A

; sccdmaset: set SCC DMA pointer and byte count
; in : d0 = address, d1 = count.  Byte writes, MSB first:
; pointer $FF8C01/03/05/07, count $FF8C09/0B/0D/0F.
sccdmaset:
	movea.l	#sccdmap,a1			; FA7A2C
	move.b	d0,6(a1)			; FA7A32  pointer bits 7-0 ($FF8C07)
	lsr.l	#8,d0				; FA7A36
	move.b	d0,4(a1)			; FA7A38  pointer bits 15-8 ($FF8C05)
	lsr.l	#8,d0				; FA7A3C
	move.b	d0,2(a1)			; FA7A3E  pointer bits 23-16 ($FF8C03)
	lsr.l	#8,d0				; FA7A42
	move.b	d0,0(a1)			; FA7A44  pointer bits 31-24 ($FF8C01)
	move.b	d1,$e(a1)			; FA7A48  count bits 7-0 ($FF8C0F)
	lsr.l	#8,d1				; FA7A4C
	move.b	d1,$c(a1)			; FA7A4E  count bits 15-8 ($FF8C0D)
	lsr.l	#8,d1				; FA7A52
	move.b	d1,$a(a1)			; FA7A54  count bits 23-16 ($FF8C0B)
	lsr.l	#8,d1				; FA7A58
	move.b	d1,8(a1)			; FA7A5A  count bits 31-24 ($FF8C09)
	rts					; FA7A5E

; sccbaud: set BRG time constant (unreferenced; Falcon sccbaud)
; in : a0 = channel, d1 = TC low, d2 = TC high
sccbaud:
	move.b	#$e,(a0)			; FA7A60  WR14
	move.b	#2,(a0)				; FA7A64  = $02 BRG off
	move.b	#$c,(a0)			; FA7A68  WR12
	move.b	d1,(a0)				; FA7A6C
	move.b	#$d,(a0)			; FA7A6E  WR13
	move.b	d2,(a0)				; FA7A72
	move.b	#$e,(a0)			; FA7A74  WR14
	move.b	#3,(a0)				; FA7A78  = $03 BRG on
	rts					; FA7A7C

; sccresid: store the bytes still held in the DMA residue register
; The controller moves longwords; when the final pointer is not long-
; aligned, the last 1-3 bytes are in sccdmar ($FF8C10/$FF8C12) and are
; written by the CPU just below the pointer:
; ptr&3 = 0: nothing; 2: word $FF8C10 -> ptr-2; 1: high byte of
; $FF8C10 -> ptr-1; 3: word $FF8C10 -> ptr-3, high byte of $FF8C12 ->
; ptr-1.  With rxbuf + $200 = $C88 nothing is left over.
sccresid:
	movea.l	#sccdmar,a0			; FA7A7E
	move.w	2(a0),d0			; FA7A84  residue word $FF8C12
	swap	d0				; FA7A88
	move.w	(a0),d0				; FA7A8A  residue word $FF8C10
	movea.l	#sccdmap,a0			; FA7A8C
	move.b	(a0),d1				; FA7A92  read DMA pointer, MSB first
	lsl.l	#8,d1				; FA7A94
	move.b	2(a0),d1			; FA7A96
	lsl.l	#8,d1				; FA7A9A
	move.b	4(a0),d1			; FA7A9C
	lsl.l	#8,d1				; FA7AA0
	move.b	6(a0),d1			; FA7AA2
	btst	#0,d1				; FA7AA6
	bne.s	LFA7AC0				; FA7AAA
	btst	#1,d1				; FA7AAC
	bne.s	LFA7AB4				; FA7AB0
	rts					; FA7AB2
LFA7AB4:
	sub.l	#2,d1				; FA7AB4
	movea.l	d1,a0				; FA7ABA
	move.w	d0,(a0)				; FA7ABC
	rts					; FA7ABE
LFA7AC0:
	btst	#1,d1				; FA7AC0
	bne.s	LFA7AD4				; FA7AC4
	sub.l	#1,d1				; FA7AC6
	movea.l	d1,a0				; FA7ACC
	lsr.w	#8,d0				; FA7ACE
	move.b	d0,(a0)				; FA7AD0
	rts					; FA7AD2
LFA7AD4:
	sub.l	#3,d1				; FA7AD4
	movea.l	d1,a0				; FA7ADA
	move.w	d0,(a0)+			; FA7ADC
	swap	d0				; FA7ADE
	lsr.w	#8,d0				; FA7AE0
	move.b	d0,(a0)				; FA7AE2
	rts					; FA7AE4

; dsp_er: print one message per set bit
; in : d0 = bit map, a0 = table of 8 string pointers
dsp_er:
	moveq	#0,d1				; FA7AE6
	moveq	#0,d2				; FA7AE8
sccbit:
	btst	d1,d0				; FA7AEA
	bne.s	sccer1				; FA7AEC
sccer2:
	addq.w	#4,d2				; FA7AEE
	addq.w	#1,d1				; FA7AF0
	cmp.b	#8,d1				; FA7AF2
	bne.s	sccbit				; FA7AF6
	rts					; FA7AF8
sccer1:
	movea.l	(a0,d2.w),a5			; FA7AFA
	move.l	a0,-(sp)			; FA7AFE
	bsr.w	dspmsg				; FA7B00
	movea.l	(sp)+,a0			; FA7B04
	bra.s	sccer2				; FA7B06

; SCC interrupt handlers (vectors $60-$6E, installed from sccvtb).
; scctxa/scctxb: Tx buffer empty.  Send the next txbuf byte, or WR0=$28
; (reset Tx int pending) at the end.  sccidn then resets the highest
; IUS and polls RR3 (channel A) for more pending sources: bit 5 A Rx,
; bit 2 B Rx, bit 4 A Tx, bit 1 B Tx (Zilog RR3 order), and services
; them without a new IACK.
scctxa:
	movem.l	d0/a0-a1,-(sp)			; FA7B08
sccta:
	lea.l	sccbase.l,a0			; FA7B0C
	bra.s	scctxe				; FA7B12
scctxb:
	movem.l	d0/a0-a1,-(sp)			; FA7B14
scctb:
	lea.l	sccbctl.l,a0			; FA7B18
scctxe:
	move.b	#1,txiflg.w			; FA7B1E  txiflg = 1
	movea.l	txptr.w,a1			; FA7B24
	cmpa.l	#$a78,a1			; FA7B28  end of txbuf?
	bne.s	scctxnx				; FA7B2E
	move.b	#0,(a0)				; FA7B30  WR0
	move.b	#$28,(a0)			; FA7B34  = $28 reset Tx int pending
	bra.s	sccidn				; FA7B38
scctxnx:
	move.b	(a1)+,2(a0)			; FA7B3A  next byte to data port
	move.l	a1,txptr.w			; FA7B3E
sccidn:
	move.b	#0,(a0)				; FA7B42  WR0
	move.b	#$38,(a0)			; FA7B46  = $38 reset highest IUS
	move.b	#3,sccbase.l			; FA7B4A  ch A: point to RR3
	move.b	sccbase.l,d0			; FA7B52  RR3: interrupt pending bits
	btst	#5,d0				; FA7B58  ch A Rx pending
	bne.s	sccra				; FA7B5C
	btst	#2,d0				; FA7B5E  ch B Rx pending
	bne.s	sccrb				; FA7B62
	btst	#4,d0				; FA7B64  ch A Tx pending
	bne.s	sccta				; FA7B68
	btst	#1,d0				; FA7B6A  ch B Tx pending
	bne.s	scctb				; FA7B6E
	movem.l	(sp)+,d0/a0-a1			; FA7B70
	rte					; FA7B74

; sccrxa/sccrxb: Rx character available.  RR1 errors (bits 6-4) are
; ORed into rxstat and reset with WR0=$30; RR8 stored at rxptr.
sccrxa:
	movem.l	d0/a0-a1,-(sp)			; FA7B76
sccra:
	lea.l	sccbase.l,a0			; FA7B7A
	bra.s	sccrxf				; FA7B80
sccrxb:
	movem.l	d0/a0-a1,-(sp)			; FA7B82
sccrb:
	lea.l	sccbctl.l,a0			; FA7B86
sccrxf:
	move.b	#1,rxiflg.w			; FA7B8C  rxiflg = 1
	move.b	#1,(a0)				; FA7B92  WR0: point to RR1
	move.b	(a0),d0				; FA7B96
	andi.b	#$70,d0				; FA7B98  framing, overrun, parity
	beq.s	sccrxd				; FA7B9C
	or.b	d0,rxstat.w			; FA7B9E  rxstat |= errors
	move.b	#0,(a0)				; FA7BA2  WR0
	move.b	#$30,(a0)			; FA7BA6  = $30 error reset
sccrxd:
	movea.l	rxptr.w,a1			; FA7BAA
	move.b	#8,(a0)				; FA7BAE  point to RR8 (receive buffer)
	move.b	(a0),d0				; FA7BB2
	move.b	d0,(a1)+			; FA7BB4  store at rxptr
	move.l	a1,rxptr.w			; FA7BB6
	bra.s	sccidn				; FA7BBA

; sccsta/sccstb: external/status.  Set exiflg, WR0=$10, WR0=$38.
sccsta:
	move.l	a0,-(sp)			; FA7BBC
	lea.l	sccbase.l,a0			; FA7BBE
	bra.s	sccsti				; FA7BC4
sccstb:
	move.l	a0,-(sp)			; FA7BC6
	lea.l	sccbctl.l,a0			; FA7BC8
sccsti:
	move.b	#1,exiflg.w			; FA7BCE  exiflg = 1
	move.b	#0,(a0)				; FA7BD4  WR0
	move.b	#$10,(a0)			; FA7BD8  = $10 reset ext/status ints
	move.b	#0,(a0)				; FA7BDC  WR0
	move.b	#$38,(a0)			; FA7BE0  = $38 reset highest IUS
	movea.l	(sp)+,a0			; FA7BE4
	rte					; FA7BE6

; sccspa: unreferenced (as in the Falcon: sccvtb uses sccspb twice).
sccspa:
	move.l	a0,-(sp)			; FA7BE8
	lea.l	sccbase.l,a0			; FA7BEA
	bra.s	sccsti				; FA7BF0

; sccspb: special receive condition.  Always works on channel B
; ($FF8C85), even when installed for channel A's vector $6E.  RR8 ->
; special, RR1 read, WR0=$30, WR0=$38.
sccspb:
	move.l	a0,-(sp)			; FA7BF2
	lea.l	sccbctl.l,a0			; FA7BF4  always channel B
	move.b	#8,(a0)				; FA7BFA  point to RR8
	move.b	(a0),d0				; FA7BFE
	move.b	d0,special.w			; FA7C00  special = received byte
	move.b	#1,(a0)				; FA7C04  point to RR1
	move.b	(a0),d0				; FA7C08
	move.b	#0,(a0)				; FA7C0A  WR0
	move.b	#$30,(a0)			; FA7C0E  = $30 error reset
	move.b	#0,(a0)				; FA7C12  WR0
	move.b	#$38,(a0)			; FA7C16  = $38 reset highest IUS
	movea.l	(sp)+,a0			; FA7C1A
	rte					; FA7C1C

; sccinit: reset one channel (WR9=$80 for A at $FF8C81, $40 for B),
; then write scctbl: 9600 baud async, Rx/Tx enabled, DTR/RTS off.
sccinit:
	movem.l	d0-d1,-(sp)			; FA7C1E
	cmpa.l	#sccbase,a0			; FA7C22  channel A?
	beq.s	sccares				; FA7C28
	move.b	#9,(a0)				; FA7C2A  WR9
	move.b	#$40,(a0)			; FA7C2E  = $40 channel B reset
	bra.s	scini1				; FA7C32
sccares:
	move.b	#9,(a0)				; FA7C34  WR9
	move.b	#$80,(a0)			; FA7C38  = $80 channel A reset
scini1:
	lea.l	scctbl.l,a1			; FA7C3C
	move.w	#$19,d0				; FA7C42  26 bytes
sccina:
	move.b	(a1)+,d1			; FA7C46
	move.b	d1,(a0)				; FA7C48
	dbra	d0,sccina			; FA7C4A
	movem.l	(sp)+,d0-d1			; FA7C4E
	rts					; FA7C52

; sccidma: full reset, then scctbl3 (scctbl plus WR1=$40) - TT only.
sccidma:
	movem.l	d0-d1,-(sp)			; FA7C54
	bsr.w	sccreset			; FA7C58
	lea.l	scctbl3.l,a1			; FA7C5C
	move.w	#$1b,d0				; FA7C62  28 bytes
sccina3:
	move.b	(a1)+,d1			; FA7C66
	move.b	d1,(a0)				; FA7C68
	dbra	d0,sccina3			; FA7C6A
	movem.l	(sp)+,d0-d1			; FA7C6E
	rts					; FA7C72

; sccibrk: full reset, then scctbl1 (transmitter sends break).
sccibrk:
	movem.l	d0-d1,-(sp)			; FA7C74
	bsr.w	sccreset			; FA7C78
	lea.l	scctbl1.l,a1			; FA7C7C
	move.w	#$19,d0				; FA7C82  26 bytes
sccina1:
	move.b	(a1)+,d1			; FA7C86
	move.b	d1,(a0)				; FA7C88
	dbra	d0,sccina1			; FA7C8A
	movem.l	(sp)+,d0-d1			; FA7C8E
	rts					; FA7C92

; sccidat: full reset, then scctbl2 (DTR and RTS on).
sccidat:
	movem.l	d0-d1,-(sp)			; FA7C94
	bsr.w	sccreset			; FA7C98
	lea.l	scctbl2.l,a1			; FA7C9C
	move.w	#$19,d0				; FA7CA2  26 bytes
sccina2:
	move.b	(a1)+,d1			; FA7CA6
	move.b	d1,(a0)				; FA7CA8
	dbra	d0,sccina2			; FA7CAA
	movem.l	(sp)+,d0-d1			; FA7CAE
	rts					; FA7CB2

; sccreset: WR9=$C0 force hardware reset, then 65536 x dbra.
sccreset:
	move.b	#9,(a0)				; FA7CB4  WR9
	move.b	#$c0,(a0)			; FA7CB8  = $C0 force hardware reset
	move.w	#$ffff,d2			; FA7CBC
sciwt:
	dbra	d2,sciwt			; FA7CC0  65536 x dbra after reset
	rts					; FA7CC4

; nolan: PSG port A bit 7 = 1: SCC A to the RS-232 (Serial 2) port.
nolan:
	move.b	#$e,psgsel.w			; FA7CC6  PSG register 14 (port A)
	move.b	psgsel.w,d0			; FA7CCC
	bset	#7,d0				; FA7CD0  bit 7 = 1: SCC A to RS-232
	move.b	#$e,psgsel.w			; FA7CD4
	move.b	d0,psgwr.w			; FA7CDA
	rts					; FA7CDE

; yeslan: PSG port A bit 7 = 0: SCC A to the LAN port.
yeslan:
	move.b	#$e,psgsel.w			; FA7CE0
	move.b	psgsel.w,d0			; FA7CE6
	bclr	#7,d0				; FA7CEA  bit 7 = 0: SCC A to LAN
	move.b	#$e,psgsel.w			; FA7CEE
	move.b	d0,psgwr.w			; FA7CF4
	rts					; FA7CF8

; dporttst: "D port" = TT-MFP (MFP 2) USART loopback, TT only
; Flush RSR/UDR twice; RSR & $CE must be 0 and TSR bit 7 (buffer empty)
; set, else "NOT ABLE TO CLEAR D PORT REGISTERS".  Then bytes 0..255:
; TSR bit 7 within 65536 polls ("Transmitter time out on D port"), RSR
; bit 7 (buffer full) within $1000000 polls ("Port D has no loopback
; connecter"), RSR & $70 = 0 ("RECEIVE STATUS ERROR ON D PORT"), UDR
; equal ("DATA COMPARE ERROR ON D PORT").
; Any error sets erflg1 ($4A7), the SCC B internal loopback flag.
dporttst:
	lea.l	mfp2.w,a0			; FA7CFA
	tst.b	$2a(a0)				; FA7CFE  TT-MFP RSR: flush
	bsr.w	wait				; FA7D02
	tst.b	$2e(a0)				; FA7D06  TT-MFP UDR: flush
	bsr.w	wait				; FA7D0A
	tst.b	$2a(a0)				; FA7D0E
	bsr.w	wait				; FA7D12
	tst.b	$2e(a0)				; FA7D16
	bsr.w	wait				; FA7D1A
	lea.l	dpclrm.l,a5			; FA7D1E  "NOT ABLE TO CLEAR D  PORT REGISTERS"
	move.b	$2a(a0),d1			; FA7D24  TT-MFP RSR
	and.b	#$ce,d1				; FA7D28  BF, OE, B/FS, CIP, SS must be clear
	bne.w	dperr				; FA7D2C
	move.b	$2c(a0),d1			; FA7D30  TT-MFP TSR
	btst	#7,d1				; FA7D34  bit 7: buffer empty
	beq.w	dperr				; FA7D38
	moveq	#0,d1				; FA7D3C
dploop:
	move.b	d1,$2e(a0)			; FA7D3E  TT-MFP UDR: send byte
	moveq	#-1,d7				; FA7D42  65536 polls
dptxwt:
	move.b	$2c(a0),d0			; FA7D44  TT-MFP TSR
	btst	#7,d0				; FA7D48  buffer empty?
	bne.s	dprxwt				; FA7D4C
	dbra	d7,dptxwt			; FA7D4E
	lea.l	dptxtom.l,a5			; FA7D52  "Transmitter time out on D port"
	bra.w	dperr				; FA7D58
dprxwt:
	move.l	#$ffffff,d7			; FA7D5C  $1000000 polls
dprxwt1:
	move.b	$2a(a0),d0			; FA7D62  TT-MFP RSR
	btst	#7,d0				; FA7D66  buffer full?
	bne.s	dprxok				; FA7D6A
	dbra	d7,dprxwt1			; FA7D6C
	lea.l	dpnolpm.l,a5			; FA7D70  "Port D has no loopback connecter"
	bra.w	dperr				; FA7D76
dprxok:
	lea.l	dprxerm.l,a5			; FA7D7A  "RECEIVE STATUS ERROR ON D PORT"
	and.b	#$70,d0				; FA7D80  OE, PE, FE
	bne.w	dperr				; FA7D84
	move.b	$2e(a0),d0			; FA7D88  TT-MFP UDR: received byte
	lea.l	dpcmpm.l,a5			; FA7D8C  "DATA COMPARE ERROR ON D PORT"
	cmp.b	d0,d1				; FA7D92
	bne.w	dperr				; FA7D94
	addi.b	#1,d1				; FA7D98
	bne.s	dploop				; FA7D9C
	rts					; FA7D9E
dperr:
	bsr.w	dspmsg				; FA7DA0
	move.b	#1,erflg1.w			; FA7DA4  erflg1 = 1 (shared with SCC B loopback)
	rts					; FA7DAA

	.data			; $FADB40-$FADF7E

; sccvtb: SCC interrupt vector table, copied to $180+8n (vectors
; $60,$62..$6E), in Z8530 status-low order: B Tx, B ext, B Rx, B spec,
; A Tx, A ext, A Rx, A spec (sccspb used for both specials).
sccvtb:
	dc.l	scctxb				; FADB40
	dc.l	sccstb
	dc.l	sccrxb
	dc.l	sccspb
	dc.l	scctxa
	dc.l	sccsta
	dc.l	sccrxa
	dc.l	sccspb
sccerr:
	dc.l	scctxto				; FADB60
	dc.l	sccrxto
	dc.l	prgerr
	dc.l	prgerr
	dc.l	sccpar
	dc.l	sccovr
	dc.l	sccfrm
	dc.l	scccmp
mcerr:
	dc.l	dtrdcd				; FADB80
	dc.l	dtrdsr
	dc.l	rtscts
	dc.l	prgerr
	dc.l	prgerr
	dc.l	prgerr
	dc.l	prgerr
	dc.l	prgerr
sccdmam:
	dc.l	scctxto				; FADBA0
	dc.l	sccrxto
	dc.l	scdmacnt
	dc.l	sccbe
	dc.l	sccpar
	dc.l	sccovr
	dc.l	sccfrm
	dc.l	scccmp
sccmsg:
	dc.b	'Testing SCC',$d,$a,0		; FADBC0
dmatxm:
	dc.b	'SCC DMA output:',$d,$a,0	; FADBCE
dmarxm:
	dc.b	'SCC DMA input:',$d,$a,0	; FADBE0
scdmacnt:
	dc.b	'Non-zero DMA count',$d,$a,0	; FADBF1
sccbe:
	dc.b	'DMA Bus Error',$d,$a,0		; FADC06
crlfm:
	dc.b	$d,$a,0				; FADC16
prgerr:
	dc.b	'bad index--programming error',$d,$a,0 ; FADC19
scalper:
	dc.b	'SCC A internal loopback: ',$d,$a,0 ; FADC38
scblper:
	dc.b	'SCC B internal loopback: ',$d,$a,0 ; FADC54
asnera:
	dc.b	'Port A async mode: ',$d,$a,0	; FADC70
asnerb:
	dc.b	'Port B async mode: ',$d,$a,0	; FADC86
scctxto:
	dc.b	'Transmitter time-out',$d,$a,0	; FADC9C
sccrxto:
	dc.b	'Receiver time-out',$d,$a,0	; FADCB3
sccovr:
	dc.b	'Overrun',$d,$a,0		; FADCC7
sccfrm:
	dc.b	'Framing error',$d,$a,0		; FADCD1
sccpar:
	dc.b	'Parity error',$d,$a,0		; FADCE1
scccmp:
	dc.b	'Data compare error',$d,$a,0	; FADCF0
mcaerr:
	dc.b	'Port A modem control error: ',0 ; FADD05
mcberr:
	dc.b	'Port B modem control error: ',0 ; FADD22
sccinm:
	dc.b	'SCC interrupt error:',$d,$a,0	; FADD3F
dtrdcd:
	dc.b	'DTR-DCD ',0			; FADD56
dtrdsr:
	dc.b	'DTR-DSR ',0			; FADD5F
rtscts:
	dc.b	'RTS-CTS ',0			; FADD68
nosclpa:
	dc.b	'Port A has no loopback connector',$d,$a,0 ; FADD71
nosclpb:
	dc.b	'Port B has no loopback connector',$d,$a,0 ; FADD94
lanerr:
	dc.b	'LAN has no loopback connector',$d,$a,0 ; FADDB7

; Unreferenced (as in the Falcon).
sccdnm:
	dc.b	'SCC test done',$d,$a,0		; FADDD7
notxi:
	dc.b	'No Tx interrupt',$d,$a,0	; FADDE7
norxi:
	dc.b	'No Rx interrupt',$d,$a,0	; FADDF9
landcd:
	dc.b	'LAN ERROR: DCD IS ACTIVE WITHOUT RTS ON',$d,$a,0 ; FADE0B
landcdn:
	dc.b	'LAN ERROR: RTS IS ACTIVE BUT DCD IS NOT RESPONDING',$d,$a,0 ; FADE35
dpclrm:
	dc.b	'NOT ABLE TO CLEAR D  PORT REGISTERS',$d,$a,0 ; FADE6A
dptxtom:
	dc.b	'Transmitter time out on D port',$d,$a,0 ; FADE90
dpnolpm:
	dc.b	'Port D has no loopback connecter',$d,$a,0 ; FADEB1
dprxerm:
	dc.b	'RECEIVE STATUS ERROR ON D PORT',$d,$a,0 ; FADED4
dpcmpm:
	dc.b	'DATA COMPARE ERROR ON D PORT',$d,$a,0 ; FADEF5

; SCC init tables, (register, value) pairs.  scctbl:
; 4,$44 x16, 1 stop, no parity | 3,$C0 Rx 8 bit off | 5,$60 Tx 8 bit off
; 9,0 | 10,0 NRZ | 11,$50 Rx/Tx clock = BRG, TRxC input
; 12,24 / 13,0 TC 24 = 9600 baud at PCLK 8 MHz | 14,2 BRG src PCLK
; 14,3 BRG on | 3,$C1 Rx on | 5,$68 Tx on | 15,0
scctbl:
	dc.b	4,'D',3,$c0,5,'`',9,0,$a,0,$b,'P',$c ; FADF14
	dc.b	$18,$d,0,$e,2,$e,3,3,$c1,5,'h',$f
	dc.b	0

; scctbl1: as scctbl but WR5=$70/$78: send break.
scctbl1:
	dc.b	4,'D',3,$c0,5,'p',9,0,$a,0,$b,'P',$c ; FADF2E
	dc.b	$18,$d,0,$e,2,$e,3,3,$c1,5,'x',$f
	dc.b	0

; scctbl2: as scctbl but WR5=$E2/$EA: DTR and RTS on.
scctbl2:
	dc.b	4,'D',3,$c0,5,$e2,9,0,$a,0,$b,'P',$c ; FADF48
	dc.b	$18,$d,0,$e,2,$e,3,3,$c1,5,$ea,$f
	dc.b	0

; scctbl3: scctbl with WR1=$40 (W/REQ = DMA request, not enabled).
scctbl3:
	dc.b	4,'D',1,'@',3,$c0,5,'`',9,0,$a,0 ; FADF62
	dc.b	$b,'P',$c,$18,$d,0,$e,2,$e,3,3,$c1
	dc.b	5,'h',$f,0

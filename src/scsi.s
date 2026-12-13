;----------------------------------------------------------------------------
; scsi.s : I: SCSI bus test (NCR 5380 + SCSI DMA)
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; Menu 'I'.  Non-destructive read/write test of SCSI targets 0 and 1.
; Needs two targets: ID 0 (ST RAM, expansion ST RAM, TT RAM) and ID 1 (ST
; RAM).  Each pass, per buffer pair scsibuf/scsibuf1 (scsiseq):
;   PIO: READ(6) blk 0 x1 -> buf, WRITE(6) it back, READ(6) -> buf1, cmp 512
;        READ(10) blk 0 x64 -> buf, WRITE(10) back, READ(10) -> buf1, cmp 32K
;   DMA: same three 32 KB transfers with the TT SCSI DMA, cmp 32K -> 'Pass'
; Buffers: ST $8000/$20000; expansion ST $208000/$220000 (only if
; topram <> $200000); TT RAM $1208000/$1220000 (only if TT-RAM top <>
; $1000000).  Sentinel $18010000 at buf-4, buf1+$200 and buf1+$8000.
; 5380 accessed as bytes at EVEN addresses $00FF8780-$00FF878E.
; DMA completion is not polled: fixed delay (wait100), then MFP2 GPIP
; bits 7/5 and SCSI-DMA control bits 7/6 are checked once.
; See docs/modules/scsi.md for the register-level account.

	.include	"hdr.s"

	.globl	scsitst
	.extern	ascii_out,dspmsg,dsppf,dspspc,dspwrd,falmsg
	.extern	pasmsg,wait

	.text			; $FA4E9C-$FA592A

; scsitst: I - SCSI test (menu entry; also TOS entry $FA0036)
; in : -     out: -  (result shown with dsppf: 'Pass' or 'Fail at cycle')
; 1. target 0, ST RAM buffers $8000/$20000: resetSCSI, READ(6) + PIO read
;    with status ignored (absorbs UNIT ATTENTION after the bus reset),
;    then scsiseq.  Selection failure here ends the whole test.
; 2. if topram <> $200000: expansion ST RAM $208000/$220000, scsiseq
; 3. if TT-RAM top <> $1000000: TT RAM $1208000/$1220000, scsiseq
; 4. target 1, ST RAM: as step 1, falling into scsiseq (its rts ends it).
; Failures inside scsiseq do NOT stop steps 2-4.
; d6 = target ID bit used by selSCSI (1 = ID 0, 2 = ID 1).
scsitst:
	move.l	#$8000,scsibuf.w		; FA4E9C  scsibuf: ST RAM $8000
	move.l	#$20000,scsibuf1.w		; FA4EA4  scsibuf1: ST RAM $20000
	lea.l	scsi0msg.l,a5			; FA4EAC
	bsr.w	dspmsg				; FA4EB2
	movea.l	scsibuf.w,a0			; FA4EB6
	movea.l	scsibuf1.w,a1			; FA4EBA
	move.b	#1,d6				; FA4EBE  d6 = target ID bit: ID 0
	move.l	#$18010000,-4(a0)		; FA4EC2  sentinel below buf (underrun)
	move.l	#$18010000,(a1,a0.l)		; FA4ECA  sentinel at buf1+$8000 (32K overrun)
	move.l	#$18010000,$200(a1)		; FA4ED2  sentinel at buf1+$200 (512 B overrun)
	bsr.w	resetSCSI			; FA4EDA  reset SCSI bus and DMA
	bsr.w	rdshort				; FA4EDE
	bmi.w	scsi_no				; FA4EE2  no target 0: end the test
	movea.l	scsibuf.w,a1			; FA4EE6
	bsr.w	rdprg_nc			; FA4EEA  PIO read, status ignored (UNIT ATTN)
	bsr.w	scsiseq				; FA4EEE
	move.l	#$200000,d0			; FA4EF2
	cmp.l	topram.w,d0			; FA4EF8  topram = 2 MB? then no expansion ST
	beq.w	scsi_ttr			; FA4EFC

; scsi_xst: expansion ST RAM pass (ST RAM larger than 2 MB)
scsi_xst:
	move.l	#$208000,scsibuf.w		; FA4F00  expansion ST RAM buffer
	move.l	#$220000,scsibuf1.w		; FA4F08  expansion ST RAM compare buffer
	lea.l	scsixmsg.l,a5			; FA4F10
	bsr.w	dspmsg				; FA4F16
	movea.l	scsibuf.w,a0			; FA4F1A
	movea.l	scsibuf1.w,a1			; FA4F1E
	move.b	#1,d6				; FA4F22
	move.l	#$18010000,-4(a0)		; FA4F26
	movea.l	#$8000,a0			; FA4F2E  a0 = 32K offset for the sentinel
	move.l	#$18010000,(a1,a0.l)		; FA4F34
	move.l	#$18010000,$200(a1)		; FA4F3C
	bsr.w	scsiseq				; FA4F44

; scsi_ttr: TT RAM pass (TT RAM present: top <> $1000000)
scsi_ttr:
	move.l	#$1000000,d0			; FA4F48
	cmp.l	ttramtop.w,d0			; FA4F4E  TT-RAM top = $1000000? then none
	beq.w	scsi_drv1			; FA4F52
	move.l	#$1208000,scsibuf.w		; FA4F56  TT RAM buffer
	move.l	#$1220000,scsibuf1.w		; FA4F5E  TT RAM compare buffer
	lea.l	scsittmsg.l,a5			; FA4F66
	bsr.w	dspmsg				; FA4F6C
	movea.l	scsibuf.w,a0			; FA4F70
	movea.l	scsibuf1.w,a1			; FA4F74
	move.b	#1,d6				; FA4F78
	move.l	#$18010000,-4(a0)		; FA4F7C
	movea.l	#$8000,a0			; FA4F84
	move.l	#$18010000,(a1,a0.l)		; FA4F8A
	move.l	#$18010000,$200(a1)		; FA4F92
	bsr.w	scsiseq				; FA4F9A

; scsi_drv1: SCSI target 1, on-board ST RAM
scsi_drv1:
	move.l	#$8000,scsibuf.w		; FA4F9E
	move.l	#$20000,scsibuf1.w		; FA4FA6
	lea.l	scsi1msg.l,a5			; FA4FAE
	bsr.w	dspmsg				; FA4FB4
	movea.l	scsibuf.w,a0			; FA4FB8
	movea.l	scsibuf1.w,a1			; FA4FBC
	move.b	#2,d6				; FA4FC0  d6 = target ID bit: ID 1
	move.l	#$18010000,-4(a0)		; FA4FC4
	move.l	#$18010000,(a1,a0.l)		; FA4FCC
	move.l	#$18010000,$200(a1)		; FA4FD4
	bsr.w	resetSCSI			; FA4FDC
	bsr.w	rdshort				; FA4FE0
	bmi.w	scsi_no				; FA4FE4  no target 1: end the test
	movea.l	scsibuf.w,a1			; FA4FE8
	bsr.w	rdprg_nc			; FA4FEC  falls into scsiseq

; scsiseq: one PIO + DMA pass over the buffers in scsibuf/scsibuf1
; Sentinels must already be in place.  Stops at the first error (the
; error routine has printed the message and 'Fail at cycle').
; PIO:  READ(6)  blk0 x1  -> buf  (rdprg)   WRITE(6)  buf  (wrtprg)
;       READ(6)  blk0 x1  -> buf1 (rdprg)   scsi_ck   512 B
;       READ(10) blk0 x64 -> buf  (rdprg)   WRITE(10) buf  (wrtprg)
;       READ(10) blk0 x64 -> buf1 (rdprg)   scsi_ck1  32 KB
; DMA:  dmaset buf,  READ(10)  -> rddma
;       dmaset buf,  WRITE(10) -> wrtdma
;       dmaset buf1, READ(10)  -> rddma     scsi_ck1  -> Pass / scsicdma
scsiseq:
	bsr.w	rdshort				; FA4FF0
	bmi.w	scsi_no				; FA4FF4  selection failed
	movea.l	scsibuf.w,a1			; FA4FF8
	bsr.w	rdprg				; FA4FFC
	bne.w	scsi_no				; FA5000  bad SCSI status
	bsr.w	wrtshort			; FA5004
	bmi.w	scsi_no				; FA5008
	movea.l	scsibuf.w,a1			; FA500C
	bsr.w	wrtprg				; FA5010
	bne.w	scsi_no				; FA5014
	bsr.w	rdshort				; FA5018
	bmi.w	scsi_no				; FA501C
	movea.l	scsibuf1.w,a1			; FA5020
	bsr.w	rdprg				; FA5024
	bne.w	scsi_no				; FA5028
	bsr.w	scsi_ck				; FA502C
	bne.w	scsi_prgerr			; FA5030  512-byte PIO compare failed
	bsr.w	rdlong				; FA5034
	bmi.w	scsi_no				; FA5038
	movea.l	scsibuf.w,a1			; FA503C
	bsr.w	rdprg				; FA5040
	bne.w	scsi_no				; FA5044
	bsr.w	wrtlong				; FA5048
	bmi.w	scsi_no				; FA504C
	movea.l	scsibuf.w,a1			; FA5050
	bsr.w	wrtprg				; FA5054
	bne.w	scsi_no				; FA5058
	bsr.w	rdlong				; FA505C
	bmi.w	scsi_no				; FA5060
	movea.l	scsibuf1.w,a1			; FA5064
	bsr.w	rdprg				; FA5068
	bne.w	scsi_no				; FA506C
	bsr.w	scsi_ck1			; FA5070
	bne.w	scsi_prgerr			; FA5074  32 KB PIO compare failed
	bsr.w	dmaset_r0			; FA5078
	bsr.w	rdlong				; FA507C
	bmi.w	scsi_no				; FA5080
	bsr.w	rddma				; FA5084
	bmi.w	scsi_no				; FA5088
	bne.w	scsi_no				; FA508C  DMA error or bad status
	bsr.w	dmaset_w0			; FA5090
	bsr.w	wrtlong				; FA5094
	bmi.w	scsi_no				; FA5098
	bsr.w	wrtdma				; FA509C
	bmi.w	scsi_no				; FA50A0
	bne.w	scsi_no				; FA50A4
	bsr.w	dmaset_r1			; FA50A8
	bsr.w	rdlong				; FA50AC
	bmi.w	scsi_no				; FA50B0
	bsr.w	rddma				; FA50B4
	bmi.w	scsi_no				; FA50B8
	bne.w	scsi_no				; FA50BC
	bsr.w	scsi_ck1			; FA50C0  32 KB DMA compare
	beq.s	scsinorm			; FA50C4
	bsr.w	scsicdma			; FA50C6
	bra.s	scsi_no				; FA50CA
scsi_prgerr:
	bsr.w	scsicprg			; FA50CC
scsi_no:
	rts					; FA50D0
scsinorm:
	movea.l	#pasmsg,a5			; FA50D2
	bsr.w	dsppf				; FA50D8
	rts					; FA50DC

; rdlong: select, then READ(10) ($28) block 0, 64 blocks (32 KB)
; out: N set if selection failed
rdlong:
	bsr.w	selSCSI				; FA50DE
	bmi.w	scsinot				; FA50E2
	move.b	#$28,d0				; FA50E6  READ(10)
	clr.l	d1				; FA50EA
	move.w	#$40,d2				; FA50EC  64 blocks = 32 KB
	bsr.w	send10				; FA50F0
scsinot:
	rts					; FA50F4

; wrtlong: select, then WRITE(10) ($2A) block 0, 64 blocks
wrtlong:
	bsr.w	selSCSI				; FA50F6
	bmi.s	scsinot				; FA50FA
	move.b	#$2a,d0				; FA50FC  WRITE(10)
	clr.l	d1				; FA5100
	move.w	#$40,d2				; FA5102
	bsr.w	send10				; FA5106
	rts					; FA510A

; rdshort: select, then READ(6) ($08) block 0, 1 block (512 B)
rdshort:
	bsr.w	selSCSI				; FA510C
	bmi.s	scsinot				; FA5110
	move.b	#8,d0				; FA5112  READ(6)
	clr.w	d1				; FA5116
	move.b	#1,d2				; FA5118  1 block
	bsr.w	send6				; FA511C
	rts					; FA5120

; wrtshort: select, then WRITE(6) ($0A) block 0, 1 block
wrtshort:
	bsr.w	selSCSI				; FA5122
	bmi.s	scsinot				; FA5126
	move.b	#$a,d0				; FA5128  WRITE(6)
	clr.w	d1				; FA512C
	move.b	#1,d2				; FA512E
	bsr.w	send6				; FA5132
	rts					; FA5136

; dmaset_r0 / dmaset_w0 / dmaset_r1: load SCSI DMA address
; (scsibuf or scsibuf1) and byte count $8000.  Done BEFORE selection.
dmaset_r0:
	move.l	scsibuf.w,d0			; FA5138
	move.l	#$8000,d1			; FA513C  count 32 KB
	bsr.w	setadma				; FA5142
	rts					; FA5146
dmaset_w0:
	move.l	scsibuf.w,d0			; FA5148
	move.l	#$8000,d1			; FA514C
	bsr.w	setadma				; FA5152
	rts					; FA5156
dmaset_r1:
	move.l	scsibuf1.w,d0			; FA5158
	move.l	#$8000,d1			; FA515C
	bsr.w	setadma				; FA5162
	rts					; FA5166

; scsi_ck: compare 512 bytes buf1 vs buf after checking the
; sentinels at buf-4 and buf1+$200.   out: Z set = OK
scsi_ck:
	movea.l	scsibuf.w,a0			; FA5168
	movea.l	scsibuf1.w,a1			; FA516C
	cmpi.l	#$18010000,-4(a0)		; FA5170  underrun sentinel intact?
	bne.s	sc_ck2				; FA5178
	cmpi.l	#$18010000,$200(a1)		; FA517A  512-byte overrun sentinel intact?
	bne.s	sc_ck2				; FA5182
	movea.l	scsibuf1.w,a0			; FA5184
	movea.l	scsibuf.w,a1			; FA5188
	move.w	#$1ff,d0			; FA518C
sci_ck1:
	cmpm.b	(a0)+,(a1)+			; FA5190
	bne.w	sci_ck2				; FA5192
	dbra	d0,sci_ck1			; FA5196
sci_ck2:
	rts					; FA519A

; scsi_ck1: compare 32 KB buf1 vs buf after checking the sentinels
; at buf-4 and buf1+$8000.   out: Z set = OK
scsi_ck1:
	movea.l	scsibuf.w,a0			; FA519C
	movea.l	scsibuf1.w,a1			; FA51A0
	cmpi.l	#$18010000,-4(a0)		; FA51A4  underrun sentinel intact?
	bne.s	sc_ck2				; FA51AC
	movea.l	#$8000,a0			; FA51AE
	cmpi.l	#$18010000,(a1,a0.l)		; FA51B4  32K overrun sentinel intact?
	bne.s	sc_ck2				; FA51BC
	movea.l	scsibuf1.w,a0			; FA51BE
	movea.l	scsibuf.w,a1			; FA51C2
	move.w	#$7fff,d0			; FA51C6
sc_ck1:
	cmpm.b	(a0)+,(a1)+			; FA51CA
	bne.w	sc_ck2				; FA51CC
	dbra	d0,sc_ck1			; FA51D0
sc_ck2:
	rts					; FA51D4

; send10: send a 10-byte CDB by programmed I/O
; in : d0.b = opcode, d1.l = LBA, d2.w = block count
; TCR=2 (C/D: command phase), ICR=1 (assert data bus).  Each byte:
; wait REQ (bus status b5) = 1, write data, ICR |= $11 (ACK), wait REQ = 0,
; ICR &= $EF.  No time-outs and no phase check.
; CDB: op, 0, LBA3..LBA0, 0, count hi, count lo, 0
send10:
	move.b	#2,scsitcr.l			; FA51D6  TCR: C/D = command phase
	move.b	#1,scsiicr.l			; FA51DE  ICR: assert data bus
LFA51E6:
	btst	#5,scsiids.l			; FA51E6  bus status b5: REQ?
	beq.s	LFA51E6				; FA51EE
	move.b	d0,scsidat.l			; FA51F0  CDB byte 0: opcode
	ori.b	#$11,scsiicr.l			; FA51F6  ICR: ACK + data bus
LFA51FE:
	btst	#5,scsiids.l			; FA51FE  wait REQ released
	bne.s	LFA51FE				; FA5206
	andi.b	#$ef,scsiicr.l			; FA5208  ICR: drop ACK
LFA5210:
	btst	#5,scsiids.l			; FA5210
	beq.s	LFA5210				; FA5218
	move.b	#0,scsidat.l			; FA521A  CDB byte 1: 0
	ori.b	#$11,scsiicr.l			; FA5222
LFA522A:
	btst	#5,scsiids.l			; FA522A
	bne.s	LFA522A				; FA5232
	andi.b	#$ef,scsiicr.l			; FA5234
	rol.l	#8,d1				; FA523C
LFA523E:
	btst	#5,scsiids.l			; FA523E
	beq.s	LFA523E				; FA5246
	move.b	d1,scsidat.l			; FA5248  CDB bytes 2-5: LBA, MSB first
	ori.b	#$11,scsiicr.l			; FA524E
LFA5256:
	btst	#5,scsiids.l			; FA5256
	bne.s	LFA5256				; FA525E
	andi.b	#$ef,scsiicr.l			; FA5260
	rol.l	#8,d1				; FA5268
LFA526A:
	btst	#5,scsiids.l			; FA526A
	beq.s	LFA526A				; FA5272
	move.b	d1,scsidat.l			; FA5274
	ori.b	#$11,scsiicr.l			; FA527A
LFA5282:
	btst	#5,scsiids.l			; FA5282
	bne.s	LFA5282				; FA528A
	andi.b	#$ef,scsiicr.l			; FA528C
	rol.l	#8,d1				; FA5294
LFA5296:
	btst	#5,scsiids.l			; FA5296
	beq.s	LFA5296				; FA529E
	move.b	d1,scsidat.l			; FA52A0
	ori.b	#$11,scsiicr.l			; FA52A6
LFA52AE:
	btst	#5,scsiids.l			; FA52AE
	bne.s	LFA52AE				; FA52B6
	andi.b	#$ef,scsiicr.l			; FA52B8
	rol.l	#8,d1				; FA52C0
LFA52C2:
	btst	#5,scsiids.l			; FA52C2
	beq.s	LFA52C2				; FA52CA
	move.b	d1,scsidat.l			; FA52CC
	ori.b	#$11,scsiicr.l			; FA52D2
LFA52DA:
	btst	#5,scsiids.l			; FA52DA
	bne.s	LFA52DA				; FA52E2
	andi.b	#$ef,scsiicr.l			; FA52E4
LFA52EC:
	btst	#5,scsiids.l			; FA52EC
	beq.s	LFA52EC				; FA52F4
	move.b	#0,scsidat.l			; FA52F6  CDB byte 6: 0
	ori.b	#$11,scsiicr.l			; FA52FE
LFA5306:
	btst	#5,scsiids.l			; FA5306
	bne.s	LFA5306				; FA530E
	andi.b	#$ef,scsiicr.l			; FA5310
	rol.w	#8,d2				; FA5318
LFA531A:
	btst	#5,scsiids.l			; FA531A
	beq.s	LFA531A				; FA5322
	move.b	d2,scsidat.l			; FA5324  CDB byte 7: count hi
	ori.b	#$11,scsiicr.l			; FA532A
LFA5332:
	btst	#5,scsiids.l			; FA5332
	bne.s	LFA5332				; FA533A
	andi.b	#$ef,scsiicr.l			; FA533C
	rol.w	#8,d2				; FA5344
LFA5346:
	btst	#5,scsiids.l			; FA5346
	beq.s	LFA5346				; FA534E
	move.b	d2,scsidat.l			; FA5350  CDB byte 8: count lo
	ori.b	#$11,scsiicr.l			; FA5356
LFA535E:
	btst	#5,scsiids.l			; FA535E
	bne.s	LFA535E				; FA5366
	andi.b	#$ef,scsiicr.l			; FA5368
LFA5370:
	btst	#5,scsiids.l			; FA5370
	beq.s	LFA5370				; FA5378
	move.b	#0,scsidat.l			; FA537A  CDB byte 9: control 0
	ori.b	#$11,scsiicr.l			; FA5382
LFA538A:
	btst	#5,scsiids.l			; FA538A
	bne.s	LFA538A				; FA5392
	andi.b	#$ef,scsiicr.l			; FA5394
	rts					; FA539C

; send6: send a 6-byte CDB by programmed I/O
; in : d0.b = opcode, d1.w = block, d2.b = count
; Same handshake as send10.  CDB: op, 0, blk hi, blk lo, count, 0
send6:
	move.b	#2,scsitcr.l			; FA539E  TCR: C/D = command phase
	move.b	#1,scsiicr.l			; FA53A6  ICR: assert data bus
LFA53AE:
	btst	#5,scsiids.l			; FA53AE
	beq.s	LFA53AE				; FA53B6
	move.b	d0,scsidat.l			; FA53B8  CDB byte 0: opcode
	ori.b	#$11,scsiicr.l			; FA53BE
LFA53C6:
	btst	#5,scsiids.l			; FA53C6
	bne.s	LFA53C6				; FA53CE
	andi.b	#$ef,scsiicr.l			; FA53D0
LFA53D8:
	btst	#5,scsiids.l			; FA53D8
	beq.s	LFA53D8				; FA53E0
	move.b	#0,scsidat.l			; FA53E2  CDB byte 1: 0
	ori.b	#$11,scsiicr.l			; FA53EA
LFA53F2:
	btst	#5,scsiids.l			; FA53F2
	bne.s	LFA53F2				; FA53FA
	andi.b	#$ef,scsiicr.l			; FA53FC
	rol.w	#8,d1				; FA5404
LFA5406:
	btst	#5,scsiids.l			; FA5406
	beq.s	LFA5406				; FA540E
	move.b	d1,scsidat.l			; FA5410  CDB byte 2: block hi
	ori.b	#$11,scsiicr.l			; FA5416
LFA541E:
	btst	#5,scsiids.l			; FA541E
	bne.s	LFA541E				; FA5426
	andi.b	#$ef,scsiicr.l			; FA5428
	rol.w	#8,d1				; FA5430
LFA5432:
	btst	#5,scsiids.l			; FA5432
	beq.s	LFA5432				; FA543A
	move.b	d1,scsidat.l			; FA543C  CDB byte 3: block lo
	ori.b	#$11,scsiicr.l			; FA5442
LFA544A:
	btst	#5,scsiids.l			; FA544A
	bne.s	LFA544A				; FA5452
	andi.b	#$ef,scsiicr.l			; FA5454
LFA545C:
	btst	#5,scsiids.l			; FA545C
	beq.s	LFA545C				; FA5464
	move.b	d2,scsidat.l			; FA5466  CDB byte 4: block count
	ori.b	#$11,scsiicr.l			; FA546C
LFA5474:
	btst	#5,scsiids.l			; FA5474
	bne.s	LFA5474				; FA547C
	andi.b	#$ef,scsiicr.l			; FA547E
LFA5486:
	btst	#5,scsiids.l			; FA5486
	beq.s	LFA5486				; FA548E
	move.b	#0,scsidat.l			; FA5490  CDB byte 5: control 0
	ori.b	#$11,scsiicr.l			; FA5498
LFA54A0:
	btst	#5,scsiids.l			; FA54A0
	bne.s	LFA54A0				; FA54A8
	andi.b	#$ef,scsiicr.l			; FA54AA
	rts					; FA54B2

; wrtprg: programmed-I/O DATA OUT until the target leaves the phase
; in : a1 = buffer.  TCR=0, read reg 7 (reset IRQ/parity).  Per byte: wait
; REQ, if phase mismatch (bus&status b3 = 0) go to scsistat, else write
; data, set ACK, wait REQ = 0, clear ACK.  No byte count, no time-out.
; out: via scsistat: d0 = SCSI status, Z set when 0
wrtprg:
	movea.l	#scsidat,a0			; FA54B4  a0 = 5380 base ($00FF8780)
	move.b	#0,6(a0)			; FA54BA  TCR = 0: DATA OUT phase
	move.b	$e(a0),d0			; FA54C0  read reg 7: reset IRQ/parity
wrtprg1:
	btst	#5,8(a0)			; FA54C4  bus status b5: REQ?
	beq.s	wrtprg1				; FA54CA
	btst	#3,$a(a0)			; FA54CC  bus&status b3: phase match?
	beq.w	scsistat			; FA54D2
	move.b	(a1)+,(a0)			; FA54D6  output data
	bset	#4,2(a0)			; FA54D8  ICR b4: assert ACK
LFA54DE:
	btst	#5,8(a0)			; FA54DE  wait REQ released
	bne.s	LFA54DE				; FA54E4
	bclr	#4,2(a0)			; FA54E6  drop ACK
	bra.s	wrtprg1				; FA54EC

; rdprg: programmed-I/O DATA IN until the target leaves the phase
; in : a1 = buffer.  TCR=1 (I/O).  As wrtprg but reads the data register.
; out: via scsistat: d0 = SCSI status, Z set when 0
rdprg:
	movea.l	#scsidat,a0			; FA54EE  a0 = 5380 base ($00FF8780)
	move.b	#1,6(a0)			; FA54F4  TCR = 1: I/O = DATA IN phase
	move.b	$e(a0),d0			; FA54FA  read reg 7: reset IRQ/parity
rdprg1:
	btst	#5,8(a0)			; FA54FE  bus status b5: REQ?
	beq.s	rdprg1				; FA5504
	btst	#3,$a(a0)			; FA5506  bus&status b3: phase match?
	beq.w	scsistat			; FA550C
	move.b	(a0),(a1)+			; FA5510  current SCSI data
	bset	#4,2(a0)			; FA5512  ICR b4: assert ACK
LFA5518:
	btst	#5,8(a0)			; FA5518  wait REQ released
	bne.s	LFA5518				; FA551E
	bclr	#4,2(a0)			; FA5520  drop ACK
	bra.s	rdprg1				; FA5526

; rdprg_nc: as rdprg but ends in scsistat_nc (status not checked).
; Used once per target after the bus reset.
rdprg_nc:
	movea.l	#scsidat,a0			; FA5528  a0 = 5380 base ($00FF8780)
	move.b	#1,6(a0)			; FA552E  TCR = 1: DATA IN phase
	move.b	$e(a0),d0			; FA5534  read reg 7: reset IRQ/parity
rdprg_nc1:
	btst	#5,8(a0)			; FA5538
	beq.s	rdprg_nc1			; FA553E
	btst	#3,$a(a0)			; FA5540  phase changed: status, unchecked
	beq.w	scsistat_nc			; FA5546
	move.b	(a0),(a1)+			; FA554A
	bset	#4,2(a0)			; FA554C
LFA5552:
	btst	#5,8(a0)			; FA5552
	bne.s	LFA5552				; FA5558
	bclr	#4,2(a0)			; FA555A
	bra.s	rdprg_nc1			; FA5560

; rddma: start a DMA read (target -> memory) and check it
; DMA address/count are already loaded, the READ CDB already sent.
; ICR=0, TCR=1 (DATA IN), read reg 7, MODE=2 (DMA mode),
; write reg 7 (start DMA initiator receive), DMA ctl=0, then =2 (enable,
; direction in), scsiwait.
rddma:
	move.b	#0,scsiicr.l			; FA5562  ICR = 0: release data bus
	move.b	#1,scsitcr.l			; FA556A  TCR = 1: DATA IN phase
	move.b	scsiirx.l,d0			; FA5572  read reg 7: reset IRQ/parity
	move.b	#2,scsimod.l			; FA5578  MODE = 2: DMA mode
	move.b	#0,scsiirx.l			; FA5580  write reg 7: start DMA initiator rx
	move.w	#0,sdmactl.w			; FA5588  DMA ctl: disabled, direction in
	move.w	#2,sdmactl.w			; FA558E  DMA ctl: enable, direction in
	bsr.w	scsiwait			; FA5594
	rts					; FA5598

; wrtdma: start a DMA write (memory -> target) and check it
; TCR=0 (DATA OUT), read reg 7, MODE=2, write reg 5 (start DMA send),
; DMA ctl=1 (direction out), then =3 (enable + out), scsiwait.
; ICR keeps $01 (assert data bus) from the CDB.
wrtdma:
	move.b	#0,scsitcr.l			; FA559A  TCR = 0: DATA OUT phase
	move.b	scsiirx.l,d0			; FA55A2  read reg 7: reset IRQ/parity
	move.b	#2,scsimod.l			; FA55A8  MODE = 2: DMA mode
	move.b	#0,scsidma.l			; FA55B0  write reg 5: start DMA send
	move.w	#1,sdmactl.w			; FA55B8  DMA ctl: disabled, direction out
	move.w	#3,sdmactl.w			; FA55BE  DMA ctl: enable, direction out
	bsr.w	scsiwait			; FA55C4
	rts					; FA55C8

; scsiwait: wait for the DMA and judge the result (no polling)
; Waits wait100, then samples MFP2 GPIP (d1) and DMA control (d0) ONCE:
;   ctl b7 = 1                     -> BUS ERROR
;   GPIP b7=1 b5=0 ctl b6=1        -> OK if a 2nd ctl read has b6 = 0
;                                     (else 'HAS NOT CLEARED COUNT ZERO')
;   GPIP b7=1 b5=0 ctl b6=0        -> NOT COUNTED TO ZERO, BOTH
;   GPIP b7=1 b5=1 ctl b6=1 / 0    -> ZERO COUNT, SCSI / NOT ZERO, SCSI
;   GPIP b7=0 b5=0 ctl b6=1 / 0    -> ZERO COUNT, NO INTS / NOT RESPONDING
;   GPIP b7=0 b5=1 ctl b6=1 / 0    -> ZERO COUNT, DMAC / NOT ZERO, DMAC
; OK path: read reg 7, DMA ctl=0, MODE=0, ICR=0, then scsistat.
; out: d0 = status (Z set when 0) or negative after an error message
scsiwait:
	bsr.w	wait100				; FA55CA  fixed delay; no completion polling
	move.b	mfp2.w,d1			; FA55CE  MFP2 GPIP: b7 5380 IRQ, b5 DMAC IRQ
	move.w	sdmactl.w,d0			; FA55D2  DMA control: b7 bus error, b6 cnt 0
	btst	#7,d0				; FA55D6  DMA bus error?
	bne.w	LFA5658				; FA55DA
	btst	#7,d1				; FA55DE  GPIP b7 (5380 IRQ line)
	beq.s	sw_s0				; FA55E2
	btst	#5,d1				; FA55E4  GPIP b5 (DMAC IRQ line)
	bne.s	sw_s1d1				; FA55E8
	btst	#6,d0				; FA55EA  count zero?
	beq.s	LFA5654				; FA55EE
sw_ok:
	move.w	sdmactl.w,d0			; FA55F0  read DMA control again
	btst	#6,d0				; FA55F4  count-zero must have cleared
	bne.s	LFA565C				; FA55F8
	move.b	scsiirx.l,d0			; FA55FA  read reg 7: reset 5380 IRQ
	move.w	#0,sdmactl.w			; FA5600  DMA ctl = 0
	move.b	#0,scsimod.l			; FA5606  MODE = 0: DMA mode off
	move.b	#0,scsiicr.l			; FA560E  ICR = 0
	bsr.w	scsistat			; FA5616  STATUS + MESSAGE IN
	rts					; FA561A
sw_s1d1:
	btst	#6,d0				; FA561C
	beq.s	LFA5650				; FA5620
	bra.w	sce_zcscsi			; FA5622
sw_s0:
	btst	#5,d1				; FA5626
	bne.s	sw_s0d1				; FA562A
	btst	#6,d0				; FA562C
	beq.s	LFA564C				; FA5630
	bra.w	LFA5644				; FA5632
sw_s0d1:
	btst	#6,d0				; FA5636
	beq.s	LFA5648				; FA563A
	bra.w	LFA5640				; FA563C
LFA5640:
	bra.w	sce_zcdmac			; FA5640
LFA5644:
	bra.w	sce_zcnoint			; FA5644
LFA5648:
	bra.w	sce_nzdmac			; FA5648
LFA564C:
	bra.w	scsilock			; FA564C
LFA5650:
	bra.w	sce_nzscsi			; FA5650
LFA5654:
	bra.w	sce_nzboth			; FA5654
LFA5658:
	bra.w	sce_buserr			; FA5658
LFA565C:
	bra.w	sce_nzclr			; FA565C

; resetSCSI: DMA ctl = 0, assert SCSI RST (ICR=$80) for wait100,
; release, then wait400 for the targets to recover
resetSCSI:
	move.w	#0,sdmactl.w			; FA5660  DMA ctl = 0
	move.b	#$80,scsiicr.l			; FA5666  ICR b7: assert SCSI RST
	bsr.w	wait100				; FA566E
	move.b	#0,scsiicr.l			; FA5672  release RST
	bsr.w	wait400				; FA567A
	rts					; FA567E

; wait100: 100 x wait (SFA0810, 1000-pass loop).  Atari nominal
; 250 ms; real time depends on CPU speed and cache.  d0 destroyed.
wait100:
	moveq	#99,d0				; FA5680  100 x wait
wait10a:
	bsr.w	wait				; FA5682
	dbra	d0,wait10a			; FA5686
	rts					; FA568A

; wait400: 4 x wait100.  d0, d1 destroyed.
wait400:
	moveq	#3,d1				; FA568C  4 x wait100
wait40a:
	bsr.s	wait100				; FA568E
	dbra	d1,wait40a			; FA5690
	rts					; FA5694

; selSCSI: arbitrate (own ID bit 6) and select the target in d6
; in : d6.b = target ID bit (1 or 2)
; 1. wait until bus status BSY (b6) = 0 (no time-out)
; 2. select enable reg = 0; output data |= $40; MODE |= 1 (arbitrate)
; 3. wait ICR b6 (AIP) = 1 (no time-out), 2 nops, if ICR b5 (LA) retry
; 4. TCR=0, output data |= d6, ICR=$0D (BSY+SEL+data bus), MODE &= $FE,
;    ICR &= $F7 (release BSY), 2 nops
; 5. up to 100 x (BSY test twice, wait): target BSY -> ICR=0, d0=0
;    time-out -> scsistop ('CANNOT SELECT SCSI DISK'), N set
; No ATN, so no IDENTIFY message: the target goes to COMMAND phase.
selSCSI:
	btst	#6,scsiids.l			; FA5696  bus status b6: BSY? (no time-out)
	bne.s	selSCSI				; FA569E
	move.b	#0,scsiids.l			; FA56A0  select enable = 0: no select IRQ
	bset	#6,scsidat.l			; FA56A8  own ID: data bit 6 (ID 6)
	bset	#0,scsimod.l			; FA56B0  MODE b0: start arbitration
sel_aip:
	btst	#6,scsiicr.l			; FA56B8  ICR b6: arbitration in progress?
	beq.s	sel_aip				; FA56C0
	nop					; FA56C2
	nop					; FA56C4
	btst	#5,scsiicr.l			; FA56C6  ICR b5: lost arbitration -> retry
	bne.s	selSCSI				; FA56CE
	move.b	#0,scsitcr.l			; FA56D0  TCR = 0
	or.b	d6,scsidat.l			; FA56D8  add target ID bit to data
	move.b	#$d,scsiicr.l			; FA56DE  ICR: BSY + SEL + assert data bus
	andi.b	#$fe,scsimod.l			; FA56E6  MODE: stop arbitrating
	andi.b	#$f7,scsiicr.l			; FA56EE  ICR: release BSY
	nop					; FA56F6
	nop					; FA56F8
	moveq	#99,d0				; FA56FA  time-out: 100 x wait
sel_bsy:
	btst	#6,scsiids.l			; FA56FC  target answers with BSY?
	bne.s	sel_ok				; FA5704
	btst	#6,scsiids.l			; FA5706
	bne.s	sel_ok				; FA570E
	bsr.w	wait				; FA5710
	dbra	d0,sel_bsy			; FA5714
	bra.w	scsistop			; FA5718  time-out: CANNOT SELECT
sel_ok:
	move.b	#0,scsiicr.l			; FA571C  ICR = 0: release SEL and data bus
	clr.w	d0				; FA5724
	rts					; FA5726

; setadma: write SCSI DMA address d0.l and count d1.l, byte by byte,
; least significant byte first ($8707,$8705,$8703,$8701 then
; $870F,$870D,$870B,$8709).
setadma:
	move.b	d0,sdmap3.w			; FA5728  DMA address bits 7-0
	lsr.l	#8,d0				; FA572C
	move.b	d0,sdmap2.w			; FA572E  DMA address bits 15-8
	lsr.l	#8,d0				; FA5732
	move.b	d0,sdmap1.w			; FA5734  DMA address bits 23-16
	lsr.l	#8,d0				; FA5738
	move.b	d0,sdmap0.w			; FA573A  DMA address bits 31-24
	move.b	d1,sdmab3.w			; FA573E  DMA count bits 7-0
	lsr.l	#8,d1				; FA5742
	move.b	d1,sdmab2.w			; FA5744  DMA count bits 15-8
	lsr.l	#8,d1				; FA5748
	move.b	d1,sdmab1.w			; FA574A  DMA count bits 23-16
	lsr.l	#8,d1				; FA574E
	move.b	d1,sdmab0.w			; FA5750  DMA count bits 31-24
	rts					; FA5754

; scsistat: STATUS and MESSAGE IN by programmed I/O
; TCR=3 (status phase), read reg 7, then REQ/ACK handshake for the
; status byte (pushed) and the message byte (d3).  MESSAGE IN is read
; with TCR still 3.  Status 0: d0=d1=0, Z set.  Otherwise scsi_err.
scsistat:
	move.b	#3,scsitcr.l			; FA5756  TCR = 3: STATUS phase
	move.b	scsiirx.l,d0			; FA575E  read reg 7: reset IRQ/parity
LFA5764:
	btst	#5,scsiids.l			; FA5764  wait REQ (no time-out)
	beq.s	LFA5764				; FA576C
	clr.w	d0				; FA576E
	move.b	scsidat.l,d0			; FA5770  status byte
	move.w	d0,-(sp)			; FA5776
	ori.b	#$11,scsiicr.l			; FA5778  ACK
LFA5780:
	btst	#5,scsiids.l			; FA5780
	bne.s	LFA5780				; FA5788
	andi.b	#$ef,scsiicr.l			; FA578A
LFA5792:
	btst	#5,scsiids.l			; FA5792
	beq.s	LFA5792				; FA579A
	move.b	scsidat.l,d3			; FA579C  message byte
	ori.b	#$11,scsiicr.l			; FA57A2
LFA57AA:
	btst	#5,scsiids.l			; FA57AA
	bne.s	LFA57AA				; FA57B2
	andi.b	#$ef,scsiicr.l			; FA57B4
	move.w	(sp),d1				; FA57BC
	bne.s	scsi_err			; FA57BE  status <> 0: error (word left on stack)
	move.w	(sp)+,d0			; FA57C0
	rts					; FA57C2

; scsistat_nc: as scsistat but the status is not checked
; out: d0 = d1 = status
scsistat_nc:
	move.b	#3,scsitcr.l			; FA57C4  TCR = 3: STATUS phase
	move.b	scsiirx.l,d0			; FA57CC  read reg 7: reset IRQ/parity
LFA57D2:
	btst	#5,scsiids.l			; FA57D2
	beq.s	LFA57D2				; FA57DA
	clr.w	d0				; FA57DC
	move.b	scsidat.l,d0			; FA57DE  status byte
	move.w	d0,-(sp)			; FA57E4
	ori.b	#$11,scsiicr.l			; FA57E6
LFA57EE:
	btst	#5,scsiids.l			; FA57EE
	bne.s	LFA57EE				; FA57F6
	andi.b	#$ef,scsiicr.l			; FA57F8
LFA5800:
	btst	#5,scsiids.l			; FA5800
	beq.s	LFA5800				; FA5808
	move.b	scsidat.l,d3			; FA580A  message byte
	ori.b	#$11,scsiicr.l			; FA5810
LFA5818:
	btst	#5,scsiids.l			; FA5818
	bne.s	LFA5818				; FA5820
	andi.b	#$ef,scsiicr.l			; FA5822
	move.w	(sp),d1				; FA582A
	move.w	(sp)+,d0			; FA582C
	rts					; FA582E

; scsi_err: print 'ERROR - SCSI STATUS CODE - ' ssmm (status,msg),
; red background, 'Fail at cycle'.
; BUG: the status word pushed by scsistat is not popped (Falcon pops
; it), so rts returns to $00SS00FA (SS = status) - inside scsibuf1 for
; the ST RAM pass.  Never reached with a healthy target (status 0).
scsi_err:
	lea.l	scsierr.l,a5			; FA5830
scsi_er0:
	move.b	(a5)+,d1			; FA5836
	cmp.b	#0,d1				; FA5838
	beq.w	scsi_er1			; FA583C
	bsr.w	ascii_out			; FA5840
	bra.s	scsi_er0			; FA5844
scsi_er1:
	bsr.w	dspspc				; FA5846
	rol.w	#8,d1				; FA584A  status in high byte
	move.b	d3,d1				; FA584C  message byte in low byte
	bsr.w	dspwrd				; FA584E
	move.w	#$500,palette.w			; FA5852  colour 0 = red
	movea.l	#falmsg,a5			; FA5858
	bsr.w	dsppf				; FA585E
	rts					; FA5862  BUG: status word still on the stack

; scsifail: colour 0 = red ($500), print 'Fail at cycle', d0 = -d0
; (so the caller's bmi/bne sees an error when d0 was nonzero)
scsifail:
	move.w	#$500,palette.w			; FA5864  colour 0 = red
	movea.l	#falmsg,a5			; FA586A
	bsr.w	dsppf				; FA5870
	neg.l	d0				; FA5874  make the result negative (error)
	rts					; FA5876

; DMA error messages: each prints its text then scsifail.
sce_zcscsi:
	lea.l	sm_zcscsi.l,a5			; FA5878
	bsr.w	dspmsg				; FA587E
	bsr.s	scsifail			; FA5882
	rts					; FA5884
sce_zcdmac:
	lea.l	sm_zcdmac.l,a5			; FA5886
	bsr.w	dspmsg				; FA588C
	bsr.s	scsifail			; FA5890
	rts					; FA5892
sce_zcnoint:
	lea.l	sm_zcnoint.l,a5			; FA5894
	bsr.w	dspmsg				; FA589A
	bsr.s	scsifail			; FA589E
	rts					; FA58A0
sce_nzboth:
	lea.l	sm_nzboth.l,a5			; FA58A2
	bsr.w	dspmsg				; FA58A8
	bsr.s	scsifail			; FA58AC
	rts					; FA58AE
sce_nzdmac:
	lea.l	sm_nzdmac.l,a5			; FA58B0
	bsr.w	dspmsg				; FA58B6
	bsr.s	scsifail			; FA58BA
	rts					; FA58BC
sce_nzscsi:
	lea.l	sm_nzscsi.l,a5			; FA58BE
	bsr.w	dspmsg				; FA58C4
	bsr.s	scsifail			; FA58C8
	rts					; FA58CA
sce_buserr:
	lea.l	sm_buserr.l,a5			; FA58CC
	bsr.w	dspmsg				; FA58D2
	bsr.s	scsifail			; FA58D6
	rts					; FA58D8

; scsilock: 'ERROR DMA MODE -5380 OR SCSI DISK IS NOT RESPONDING-'
scsilock:
	lea.l	scsilck.l,a5			; FA58DA
	bsr.w	dspmsg				; FA58E0
	bsr.w	scsifail			; FA58E4
	rts					; FA58E8

; scsicprg: PIO read/write buffers differ (or a sentinel changed)
scsicprg:
	lea.l	scscprg.l,a5			; FA58EA
	bsr.w	dspmsg				; FA58F0
	bsr.w	scsifail			; FA58F4
	rts					; FA58F8

; scsicdma: DMA read/write buffers differ (or a sentinel changed)
scsicdma:
	lea.l	scscdma.l,a5			; FA58FA
	bsr.w	dspmsg				; FA5900
	bsr.w	scsifail			; FA5904
	rts					; FA5908

; scsistop: selection time-out
scsistop:
	lea.l	csistop.l,a5			; FA590A
	bsr.w	dspmsg				; FA5910
	bsr.w	scsifail			; FA5914
	rts					; FA5918
sce_nzclr:
	lea.l	sm_nzclr.l,a5			; FA591A
	bsr.w	dspmsg				; FA5920
	bsr.w	scsifail			; FA5924
	rts					; FA5928

	.data			; $FAD14A-$FAD4E6

; SCSI test messages (Falcon names where the text matches)
scsierr:
	dc.b	'ERROR  - SCSI STATUS CODE -  ',0 ; FAD14A
csistop:
	dc.b	'ERROR  - CANNOT SELECT SCSI DISK -  ',0 ; FAD168
sm_zcnoint:
	dc.b	'ERROR DMA MODE -DMAC HAS ZERO COUNT-MFP2 SEES NO INTERRUPTS- ',0 ; FAD18D
sm_zcdmac:
	dc.b	'ERROR DMA MODE -DMAC HAS ZERO COUNT-MFP2 SEES DMAC IRQ- ',0 ; FAD1CB
sm_zcscsi:
	dc.b	'ERROR DMA MODE -DMAC HAS ZERO COUNT-MFP2 SEES SCSI IRQ- ',0 ; FAD204
sm_nzboth:
	dc.b	'ERROR DMA MODE -DMAC HAS NOT COUNTED TO ZERO-MFP2 SEES BOTH SCSI AND DMAC INTERRUPTS- ',0 ; FAD23D
sm_nzdmac:
	dc.b	'ERROR DMA MODE -DMAC HAS NOT COUNTED TO ZERO-MFP2 SEES DMAC INTERRUPT- ',0 ; FAD294
sm_nzscsi:
	dc.b	'ERROR DMA MODE -DMAC HAS NOT COUNTED TO ZERO-MFP2 SEES SCSI INTERRUPT- ',0 ; FAD2DC
sm_nzclr:
	dc.b	'ERROR DMA MODE -DMAC HAS NOT CLEARED COUNT ZERO- ',0 ; FAD324
scsilck:
	dc.b	'ERROR DMA MODE -5380 OR SCSI DISK IS NOT RESPONDING- ',0 ; FAD356
sm_buserr:
	dc.b	'ERROR DMA MODE -BUS ERROR- ',0	; FAD38C
scscdma:
	dc.b	'ERROR DMA MODE -READ AND WRITE BUFFERS DO NOT COMPARE- ',0 ; FAD3A8
scscprg:
	dc.b	'ERROR PRG MODE -READ AND WRITE BUFFERS DO NOT COMPARE- ',0 ; FAD3E0
scsi0msg:
	dc.b	$d,$a,'TESTING SCSI DRIVE ZERO',$d,$a,'READING/WRITING  TO ON BOARD ST RAM',$d,$a,0 ; FAD418
scsi1msg:
	dc.b	$d,$a,$a,'TESTING SCSI DRIVE ONE',$d,$a,'READING/WRITING  TO ON BOARD ST RAM',$d,$a,0 ; FAD459
scsixmsg:
	dc.b	'READING/WRITING TO EXPANSION ST RAM',$d,$a,0 ; FAD49A
scsittmsg:
	dc.b	'READING/WRITING TO EXPANSION TT RAM',$d,$a,0 ; FAD4C0

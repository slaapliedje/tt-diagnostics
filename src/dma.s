;----------------------------------------------------------------------------
; dma.s : D: ACSI/floppy DMA port test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; D: DMA port test using Atari's ACSI loop-back test jig ("Drake's test
; jig").  Entered from the menu ('D') and the cartridge jump table
; $FA002E.  Falcon equivalent: DMA.S dmatst (identical code, but under
; '.if 0' on the Falcon, which has no ACSI).
; The jig must accept a write of N sectors (data from RAM by DMA) and
; return the same bytes on the following read.  Command byte sent to the
; ACSI bus: ((N-1) << 6) | $10 (write) or | $08 (read); no device id.
; 1. One sector from $1000 (buffer filled with the low word of each
;    address), read back to $1800, compare.
; 2. For each address in dmatbl ($1000 ... $F0000, 19 entries) below the
;    top of ST RAM: 4 sectors written from it, read back 2 KB higher,
;    compare.
; Per transfer: completion = MFP GPIP5 low within 500 polls (D0), the DMA
; address counter must equal start + N*512 (D1), DMA status bits 2-0 must
; read %001 (D3).  Compare error D2.  First error ends the test (red).

	.include	"hdr.s"

	.globl	dmatst
	.extern	dspmsg,dsppf,dsptst,falmsg,pasmsg

	.text			; $FA3D5C-$FA3F9A

; dmatst: D - ACSI DMA port test with loop-back jig (Falcon DMA.S).
; out: erflg0 bit0 time-out, 1 count, 2 status, 7 data mismatch
; Pass/Fail via dsppf; fail sets the palette red.
dmatst:
	movea.l	#dmamsg,a5			; FA3D5C
	bsr.w	dsptst				; FA3D62  dsptst: 'DMA Port Test'
	move.w	#$80,dmactl.w			; FA3D66  DMA mode $80: select 1772 status register
	nop					; FA3D6C
	move.w	dskctl.w,d0			; FA3D6E  read 1772 status: clear pending FDC IRQ
	move.b	#$e,psgsel.w			; FA3D72  PSG register 14: port A
	move.b	#$27,psgwr.w			; FA3D78  $27: drives deselected, strobe high
	movea.l	dmatbl.l,a3			; FA3D7E  first table entry: $1000
	movea.l	a3,a4				; FA3D84
	adda.l	#$200,a4			; FA3D86  1 sector
	move.l	a3,ddbuf.w			; FA3D8C
dmafill:
	move.w	a3,d0				; FA3D90  fill: each word = its address low word
	move.w	d0,(a3)+			; FA3D92
	cmpa.l	a3,a4				; FA3D94
	bne.s	dmafill				; FA3D96
	move.w	#1,dsect.w			; FA3D98  dsect = 1
	move.b	#$10,dcmd.w			; FA3D9E  dcmd = $10: write to the jig
	bsr.w	dmaxfer				; FA3DA4
	tst.b	erflg0.w			; FA3DA8
	bne.w	dmafal				; FA3DAC
	addi.l	#$800,ddbuf.w			; FA3DB0  read buffer = write buffer + 2 KB
	move.b	#8,dcmd.w			; FA3DB8  dcmd = $08: read from the jig
	bsr.w	dmaxfer				; FA3DBE
	tst.b	erflg0.w			; FA3DC2
	bne.w	dmafal				; FA3DC6
	bsr.w	cmpbuf				; FA3DCA  compare read with written data
	btst	#7,erflg0.w			; FA3DCE
	bne.w	dmafal				; FA3DD4
	clr.b	dmamem.w			; FA3DD8

; dmalp: 4-sector write/read at each dmatbl address until the address
; reaches the top of ST RAM ($204, signed compare) or the table ends.
dmalp:
	clr.l	d0				; FA3DDC
	move.b	dmamem.w,d0			; FA3DDE
	lea.l	dmatbl.l,a2			; FA3DE2
	movea.l	(a2,d0.w),a3			; FA3DE8
	cmpa.l	topram.w,a3			; FA3DEC  stop at top of ST RAM
	bge.s	dmapas				; FA3DF0
	move.l	a3,ddbuf.w			; FA3DF2
	movea.l	a3,a4				; FA3DF6
	adda.l	#$800,a4			; FA3DF8  4 sectors = 2 KB
dmabuf:
	move.w	a3,d0				; FA3DFE
	move.w	d0,(a3)+			; FA3E00
	cmpa.l	a3,a4				; FA3E02
	bne.s	dmabuf				; FA3E04
	move.w	#4,dsect.w			; FA3E06  dsect = 4
	move.b	#$10,dcmd.w			; FA3E0C
	bsr.w	dmaxfer				; FA3E12
	tst.b	erflg0.w			; FA3E16
	bne.s	dmafal				; FA3E1A
	addi.l	#$800,ddbuf.l			; FA3E1C
	move.b	#8,dcmd.w			; FA3E26
	bsr.w	dmaxfer				; FA3E2C
	tst.b	erflg0.w			; FA3E30
	bne.s	dmafal				; FA3E34
	bsr.w	cmpbuf				; FA3E36
	btst	#7,erflg0.w			; FA3E3A
	bne.s	dmafal				; FA3E40
	addi.b	#4,dmamem.w			; FA3E42
	cmpi.b	#$4c,dmamem.w			; FA3E48  19 entries
	bne.s	dmalp				; FA3E4E
dmapas:
	movea.l	#pasmsg,a5			; FA3E50
dmaend:
	bsr.w	dsppf				; FA3E56
	rts					; FA3E5A
dmafal:
	move.w	#$500,palette.w			; FA3E5C  red background
	movea.l	#falmsg,a5			; FA3E62
	bra.s	dmaend				; FA3E68

; dmaxfer: one ACSI DMA transfer (Falcon dmaxfer).
; in : ddbuf ($522) = buffer, dsect ($520) = sectors, dcmd ($526) = $10
;      write / $08 read
; DMA address written low, mid, high ($FF860D, $FF860B, $FF8609).
; Mode-register sequences ("do not toggle bit 8 or chip gets reset"):
;  read : $190, $90 (clear FIFO, select sector count), count -> $FF8604,
;         $88 (ACSI, A1 low), read $FF8604, command -> $FF8604, $08
;  write: $90, $190, count, $188, read $FF8604, command, $108
; Wait: up to 500 polls of MFP GPIP bit 5 (FDC/ACSI interrupt, active
; low); each poll is subq+beq+btst of $FFFFFA01+bne.  Then the address
; counter must equal start + dsect*512 and status ($FF8606) bits 2-0
; must be %001 (bit 0 = 1: no DMA error, bit 1 = 0: sector count
; zero, bit 2 = 0: DRQ inactive).  Finally $88 and a read of $FF8604
; clear the ACSI interrupt.
dmaxfer:
	clr.b	erflg0.w			; FA3E6A
	move.b	ddbuf_l.w,dmalow.w		; FA3E6E  DMA address low
	move.b	ddbuf_m.w,dmamid.w		; FA3E74  DMA address mid
	move.b	ddbuf_h.w,dmahigh.w		; FA3E7A  DMA address high
	move.w	dsect.w,d0			; FA3E80
	subq.w	#1,d0				; FA3E84  (count-1) << 6 | command
	lsl.b	#6,d0				; FA3E86
	or.b	dcmd.w,d0			; FA3E88
	lea.l	dmactl.w,a0			; FA3E8C
	lea.l	dskctl.w,a1			; FA3E90
	cmpi.b	#8,dcmd.w			; FA3E94  read or write?
	bne.s	dmawr				; FA3E9A
	move.w	#$190,(a0)			; FA3E9C  mode $190: write dir, sector count reg
	move.w	#$90,(a0)			; FA3EA0  mode $090: read dir (toggle clears FIFO)
	nop					; FA3EA4
	move.w	dsect.w,(a1)			; FA3EA6  sector count
	nop					; FA3EAA
	move.w	#$88,(a0)			; FA3EAC  mode $088: ACSI, A1 low
	nop					; FA3EB0
	move.w	(a1),d1				; FA3EB2  read: reset HDC interrupt
	move.w	d0,(a1)				; FA3EB4  command byte to the jig
	nop					; FA3EB6
	move.w	#8,(a0)				; FA3EB8  mode $008: DMA read from ACSI
	bra.s	dmawt				; FA3EBC
dmawr:
	move.w	#$90,(a0)			; FA3EBE  mode $090
	move.w	#$190,(a0)			; FA3EC2  mode $190 (toggle clears FIFO)
	nop					; FA3EC6
	move.w	dsect.w,(a1)			; FA3EC8  sector count
	nop					; FA3ECC
	move.w	#$188,(a0)			; FA3ECE  mode $188: write dir, ACSI, A1 low
	nop					; FA3ED2
	move.w	(a1),d1				; FA3ED4  read: reset HDC interrupt
	move.w	d0,(a1)				; FA3ED6  command byte to the jig
	nop					; FA3ED8
	move.w	#$108,(a0)			; FA3EDA  mode $108: DMA write to ACSI
dmawt:
	move.w	#$1f4,d2			; FA3EDE  time-out: 500 polls
xferpol:
	subq.w	#1,d2				; FA3EE2
	beq.w	dtime				; FA3EE4
	btst	#5,mfp.w			; FA3EE8  GPIP5 = 0: ACSI/FDC interrupt (done)
	bne.s	xferpol				; FA3EEE
	clr.l	d0				; FA3EF0
	move.w	dsect.w,d0			; FA3EF2
	mulu.w	#$200,d0			; FA3EF6  expected end = start + count * 512
	add.l	ddbuf.w,d0			; FA3EFA
	clr.l	tmpdma.w			; FA3EFE
	move.b	dmalow.w,$7f7.w			; FA3F02  read DMA address low
	move.b	dmamid.w,$7f6.w			; FA3F08  read DMA address mid
	move.b	dmahigh.w,$7f5.w		; FA3F0E  read DMA address high
	cmp.l	tmpdma.l,d0			; FA3F14  address counter must match
	beq.s	dmastat				; FA3F1A
	bset	#1,erflg0.w			; FA3F1C  erflg0 bit 1: count error
	movea.l	#dcnter,a5			; FA3F22
	bsr.w	dspmsg				; FA3F28
dmastat:
	move.w	(a0),d0				; FA3F2C  DMA status
	andi.w	#7,d0				; FA3F2E
	cmpi.w	#1,d0				; FA3F32  bits 2-0 must be %001
	beq.s	xferts				; FA3F36
	bset	#2,erflg0.w			; FA3F38  erflg0 bit 2: not responding
	lea.l	dnoresp.l,a5			; FA3F3E
	bsr.w	dspmsg				; FA3F44
xferts:
	move.w	#$88,(a0)			; FA3F48  mode $088: select ACSI
	nop					; FA3F4C
	move.w	(a1),d1				; FA3F4E  read: reset HDC interrupt
	rts					; FA3F50
dtime:
	bset	#0,erflg0.w			; FA3F52  erflg0 bit 0: time-out
	movea.l	#dtimout,a5			; FA3F58
	bsr.w	dspmsg				; FA3F5E
	bra.s	xferts				; FA3F62

; cmpbuf: compare dsect*512 bytes at ddbuf with ddbuf-$800.
; Mismatch: erflg0 bit 7, 'D2 DMA data mismatch'.
cmpbuf:
	movea.l	ddbuf.w,a0			; FA3F64
	movea.l	a0,a1				; FA3F68
	suba.l	#$800,a1			; FA3F6A  write buffer = read buffer - 2 KB
	moveq	#0,d0				; FA3F70
	move.w	dsect.w,d0			; FA3F72
	mulu.w	#$200,d0			; FA3F76
	movea.l	a0,a2				; FA3F7A
	adda.l	d0,a2				; FA3F7C
cmbf1:
	cmpm.b	(a0)+,(a1)+			; FA3F7E
	bne.s	cmbf2				; FA3F80
	cmpa.l	a0,a2				; FA3F82
	bne.s	cmbf1				; FA3F84
	rts					; FA3F86
cmbf2:
	bset	#7,erflg0.w			; FA3F88  erflg0 bit 7: data mismatch
	movea.l	#ddataer,a5			; FA3F8E
	bsr.w	dspmsg				; FA3F94
	rts					; FA3F98

	.data			; $FACEA2-$FACF54
dmatbl:
	dc.b	0,0,$10,0,0,0,$18,0,0,0,' ',0	; FACEA2
	dc.b	0,0,'@',0,0,0,$80,0,0,1,$80,0
	dc.b	0,2,0,0,0,4,0,0,0,5,0,0
	dc.b	0,6,0,0,0,7,0,0,0,8,0,0
	dc.b	0,9,0,0,0,$a,0,0,0,$b,0,0
	dc.b	0,$c,0,0,0,$d,0,0,0,$e,0,0
	dc.b	0,$f,0,0
dmamsg:
	dc.b	'DMA Port Test',$d,$a,0		; FACEEE
dtimout:
	dc.b	'D0 DMA time-out',$d,$a,0	; FACEFE
dcnter:
	dc.b	'D1 DMA count error',$d,$a,0	; FACF10
ddataer:
	dc.b	'D2 DMA data mismatch',$d,$a,0	; FACF25
dnoresp:
	dc.b	'D3 DMA not responding',$d,$a,0	; FACF3C

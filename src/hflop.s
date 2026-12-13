;----------------------------------------------------------------------------
; hflop.s : F: floppy disk tests
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; F: floppy disk tests (WD1772 FDC through the ST DMA chip).
;
; Falcon equivalent: HFLOP.S. The TT version is the original it was cut from:
; it still supports drive B (Falcon removed every drive-B path), it has the
; "Disk Interchange Test" (write A and B, swap, read) where the Falcon has a
; disk-change test, it asks "Disk A or B?" in tests 2, 4, 5 and 6, and its
; FDC timeouts are $40000/$60000 (the values commented out in HFLOP.S;
; the Falcon uses $60000/$F0000).
;
; Submenu (floptst, $FA592A; dispatch table flptbl at $FA59B4):
;   1 Quick Test             flptst1  format/write/read trk 0,1,79 + random
;   2 Read Alignment Disk    flptst2  read-multiple on one track, forever
;   3 Disk Interchange Test  flptst3  $AAAA on A, $BBBB on B, swap, read
;   4 Disk Exerciser         flptst4  format all, write all, read shuffled
;   5 Copy protect tracks    flptst5  format/write/read tracks 80-82
;   6 Test Speed             flptst6  index-to-index time with MFP timer A
;   7 Install disk drives    flptst7  set driva/drivb by hand
; In auto mode (autotst set) only the Quick Test runs; chkflp probes the
; drives on the first cycle.
;
; All FDC traffic is polled: the code waits for MFP GPIP bit 5 (FDC/ACSI
; INTRQ, active low) to read 0, with a loop counter as timeout. No FDC
; interrupt vector is installed. After each operation (unlok1) a VBL routine
; (vbflop) deselects the drive once the 1772 motor-on bit drops.
;
; Error codes (curr_err, BIOS-style negative numbers) and their messages:
;   -2 nready  'FD Drive not ready'      -13 wp     'F5 Write Protected'
;   -4 crc     'F9 CRC error'            -15 ld     'FB Lost data'
;   -6 seek    'F4 Seek error'           -16 bad    'Bad Sector: n n'
;   -8 rnf     'FA Record not found'     -17 dmasta 'F7 DMA error'
;   -10 write  'Error writing'           -18 dmacnt 'F8 DMA count error'
;   -11 read   'Error reading'
; plus 'F0 Not selected' (restore failed), 'F6 Read compare error' and
; 'FC Side select error--single sided drive'.

	.include	"hdr.s"

	.globl	floptst
	.extern	ascdec,ascii_out,chkesc,chkred,clearsc,clr2lin
	.extern	cnvdec,conin,constat,crlf,disint,dspasc
	.extern	dspbyt,dspcycl,dspmsg,dsppf,dsppos,dspspc
	.extern	dspspcs,dsptab,dsptst,dspwrd,escfn8,escjs
	.extern	escks,falmsg,getbuf,initint,lar,menu
	.extern	move_cursor,pasmsg,pause,vblank

	.text			; $FA592A-$FA72D6

; floptst: F - floppy disk test submenu (menu entry; Falcon floptst)
; in : autotst ($291) set = auto mode (runs Quick Test only)
; Starts MFP timer A free-running (/4, data $3F) as a random number source
; for track selection (read back from TADR). Sets default parameters:
; fdat=$E5E5 fint=1 fsid=0 ftrk=0 fsct=1 fcnt=9 fdev=0, clears erflg0/1.
; Key '1'..'7' jumps through flptbl; anything else returns to the menu.
floptst:
	clr.b	sidtst.w			; FA592A  sidtst = 0
	move.b	#$3f,mfptadr.w			; FA592E  timer A data $3F (random number source)
	move.b	#1,mfptacr.w			; FA5934  timer A delay mode /4, free-running
	move.w	#$e5e5,fdat.w			; FA593A  fdat: format fill data
	move.w	#1,fint.w			; FA5940  fint: interleave
	move.w	#0,fsid.w			; FA5946  fsid = 0
	move.w	#0,ftrk.w			; FA594C  ftrk = 0
	move.w	#1,fsct.w			; FA5952  fsct = 1
	move.w	#9,fcnt.w			; FA5958  fcnt = 9 sectors
	move.w	#0,fdev.w			; FA595E  fdev = drive A
	clr.b	erflg0.w			; FA5964  erflg0
	clr.b	erflg1.w			; FA5968  erflg1
	tst.b	autotst.w			; FA596C  autotst?
	bne.s	flpauto				; FA5970
	move.w	#3,palette.w			; FA5972
	bsr.w	clearsc				; FA5978  clearsc
	lea.l	flpmen.l,a5			; FA597C
	bsr.w	dspmsg				; FA5982  dspmsg
	bsr.w	conin				; FA5986  conin
	cmpi.b	#$30,d0				; FA598A
	bls.w	menuret				; FA598E
	cmpi.b	#$37,d0				; FA5992
	bhi.w	menuret				; FA5996
	andi.l	#$f,d0				; FA599A  '1'..'7' -> 0..6
	subq.w	#1,d0				; FA59A0
	lsl.w	#2,d0				; FA59A2
	lea.l	flptbl.l,a5			; FA59A4
	bsr.w	clearsc				; FA59AA
	movea.l	(a5,d0.w),a0			; FA59AE  jump to flptst1..7
	jmp	(a0)				; FA59B2

; flptbl: submenu dispatch table (7 entries, keys '1'..'7')
flptbl:
	dc.l	flptst1				; FA59B4
	dc.l	flptst2
	dc.l	flptst3
	dc.l	flptst4
	dc.l	flptst5
	dc.l	flptst6
	dc.l	flptst7

; menuret: leave the floppy menu: restore the normal VBL handler,
; deselect both drives (PSG port A bits 2..0 = %110), back to the menu.
menuret:
	move.l	#vblank,vblvec.w		; FA59D0  restore normal VBL routine
	move.b	#6,d0				; FA59D8  port A bits 1,2 high: deselect both drives
	bsr.w	setporta			; FA59DC
	bra.w	menu				; FA59E0

; flpauto: auto test (multiple cycles). On cycle 1 probe the drives
; (chkflp); then run the Quick Test if any drive is installed.
flpauto:
	cmpi.l	#1,cycle.w			; FA59E4  first cycle?
	bne.s	fauto1				; FA59EC
	bsr.w	chkflp				; FA59EE  first pass: see what is there
fauto1:
	move.b	driva.w,d0			; FA59F2  driva
	or.b	drivb.w,d0			; FA59F6  or drivb
	bne.s	flop10				; FA59FA
	rts					; FA59FC

; flptst1: Test 1 - Quick Test (single cycle)
; For each installed drive: tstdrv (restore; format/write/read tracks
; 0,1,79 on side 0; side-select check if double sided), then tstrnd
; (random track). Shows Pass/Fail per drive on screen lines 0/1.
; Fail if erflg0/erflg1 is set (any hard error or compare error).
flptst1:
	bsr.w	clearsc				; FA59FE
	bsr.w	crlf				; FA5A02
	bsr.w	crlf				; FA5A06
	move.b	driva.w,d0			; FA5A0A  anything installed?
	or.b	drivb.w,d0			; FA5A0E
	bne.s	flop10				; FA5A12
	bsr.w	chkflp				; FA5A14  no drives known: probe them
	move.b	driva.w,d0			; FA5A18
	or.b	drivb.w,d0			; FA5A1C
	bne.s	flop10				; FA5A20
	rts					; FA5A22

; flop10: drives installed: show drive type at top of screen
flop10:
	move.w	#2,scrtop.w			; FA5A24  scrtop = 2: keep lines 0-1 for drive status
	bsr.w	escjs				; FA5A2A  save cursor
	bsr.w	escfn8				; FA5A2E  home
	tst.b	driva.w				; FA5A32
	beq.s	flp1b				; FA5A36
	lea.l	drvam.l,a5			; FA5A38
	bsr.w	dspmsg				; FA5A3E
	lea.l	hidenm.l,a5			; FA5A42
	btst	#6,driva.w			; FA5A48  high density?
	bne.s	flp1a				; FA5A4E
	lea.l	snglsid.l,a5			; FA5A50
	btst	#1,driva.w			; FA5A56  double sided?
	beq.s	flp1a				; FA5A5C
	lea.l	dblsid.l,a5			; FA5A5E
flp1a:
	bsr.w	dspmsg				; FA5A64
flp1b:
	tst.b	drivb.w				; FA5A68
	beq.s	flp1e				; FA5A6C
	moveq	#0,d0				; FA5A6E
	moveq	#1,d1				; FA5A70
	bsr.w	move_cursor			; FA5A72  cursor to line 1
	lea.l	drvbm.l,a5			; FA5A76
	bsr.w	dspmsg				; FA5A7C
	lea.l	snglsid.l,a5			; FA5A80
	btst	#1,drivb.w			; FA5A86
	beq.s	LFA5A94				; FA5A8C
	lea.l	dblsid.l,a5			; FA5A8E
LFA5A94:
	bsr.w	dspmsg				; FA5A94
flp1e:
	bsr.w	escks				; FA5A98  restore cursor
	tst.b	erflg0.w			; FA5A9C  error in chkflp?
	bne.s	fail1a				; FA5AA0
	cmpi.b	#0,driva.w			; FA5AA2
	beq.s	flop_b				; FA5AA8
	move.w	#0,fdev.w			; FA5AAA  test drive A
	bsr.w	tstdrv				; FA5AB0
	tst.b	erflg0.w			; FA5AB4
	bne.s	fail1a				; FA5AB8
	bsr.w	tstrnd				; FA5ABA  test random track
	lea.l	pasmsg.l,a5			; FA5ABE  pass message
	tst.b	erflg0.w			; FA5AC4
	beq.s	dsp1a				; FA5AC8
fail1a:
	lea.l	failm.l,a5			; FA5ACA
	move.w	#$500,palette.w			; FA5AD0  red
dsp1a:
	moveq	#50,d0				; FA5AD6
	moveq	#0,d1				; FA5AD8
	bsr.w	dsppos				; FA5ADA  display at column 50, line 0
	tst.b	erflg1.w			; FA5ADE
	bne.s	fail1b				; FA5AE2
flop_b:
	cmpi.b	#0,drivb.w			; FA5AE4
	beq.s	flopend				; FA5AEA
	move.w	#1,fdev.w			; FA5AEC  test drive B
	bsr.w	tstdrv				; FA5AF2
	tst.b	erflg1.w			; FA5AF6
	bne.s	fail1b				; FA5AFA
	bsr.w	tstrnd				; FA5AFC
	lea.l	pasmsg.l,a5			; FA5B00
	tst.b	erflg1.w			; FA5B06
	beq.s	dsp1b				; FA5B0A
fail1b:
	lea.l	failm.l,a5			; FA5B0C
	move.w	#$500,palette.w			; FA5B12
dsp1b:
	moveq	#50,d0				; FA5B18
	moveq	#1,d1				; FA5B1A
	bsr.w	dsppos				; FA5B1C  display at column 50, line 1

; flopend: if either drive failed, print 'Fail cycle' (dsppf) 
flopend:
	move.b	erflg0.w,d0			; FA5B20
	or.b	erflg1.w,d0			; FA5B24
	beq.s	flpend1c			; FA5B28
	lea.l	falmsg.l,a5			; FA5B2A  'Fail' cycle message
	bsr.w	dsppf				; FA5B30  dsppf

; flpend1c: auto mode returns; manual mode turns the screen green
; if nothing went red, waits for a key, and redisplays the submenu.
flpend1c:
	move.b	consol.w,d0			; FA5B34  consol
	andi.b	#$38,d0				; FA5B38  auto-test mode bits
	bne.s	retmenu				; FA5B3C
	bsr.w	chkred				; FA5B3E  chkred: screen red?
	beq.s	flpend2				; FA5B42
	move.w	#$20,palette.w			; FA5B44  green
flpend2:
	bsr.w	conin				; FA5B4A
	bra.w	floptst				; FA5B4E
retmenu:
	move.l	#vblank,vblvec.w		; FA5B52  restore normal VBL routine
	move.b	#6,d0				; FA5B5A  deselect both drives
	bsr.w	setporta			; FA5B5E
	rts					; FA5B62

; flptst2: Test 2 - Read analog alignment disk
; Asks A/B and a track (0-79, default 40), restores the drive, then
; repeatedly issues a read-multiple-sectors ($90) on that track (rdtrack)
; so the head signal can be watched on a scope. Keys: up/down = side 1/0,
; right/left = track +1/-1 (wraps 79->0), space = pause, Esc = quit.
flptst2:
	lea.l	algntrk.l,a5			; FA5B64
	bsr.w	dspmsg				; FA5B6A
	move.w	#0,fdev.w			; FA5B6E  fdev = A
	move.w	#0,fsid.w			; FA5B74
	move.w	#$28,ftrk.w			; FA5B7A  ftrk = 40 (default)
	move.w	#1,fsct.w			; FA5B80
get_drv:
	bsr.w	conin				; FA5B86
	cmp.b	#$41,d0				; FA5B8A  'A'
	beq.s	gettrk				; FA5B8E
	cmp.b	#$42,d0				; FA5B90  'B'
	bne.s	get_drv				; FA5B94
	move.w	#1,fdev.w			; FA5B96  fdev = B

; gettrk: read the track number typed by the operator
gettrk:
	lea.l	gettrkm.l,a5			; FA5B9C
	bsr.w	dspmsg				; FA5BA2
	bsr.w	getbuf				; FA5BA6  getbuf: track number keystrokes
	tst.w	d0				; FA5BAA
	beq.w	gtdr3				; FA5BAC
	bsr.w	crlf				; FA5BB0
	lea.l	numbuf.w,a3			; FA5BB4  numbuf
gtdr2:
	move.b	-(a4),d0			; FA5BB8  get all keystrokes from keybuf
	move.b	d0,(a3)+			; FA5BBA
	cmpa.l	#$23d,a4			; FA5BBC  keybuf start
	bne.s	gtdr2				; FA5BC2
	lea.l	numbuf.w,a0			; FA5BC4
	bsr.w	ascdec				; FA5BC8  ascdec -> d2
	cmp.w	#$4f,d2				; FA5BCC  track must be 0..79
	bhi.s	gettrk				; FA5BD0
	move.w	d2,ftrk.w			; FA5BD2

; gtdr3: restore the drive; 'FD Drive not ready' if that fails
gtdr3:
	bsr.w	clearsc				; FA5BD6
	move.w	#1,fint.w			; FA5BDA
	move.w	#0,fsid.w			; FA5BE0
	bsr.w	flopini				; FA5BE6  flopini: select, restore
	beq.w	gtdr4				; FA5BEA
	lea.l	notrdy.l,a5			; FA5BEE
	bsr.w	dspmsg				; FA5BF4
	bsr.w	dspinfo				; FA5BF8  dspinfo
	bsr.w	crlf				; FA5BFC
	bra.w	flp2exit			; FA5C00

; gtdr4: display, read the track, check for a key, repeat
gtdr4:
	lea.l	rdmsg.l,a5			; FA5C04
	bsr.w	dspop				; FA5C0A
	bsr.w	rdtrack				; FA5C0E  rdtrack: read-multiple on this track
	bsr.w	constat				; FA5C12  constat: any key?
	beq.s	gtdr4				; FA5C16
	bsr.w	conin				; FA5C18
	cmpi.b	#$48,d1				; FA5C1C  up arrow = head 1
	beq.s	head1				; FA5C20
	cmpi.b	#$50,d1				; FA5C22  down arrow = head 0
	beq.s	head0				; FA5C26
	cmpi.b	#$4d,d1				; FA5C28  right arrow = inc track
	beq.w	inctrk				; FA5C2C
	cmpi.b	#$4b,d1				; FA5C30  left arrow = dec track
	beq.w	dectrk				; FA5C34
	cmpi.b	#$1b,d0				; FA5C38  esc = quit
	beq.w	flp2ret				; FA5C3C
	cmpi.b	#$20,d0				; FA5C40  space = pause
	bne.s	gtdr4				; FA5C44
flp2exit:
	lea.l	pausem.l,a5			; FA5C46
	bsr.w	dspmsg				; FA5C4C
	bsr.w	conin				; FA5C50
	cmpi.b	#$1b,d0				; FA5C54
	beq.w	flp2ret				; FA5C58
	bsr.w	clearsc				; FA5C5C
	bra.s	gtdr4				; FA5C60
flp2ret:
	bra.w	floptst				; FA5C62
head0:
	move.w	#0,fsid.w			; FA5C66
	bra.s	gtdr4				; FA5C6C
head1:
	move.w	#1,fsid.w			; FA5C6E
	bra.s	gtdr4				; FA5C74
inctrk:
	cmpi.w	#$4f,ftrk.w			; FA5C76
	beq.w	inc0				; FA5C7C
	addi.w	#1,ftrk.w			; FA5C80
	bra.w	gtdr4				; FA5C86
inc0:
	move.w	#0,ftrk.w			; FA5C8A
	bra.w	gtdr4				; FA5C90
dectrk:
	cmpi.w	#0,ftrk.w			; FA5C94
	beq.w	dec0				; FA5C9A
	subi.w	#1,ftrk.w			; FA5C9E
	bra.w	gtdr4				; FA5CA4

; dec0: Atari bug (also in HFLOP.S): loads d0 instead of ftrk,
; so left-arrow at track 0 stays on track 0 instead of wrapping to 79.
dec0:
	move.w	#$4f,d0				; FA5CA8  BUG: should set ftrk to 79
	bra.w	gtdr4				; FA5CAC

; flptst3: Test 3 - Disk Interchange Test (TT only; Falcon has a
; disk-change test here). Needs both drives.
; 1. Restore A and B ('F0 Not selected' if either fails).
; 2. For tracks 0,39,79 (trktb3), side 0: format A and write 9 sectors of
;    $AAAA; format B and write 9 sectors of $BBBB.
; 3. Operator swaps the disks.
; 4. Read the 3 tracks on A, expect all $BBBB (all $AAAA -> 'Disks were not
;    swapped!'); read B, expect all $AAAA.
; Pass: no red screen -> green + pass message. Any mismatch is
; 'Error reading' + drive/side/track and the screen turns red.
flptst3:
	move.w	#3,palette.w			; FA5CB0
	lea.l	intchgm.l,a5			; FA5CB6
	bsr.w	dspmsg				; FA5CBC
	bsr.w	conin				; FA5CC0
	cmpi.b	#$1b,d0				; FA5CC4
	beq.w	floptst				; FA5CC8
intchg1:
	bsr.w	dspab				; FA5CCC
	move.b	#0,tempb.w			; FA5CD0  tempb = track index
	move.w	#1,fsct.w			; FA5CD6
	move.w	#0,fsid.w			; FA5CDC
	move.w	#0,fdev.w			; FA5CE2
	bsr.w	flopini				; FA5CE8  restore drive A
	tst.w	d0				; FA5CEC
	beq.s	LFA5CF6				; FA5CEE
	bsr.w	offlina				; FA5CF0
	bra.s	LFA5D06				; FA5CF4
LFA5CF6:
	move.w	#1,fdev.w			; FA5CF6
	bsr.w	flopini				; FA5CFC  restore drive B
	beq.s	intchgwr			; FA5D00
	bsr.w	offlinb				; FA5D02
LFA5D06:
	bsr.w	conin				; FA5D06
	bra.s	flptst3				; FA5D0A
intchgwr:
	clr.l	d2				; FA5D0C
	lea.l	trktb3.l,a2			; FA5D0E
	move.b	tempb.w,d2			; FA5D14
	move.b	(a2,d2.w),$709.w		; FA5D18  ftrk = trktb3[index]
	move.w	#0,fdev.w			; FA5D1E
	bsr.w	fmt_trk				; FA5D24  format drive A
	tst.w	d0				; FA5D28
	bne.w	intfmtf				; FA5D2A
	bsr.w	filla				; FA5D2E  wbuf = $AAAA
	bsr.w	flopwr				; FA5D32  write 9 sectors to A
	tst.w	d0				; FA5D36
	bne.w	intwrtf				; FA5D38
	move.w	#1,fdev.w			; FA5D3C
	bsr.w	fmt_trk				; FA5D42  format drive B
	tst.w	d0				; FA5D46
	bne.w	intfmtf				; FA5D48
	bsr.w	fillb				; FA5D4C  wbuf = $BBBB
	bsr.w	flopwr				; FA5D50  write 9 sectors to B
	tst.w	d0				; FA5D54
	bne.w	intwrtf				; FA5D56
	addi.b	#1,tempb.w			; FA5D5A
	cmpi.b	#3,tempb.w			; FA5D60
	bne.s	intchgwr			; FA5D66

; intchgsw: ask the operator to swap the disks, then read both
intchgsw:
	lea.l	swapm.l,a5			; FA5D68
	bsr.w	dspmsg				; FA5D6E
	bsr.w	conin				; FA5D72
	cmpi.b	#$1b,d0				; FA5D76
	beq.w	floptst				; FA5D7A
	bsr.w	dspab				; FA5D7E
	move.w	#0,tempb.w			; FA5D82  word write: also clears rndbyt ($2A3)
	move.l	#$4000,fbuf.w			; FA5D88  fbuf = rbuf
intchgrd:
	move.w	#0,fdev.w			; FA5D90
	clr.l	d2				; FA5D96
	lea.l	trktb3.l,a2			; FA5D98
	move.b	tempb.w,d2			; FA5D9E
	move.b	(a2,d2.w),$709.w		; FA5DA2
	bsr.w	rd_trk				; FA5DA8  read drive A into $4000
	tst.w	d0				; FA5DAC
	bne.w	intrdf				; FA5DAE
	lea.l	rbuf.w,a0			; FA5DB2
	move.l	#$8ff,d0			; FA5DB6  $900 words = 9 sectors
intcmpa:
	cmpi.w	#$bbbb,(a0)+			; FA5DBC  A must now hold B's data
	beq.s	LFA5DDC				; FA5DC0
	suba.l	#2,a0				; FA5DC2
	cmpi.w	#$aaaa,(a0)			; FA5DC8  still A's data: disks not swapped
	bne.w	intcmpf				; FA5DCC
	lea.l	notswap.l,a5			; FA5DD0
	bsr.w	dspmsg				; FA5DD6
	bra.s	intchgsw			; FA5DDA
LFA5DDC:
	dbra	d0,intcmpa			; FA5DDC
	move.w	#1,fdev.w			; FA5DE0
	bsr.w	rd_trk				; FA5DE6  read drive B
	tst.w	d0				; FA5DEA
	bne.w	intrdf				; FA5DEC
	lea.l	rbuf.w,a0			; FA5DF0
	move.l	#$8ff,d0			; FA5DF4
intcmpb:
	cmpi.w	#$aaaa,(a0)+			; FA5DFA  B must now hold A's data
	bne.s	intcmpf				; FA5DFE
	dbra	d0,intcmpb			; FA5E00
intchgnx:
	addi.b	#1,tempb.w			; FA5E04
	cmpi.b	#3,tempb.w			; FA5E0A
	bne.w	intchgrd			; FA5E10
	bsr.w	chkred				; FA5E14  chkred
	beq.s	intrpt				; FA5E18
	move.w	#$20,palette.w			; FA5E1A  green
	lea.l	pasmsg.l,a5			; FA5E20
	bsr.w	dsppf				; FA5E26
	bsr.w	conin				; FA5E2A
	bra.w	floptst				; FA5E2E
intfmtf:
	lea.l	fmtfal.l,a5			; FA5E32
LFA5E38:
	bsr.w	dspmsg				; FA5E38
	move.w	#$500,palette.w			; FA5E3C  red
intrpt:
	lea.l	rptesc.l,a5			; FA5E42
	bsr.w	dspmsg				; FA5E48
	bsr.w	conin				; FA5E4C
	cmpi.b	#$1b,d0				; FA5E50
	beq.w	floptst				; FA5E54
	bra.w	intchg1				; FA5E58
intwrtf:
	lea.l	wrtfal.l,a5			; FA5E5C
	bsr.w	dspfail				; FA5E62
	bra.s	LFA5E38				; FA5E66
intcmpf:
	lea.l	rdfal.l,a5			; FA5E68
	bsr.w	dspmsg				; FA5E6E
	bsr.w	dspdrv				; FA5E72
	bsr.w	dsptrk				; FA5E76
	bsr.w	crlf				; FA5E7A
intrdf:
	move.w	#$500,palette.w			; FA5E7E  red
	bra.w	intchgnx			; FA5E84

; dspab: clear screen, print 'Disk A:' and 'Disk B:' on lines 0/1,
; scroll region starts at line 2 (scrtop=2).
dspab:
	bsr.w	clearsc				; FA5E88
	move.w	#3,palette.w			; FA5E8C
	lea.l	drvam.l,a5			; FA5E92
	bsr.w	dspmsg				; FA5E98
	bsr.w	crlf				; FA5E9C
	lea.l	drvbm.l,a5			; FA5EA0
	bsr.w	dspmsg				; FA5EA6
	bsr.w	crlf				; FA5EAA
	move.w	#2,scrtop.w			; FA5EAE
	rts					; FA5EB4

; flptst4: Test 4 - Disk Exerciser (endless until Esc)
; Asks A/B; uses driva/drivb (or chkside if not installed) for sides.
; 1. Format all 80 tracks (both sides if double sided); stop after 5
;    format errors per side (pause).
; 2. Pass loop (exloop): new random byte from TADR, write all 80 tracks
;    (fillbuf pattern), read all 80 tracks in trkseq order and compare.
;    20 hard write or read errors stop the test (pause).
; Always 9 sectors/track (fcnt=9, setden is not called).
flptst4:
	bsr.w	clearsc				; FA5EB6
	lea.l	flpexm.l,a5			; FA5EBA
	bsr.w	dspmsg				; FA5EC0
	lea.l	A_or_B.l,a5			; FA5EC4
	bsr.w	dspmsg				; FA5ECA
	bsr.w	crlf				; FA5ECE
	bsr.w	crlf				; FA5ED2
	move.w	#0,fdev.w			; FA5ED6
	bsr.w	conin				; FA5EDC
	cmp.b	#$41,d0				; FA5EE0
	bne.s	flp41				; FA5EE4
	move.b	driva.w,d0			; FA5EE6  driva known?
	tst.b	d0				; FA5EEA
	bne.s	flp43				; FA5EEC
	bra.s	flp42				; FA5EEE
flp41:
	cmp.b	#$42,d0				; FA5EF0
	bne.w	floptst				; FA5EF4
	move.w	#1,fdev.w			; FA5EF8
	move.b	drivb.w,d0			; FA5EFE  drivb known?
	tst.b	d0				; FA5F02
	bne.s	flp43				; FA5F04
flp42:
	bsr.w	chkside				; FA5F06  test for # of sides
flp43:
	move.b	d0,cur_drv.w			; FA5F0A  cur_drv: sides of drive under test
	move.l	#1,cycle.w			; FA5F0E  cycle = 1
	bsr.w	clearsc				; FA5F16
	lea.l	flpexm.l,a5			; FA5F1A
	bsr.w	dspmsg				; FA5F20
	bsr.w	crlf				; FA5F24
	move.w	#2,scrtop.w			; FA5F28
	move.w	#0,fsid.w			; FA5F2E
	move.w	#0,ftrk.w			; FA5F34
	move.w	#1,fsct.w			; FA5F3A
	move.w	#9,fcnt.w			; FA5F40
	clr.w	wrt_err.w			; FA5F46  wrt_err = 0
	clr.w	rd_err.w			; FA5F4A  rd_err = 0
	bsr.w	flopini				; FA5F4E  flopini
	tst.w	d0				; FA5F52
	beq.s	rdyfmt				; FA5F54
	tst.w	fdev.w				; FA5F56
	beq.s	LFA5F62				; FA5F5A
	bsr.w	offlinb				; FA5F5C
	bra.s	LFA5F66				; FA5F60
LFA5F62:
	bsr.w	offlina				; FA5F62
LFA5F66:
	bsr.w	conin				; FA5F66
	bra.w	flptst4				; FA5F6A
rdyfmt:
	lea.l	badtrack.w,a2			; FA5F6E  clear bad track table (80 bytes only)
	moveq	#79,d0				; FA5F72
rdyf1:
	clr.b	(a2)+				; FA5F74
	dbra	d0,rdyf1			; FA5F76
fmt40:
	clr.w	fmt_err.w			; FA5F7A  fmt_err = 0: errors this side
fmt4:
	bsr.w	fmt_trk				; FA5F7E
	tst.w	d0				; FA5F82
	beq.s	fmt41				; FA5F84
	cmpi.w	#5,fmt_err.w			; FA5F86  5 errors/side
	blt.w	fmt41				; FA5F8C
	bsr.w	pause				; FA5F90  pause: stop at excess errors
	beq.s	fmt43				; FA5F94
	bra.w	floptst				; FA5F96
fmt41:
	bsr.w	chkesc				; FA5F9A  chkesc
	bne.w	floptst				; FA5F9E
fmt43:
	addi.w	#1,ftrk.w			; FA5FA2
	cmpi.w	#$50,ftrk.w			; FA5FA8  80 tracks
	bne.s	fmt4				; FA5FAE
	tst.w	fsid.w				; FA5FB0
	bne.s	exloop				; FA5FB4
	btst	#1,cur_drv.w			; FA5FB6  double sided?
	beq.s	exloop				; FA5FBC
	move.w	#1,fsid.w			; FA5FBE
	move.w	#0,ftrk.w			; FA5FC4
	bra.s	fmt40				; FA5FCA

; exloop: start of each pass: new random byte, cycle display
exloop:
	move.b	mfptadr.w,rndbyt.w		; FA5FCC  random byte for this pass from timer A
	move.w	#0,fsid.w			; FA5FD2
	bsr.w	dspcycl				; FA5FD8  dspcycl
	clr.w	wrt_err.w			; FA5FDC
	clr.w	rd_err.w			; FA5FE0
write4:
	move.w	#0,ftrk.w			; FA5FE4
	move.l	#$2000,fbuf.w			; FA5FEA  fbuf = wbuf
wrt4:
	bsr.w	wrt_trk				; FA5FF2
	tst.w	d0				; FA5FF6
	beq.s	wrt41				; FA5FF8
	cmpi.w	#$14,wrt_err.w			; FA5FFA  20 write errors?
	blt.w	wrt41				; FA6000
	bsr.w	pause				; FA6004
	beq.s	wrt43				; FA6008
	bra.w	floptst				; FA600A
wrt41:
	bsr.w	chkesc				; FA600E
	bne.w	floptst				; FA6012
wrt43:
	addi.w	#1,ftrk.w			; FA6016
	cmpi.w	#$50,ftrk.w			; FA601C
	bne.s	wrt4				; FA6022
	tst.w	fsid.w				; FA6024
	bne.s	read4				; FA6028
	btst	#1,cur_drv.w			; FA602A
	beq.s	read4				; FA6030
	move.w	#1,fsid.w			; FA6032
	bra.s	write4				; FA6038
read4:
	move.w	#0,fsid.w			; FA603A
rdt41:
	move.b	#0,tempb.w			; FA6040
rdt4:
	lea.l	trkseq.l,a2			; FA6046  trkseq: shuffled track order
	clr.l	d2				; FA604C
	move.b	tempb.w,d2			; FA604E
	move.b	(a2,d2.w),$709.w		; FA6052  ftrk low byte = next track
	bsr.w	rd_trk				; FA6058
	beq.s	rdt1				; FA605C
	cmpi.w	#$14,rd_err.w			; FA605E  20 read errors?
	blt.s	rdt41				; FA6064
	bsr.w	pause				; FA6066
	beq.s	rdt41				; FA606A
	bra.w	floptst				; FA606C
rdt1:
	bsr.w	cmpdata				; FA6070  compare data
	bsr.w	chkesc				; FA6074
	bne.w	floptst				; FA6078
	addi.b	#1,tempb.w			; FA607C
	cmpi.b	#$50,tempb.w			; FA6082  80 tracks
	bne.s	rdt4				; FA6088
	tst.w	fsid.w				; FA608A
	bne.w	exloop				; FA608E
	btst	#1,cur_drv.w			; FA6092
	beq.w	exloop				; FA6098
	move.w	#1,fsid.w			; FA609C
	bra.s	rdt41				; FA60A2

; flptst5: Test 5 - Check copy protect tracks (80-82)
; Asks A/B, restores, then formats and writes tracks 80, 81 and 82 (side 0)
; and reads them back (no data compare). Any error fails at once:
; 'Copy protect tracks FAIL' and red; else PASS and green.
; The drive must step to track 82 and seek-verify on 80-82.
flptst5:
	lea.l	A_or_B.l,a5			; FA60A4
	bsr.w	dspmsg				; FA60AA
	bsr.w	conin				; FA60AE
	cmp.b	#$41,d0				; FA60B2
	beq.s	fmt5				; FA60B6
	cmp.b	#$42,d0				; FA60B8
	bne.w	floptst				; FA60BC
	move.w	#1,fdev.w			; FA60C0
fmt5:
	bsr.w	clearsc				; FA60C6
	lea.l	cpymsg.l,a5			; FA60CA  'Check Tracks 80-82'
	bsr.w	dspmsg				; FA60D0
	move.w	#0,ftrk.w			; FA60D4
	bsr.w	flopini				; FA60DA  flopini (result ignored)
	move.w	#$50,ftrk.w			; FA60DE  start at track 80
fmt51:
	bsr.w	fmt_trk				; FA60E4  format a track (must be perfect)
	tst.w	d0				; FA60E8
	bne.s	cpyfal				; FA60EA
	bsr.w	wrt_trk				; FA60EC  write the track
	tst.w	d0				; FA60F0
	bne.s	cpyfal				; FA60F2
	addi.w	#1,ftrk.w			; FA60F4
	cmpi.w	#$53,ftrk.w			; FA60FA  until tracks 80-82 done
	bne.s	fmt51				; FA6100
	move.w	#$50,ftrk.w			; FA6102
fmt52:
	bsr.w	rd_trk				; FA6108  read 9 sectors (no compare)
	tst.w	d0				; FA610C
	bne.s	cpyfal				; FA610E
	addi.w	#1,ftrk.w			; FA6110
	cmpi.w	#$53,ftrk.w			; FA6116
	bne.s	fmt52				; FA611C
	lea.l	cpypas.l,a5			; FA611E
	move.w	#$20,palette.w			; FA6124  green
cpyend:
	bsr.w	dspmsg				; FA612A
	bsr.w	conin				; FA612E
	bra.w	floptst				; FA6132
cpyfal:
	bsr.w	dspfail				; FA6136  display error
	lea.l	cpyfalm.l,a5			; FA613A
	move.w	#$500,palette.w			; FA6140  red
	bra.s	cpyend				; FA6146

; flptst6: Test 6 - Floppy disk speed test
; Timer A: stop, data 8, interrupt vector (MFP channel 13) = ticka;
; 2.4576 MHz / 200 / 8 = 1536 Hz -> one tick = 651 us.
; Loop: seek track 0 (keeps the motor on), start timer A (/200), wait for
; the FDC status index bit to go high, clear a_timer, wait low, wait high
; again (one revolution), read a_timer, wait low, stop the timer.
; ms = round(ticks * 651 / 1000), converted to BCD.
; Limits (BCD): red if ms >= $205 or ms <= $195, i.e. pass = 196..204 ms
; (301..314 ticks). Shows Max, Min and Current. Any key ends.
; Red never clears once set; no pass/fail flag is recorded.
flptst6:
	bsr.w	clearsc				; FA6148
	lea.l	spdmsg.l,a5			; FA614C
	bsr.w	dspmsg				; FA6152
	lea.l	A_or_B.l,a5			; FA6156
	bsr.w	dspmsg				; FA615C
	clr.w	fdev.w				; FA6160
	bsr.w	conin				; FA6164  conin: 'B' selects drive B
	cmpi.b	#$42,d0				; FA6168
	bne.w	flp6a				; FA616C
	move.w	#1,fdev.w			; FA6170
flp6a:
	bsr.w	clearsc				; FA6176
	lea.l	spdrng.l,a5			; FA617A
	bsr.w	dspmsg				; FA6180
	move.w	#0,d0				; FA6184  column 0
	move.w	#3,d1				; FA6188  line 3 (lines 1-2 for error msgs)
	bsr.w	move_cursor			; FA618C
	lea.l	spdata.l,a5			; FA6190
	bsr.w	dspmsg				; FA6196
	move.b	#0,mfptacr.w			; FA619A  stop timer A
	move.b	#8,mfptadr.w			; FA61A0  data 8: 2.4576MHz/200/8 = 1536 Hz, 651 us
	lea.l	ticka.l,a2			; FA61A6  timer A interrupt routine
	moveq	#13,d0				; FA61AC  MFP interrupt 13 = timer A
	bsr.w	initint				; FA61AE  initint: install vector $134, enable
	clr.w	fsid.w				; FA61B2  fsid = 0
	clr.w	ftrk.w				; FA61B6  ftrk = 0
	bsr.w	flopini				; FA61BA  flopini
	clr.b	desel.w				; FA61BE  desel = 0: VBL must not deselect
	move.w	#0,spmax.w			; FA61C2  spmax = 0
	move.w	#$ffff,spmin.w			; FA61C8  spmin = $FFFF

; spdrpt: one measurement per loop (blinking arrow)
spdrpt:
	move.w	#0,d7				; FA61CE  track 0
	bsr.w	hseek2				; FA61D2  hseek2: seek, keeps motor spinning
	moveq	#22,d0				; FA61D6
	moveq	#4,d1				; FA61D8
	bsr.w	move_cursor			; FA61DA
	lea.l	lar.l,a5			; FA61DE  left arrow (blinks each measurement)
	bsr.w	dspmsg				; FA61E4
	move.b	#7,mfptacr.w			; FA61E8  start timer A, /200 prescale
	bsr.w	wtindh				; FA61EE  wait for index high
	tst.w	d5				; FA61F2
	beq.w	sptimo				; FA61F4
	clr.w	a_timer.w			; FA61F8  a_timer = 0: start timing
	bsr.w	wtindl				; FA61FC  wait for index low
	tst.w	d5				; FA6200
	beq.w	sptimo				; FA6202
	bsr.w	wtindh				; FA6206  wait for next index (one revolution)
	move.w	a_timer.w,-(sp)			; FA620A  read time and save it
	bsr.w	wtindl				; FA620E  wait for end of index
	moveq	#22,d0				; FA6212
	moveq	#4,d1				; FA6214
	bsr.w	move_cursor			; FA6216
	bsr.w	dspspc				; FA621A  blank the arrow
	clr.b	mfptacr.w			; FA621E  stop timer A
	move.w	(sp)+,d0			; FA6222
	bsr.w	cnvrt				; FA6224  ticks -> BCD milliseconds
	cmp.w	#$205,d1			; FA6228  >= 205 ms: bad
	bge.w	badspd				; FA622C
	cmp.w	#$195,d1			; FA6230  > 195 ms: good
	bgt.w	hilosp				; FA6234
badspd:
	move.w	#$500,palette.w			; FA6238  red
hilosp:
	cmp.w	spmax.w,d1			; FA623E  new max?
	bls.w	spcmp1				; FA6242
	move.w	d1,spmax.w			; FA6246
spcmp1:
	cmp.w	spmin.w,d1			; FA624A  new min?
	bhi.w	spdsp				; FA624E
	move.w	d1,spmin.w			; FA6252
spdsp:
	move.w	d1,-(sp)			; FA6256
	moveq	#0,d0				; FA6258
	moveq	#4,d1				; FA625A
	bsr.w	move_cursor			; FA625C
	move.w	spmax.w,d1			; FA6260
	bsr.w	dspwrd				; FA6264  dspwrd max
	bsr.w	dsptab				; FA6268
	move.w	spmin.w,d1			; FA626C
	bsr.w	dspwrd				; FA6270  dspwrd min
	bsr.w	dsptab				; FA6274
	move.w	(sp)+,d1			; FA6278
	bsr.w	dspwrd				; FA627A  dspwrd current
	bsr.w	crlf				; FA627E
	bsr.w	constat				; FA6282  constat: repeat until any key
	tst.w	d0				; FA6286
	beq.w	spdrpt				; FA6288
endspd:
	bsr.w	conin				; FA628C
	moveq	#13,d0				; FA6290
	bsr.w	disint				; FA6292  disint: disable timer A interrupt
	bsr.w	flopini				; FA6296  flopini: re-select, then deselect via VBL
	bra.w	floptst				; FA629A
sptimo:
	lea.l	tomsg.l,a5			; FA629E
	bsr.w	dspmsg				; FA62A4
	move.w	#$500,palette.w			; FA62A8  red
	bra.s	endspd				; FA62AE

; cnvrt: convert to milliseconds (ticks x .651 = ms)
; in : d0.w = period in timer A ticks (651 us each)
; out: d0.w = d1 = decimal (BCD) milliseconds, rounded
cnvrt:
	andi.w	#$ffff,d0			; FA62B0
	move.l	#$28b,d2			; FA62B4  651 us per tick
	mulu.w	d2,d0				; FA62BA
	move.l	#$3e8,d2			; FA62BC  /1000 -> ms
	divu.w	d2,d0				; FA62C2
	bsr.w	rndoff				; FA62C4
	bsr.w	cnvdec				; FA62C8  cnvdec: to BCD in d1
	rts					; FA62CC

; rndoff: round the result of a division
; in : d0 = remainder:quotient, d2 = divisor
rndoff:
	swap	d0				; FA62CE
	lsr.w	#1,d2				; FA62D0  half the divisor
	cmp.w	d2,d0				; FA62D2  remainder < half: round down
	blt.w	rnd1				; FA62D4
	swap	d0				; FA62D8
	addi.w	#1,d0				; FA62DA
rnd2:
	andi.l	#$ffff,d0			; FA62DE
	rts					; FA62E4
rnd1:
	swap	d0				; FA62E6
	bra.s	rnd2				; FA62E8

; ticka: MFP timer A interrupt (channel 13, vector $134)
; Counts a_timer; clears ISRA bit 5 by hand (MFP in software-EOI mode).
ticka:
	addi.w	#1,a_timer.w			; FA62EA  a_timer++
	bclr	#5,mfpisra.w			; FA62F0  end of interrupt: clear in-service bit
	rte					; FA62F6

; wtindh: wait for index high (FDC status bit 1 = 1)
; out: d5.w = 0 on timeout. d5 is loaded with 100000 but counted with
; subq.w, so the timeout is really $86A0 = 34464 polls.
wtindh:
	move.l	#$186a0,d5			; FA62F8  100000 (but counted as a word)
wtidh0:
	move.w	#$80,(a6)			; FA62FE  select 1772 status register
	bsr.w	rdiskctl			; FA6302
	btst	#1,d0				; FA6306  status bit 1 = index pulse
	bne.w	wtidhx				; FA630A
	subq.w	#1,d5				; FA630E  word count: times out after 34464
	bne.s	wtidh0				; FA6310
wtidhx:
	rts					; FA6312

; wtindl: wait for index low (FDC status bit 1 = 0)
; out: d5.w = 0 on timeout (34464 polls, see wtindh)
wtindl:
	move.l	#$186a0,d5			; FA6314  100000 (but counted as a word)
wtidl0:
	move.w	#$80,(a6)			; FA631A  select 1772 status register
	bsr.w	rdiskctl			; FA631E
	btst	#1,d0				; FA6322  status bit 1 = index pulse
	beq.w	wtidlx				; FA6326
	subq.w	#1,d5				; FA632A  word count: times out after 34464
	bne.s	wtidl0				; FA632C
wtidlx:
	rts					; FA632E

; flptst7: Test 7 - Install disk drives: prompt for A and B type
; ('1' single sided, '2' double sided, '3' high density, else none).
flptst7:
	bsr.w	clearsc				; FA6330
	lea.l	instlm.l,a5			; FA6334
	bsr.w	dspmsg				; FA633A
	lea.l	drvam.l,a5			; FA633E
	bsr.w	instlf				; FA6344
	move.b	d2,driva.w			; FA6348  driva
	lea.l	drvbm.l,a5			; FA634C
	bsr.w	instlf				; FA6352
	move.b	d2,drivb.w			; FA6356  drivb
	bra.w	floptst				; FA635A

; chkside: check how many sides
; out: d0 = 0 (restore failed / cannot write), 1 or 2 (from fsidsel)
chkside:
	bsr.w	flopini				; FA635E
	bne.s	chksd1				; FA6362
	move.b	#1,sidtst.w			; FA6364  sidtst: no error messages
	bsr.w	fsidsel				; FA636A
	clr.b	sidtst.w			; FA636E
	rts					; FA6372
chksd1:
	clr.w	d0				; FA6374
	rts					; FA6376

; chkflp: check floppy configuration (Falcon chkflp, with drive B)
; out: driva/drivb ($27E/$27F): bit7 drive present (restore won),
;      bit6 high density (A only), bit0 side 0 writable, bit1 side 1.
; 1. Restore A, restore B; neither -> 'No floppies'.
; 2. Drive A: FDC clock 16 MHz/HD ($FFFF860E = 3), bit6 set, ftsthi
;    (format+read track 79 with 18 sectors). Fail -> $FFFF860E = 0,
;    bit6 cleared (DD).
; 3. fsidsel on A (and B): 0 -> 'Cannot write drive x', erflg=1, red.
; Sets erflg0/erflg1. Messages suppressed by sidtst only for drive A.
chkflp:
	lea.l	chkflpm.l,a5			; FA6378
	bsr.w	dsptst				; FA637E
	clr.b	driva.w				; FA6382  driva = 0
	clr.b	drivb.w				; FA6386  drivb = 0
	clr.w	fdev.w				; FA638A
	bsr.w	flopini				; FA638E  restore drive A
	tst.w	d0				; FA6392
	bne.s	chkfl1				; FA6394
	bset	#7,driva.w			; FA6396  drive A is there
chkfl1:
	move.w	#1,fdev.w			; FA639C
	bsr.w	flopini				; FA63A2  restore drive B
	tst.w	d0				; FA63A6
	bne.s	chkfl2				; FA63A8
	bset	#7,drivb.w			; FA63AA  drive B is there
chkfl2:
	tst.b	driva.w				; FA63B0
	bne.s	chka				; FA63B4
	tst.b	drivb.w				; FA63B6
	bne.s	chkb				; FA63BA
	lea.l	nodrivm.l,a5			; FA63BC
	bsr.w	dsptst				; FA63C2
	move.l	#vblank,vblvec.w		; FA63C6  restore normal VBL routine
	rts					; FA63CE
chka:
	move.b	#1,sidtst.w			; FA63D0  sidtst: just checking
	clr.w	fdev.w				; FA63D6
	move.w	#3,fdcdens.w			; FA63DA  FDC clock 16 MHz + HD mode (bit 1)
	bset	#6,driva.w			; FA63E0  assume HD (18 sectors/track)
	bsr.w	ftsthi				; FA63E6  format+read track 79 at 18 spt
	beq.s	chka0				; FA63EA
	move.w	#0,fdcdens.w			; FA63EC  failed: 8 MHz clock, DD
	bclr	#6,driva.w			; FA63F2  9 sectors/track
chka0:
	bsr.w	fsidsel				; FA63F8  test side select
	tst.w	d0				; FA63FC
	beq.s	chka3				; FA63FE
	cmp.b	#1,d0				; FA6400
	beq.s	chka1				; FA6404
	ori.b	#3,driva.w			; FA6406  double sided
	bra.s	chkb				; FA640C
chka1:
	ori.b	#1,driva.w			; FA640E  single sided
	bra.s	chkb				; FA6414
chka3:
	lea.l	wrtdska.l,a5			; FA6416
	bsr.w	dspmsg				; FA641C
	move.b	#1,erflg0.w			; FA6420  erflg0
	move.w	#$500,palette.w			; FA6426  red
	ori.b	#$80,driva.w			; FA642C  present but not writable
chkb:
	btst	#7,drivb.w			; FA6432
	beq.s	nflop				; FA6438
	move.w	#1,fdev.w			; FA643A
	bsr.w	fsidsel				; FA6440  test side select on B
	tst.w	d0				; FA6444
	beq.s	chkb1				; FA6446
	cmp.b	#1,d0				; FA6448
	beq.s	chkb2				; FA644C
	move.b	#3,drivb.w			; FA644E  double sided (move: clears bit 7)
	bra.s	nflop				; FA6454
chkb2:
	move.b	#1,drivb.w			; FA6456  single sided
	bra.s	nflop				; FA645C
chkb1:
	lea.l	wrtdskb.l,a5			; FA645E
	bsr.w	dspmsg				; FA6464
	move.b	#1,erflg1.w			; FA6468  erflg1
	move.w	#$500,palette.w			; FA646E  red
	move.b	#$80,drivb.w			; FA6474
nflop:
	clr.b	sidtst.w			; FA647A  enable messages again
	bsr.w	clr2lin				; FA647E  clr2lin: clean up messages
	rts					; FA6482

; instlf: get input for floppy type
; in : a5 = drive message
; out: d2 = 1 single sided, 3 double sided, $43 high density, 0 none
instlf:
	bsr.w	dspmsg				; FA6484
	clr.b	d2				; FA6488
	bsr.w	conin				; FA648A  conin
	cmpi.b	#$31,d0				; FA648E  '1'
	bne.s	instlb				; FA6492
	move.b	#1,d2				; FA6494
	move.w	d0,d1				; FA6498
	bsr.w	ascii_out			; FA649A
	bra.s	instlx				; FA649E
instlb:
	cmpi.b	#$32,d0				; FA64A0  '2'
	bne.s	instld				; FA64A4
	move.b	#3,d2				; FA64A6
	move.w	d0,d1				; FA64AA
	bsr.w	ascii_out			; FA64AC
instld:
	cmpi.b	#$33,d0				; FA64B0  '3' (also reached after '2')
	bne.s	instlx				; FA64B4
	move.b	#$43,d2				; FA64B6  high density + double sided
	move.w	d0,d1				; FA64BA
	bsr.w	ascii_out			; FA64BC
instlx:
	bsr.w	crlf				; FA64C0
	rts					; FA64C4

; dspop: display current floppy operation, side and track
; at column 22 of line fdev (0 = drive A, 1 = drive B).
; in : a5 = operation message
dspop:
	bsr.w	escjs				; FA64C6  save cursor
	moveq	#22,d0				; FA64CA  column 22, line = fdev
	move.w	fdev.w,d1			; FA64CC
	bsr.w	move_cursor			; FA64D0
	bsr.w	dspmsg				; FA64D4
	bsr.w	dspsid				; FA64D8
	bsr.w	dsptrk				; FA64DC
	bsr.w	crlf				; FA64E0
	bsr.w	escks				; FA64E4  restore cursor
	rts					; FA64E8

; dspsct: display current sector (csect)
dspsct:
	lea.l	sectm.l,a5			; FA64EA
	bsr.w	dspmsg				; FA64F0
	move.w	csect.w,d0			; FA64F4
	bsr.w	cnvdec				; FA64F8
	bsr.w	dspbyt				; FA64FC
	bsr.w	dspspc				; FA6500
	rts					; FA6504

; dsptrk: display current track (ftrk), clear 10 spaces
dsptrk:
	lea.l	trackm.l,a5			; FA6506
	bsr.w	dspmsg				; FA650C
	move.w	ftrk.w,d0			; FA6510
	bsr.w	cnvdec				; FA6514
	bsr.w	dspbyt				; FA6518  dspbyt
	moveq	#10,d1				; FA651C  clear 10 spaces
	bsr.w	dspspcs				; FA651E
	rts					; FA6522

; dspsid: display current side (fsid)
dspsid:
	lea.l	sidmsg.l,a5			; FA6524
	bsr.w	dspmsg				; FA652A
	move.w	fsid.w,d1			; FA652E
	bsr.w	dspasc				; FA6532
	bsr.w	dspspc				; FA6536
	rts					; FA653A

; dspdrv: display 'Disk A:' or 'Disk B:' per fdev
dspdrv:
	lea.l	drvbm.l,a5			; FA653C
	tst.w	fdev.w				; FA6542
	bne.s	dspdr0				; FA6546
	lea.l	drvam.l,a5			; FA6548
dspdr0:
	bsr.w	dspmsg				; FA654E
	rts					; FA6552

; ftsthi: test for high density drive (drive A)
; Format track 79 side 0 with fcnt from setden (18 if driva bit6), then
; read it back. out: NE if error.
ftsthi:
	move.w	#$e5e5,fdat.w			; FA6554
	move.w	#1,fint.w			; FA655A
	move.w	#$4f,ftrk.w			; FA6560  track 79
	move.w	#0,fsid.w			; FA6566
	bsr.w	setden				; FA656C  setden: fcnt 9 or 18
	bsr.w	flopfmt				; FA6570  format side 0
	bne.s	ftsthix				; FA6574
	bsr.w	floprd				; FA6576  read it
ftsthix:
	rts					; FA657A

; fsidsel: test side select (from chkflp)
; Format track 79 side 0 (9 or 18 spt), write sector 1, then fsidsl0.
; out: d0 = 0 can't write side 0, 1 only side 0, 2 both sides
fsidsel:
	move.w	#$e5e5,fdat.w			; FA657C
	move.w	#1,fint.w			; FA6582
	move.w	#$4f,ftrk.w			; FA6588  last track
	move.w	#0,fsid.w			; FA658E
	move.w	#9,fcnt.w			; FA6594
	bsr.w	setden				; FA659A
	bsr.w	fmt_trk				; FA659E  format side 0
	tst.w	d0				; FA65A2
	beq.s	fsdsl				; FA65A4
	moveq	#0,d0				; FA65A6  0 good sides
	rts					; FA65A8
fsdsl:
	bsr.w	fillbuf				; FA65AA  data unique for this sector
	move.w	#1,fsct.w			; FA65AE  sector 1
	move.w	#1,fcnt.w			; FA65B4  only 1
	bsr.w	flopwr				; FA65BA  write it
	tst.w	d0				; FA65BE
	beq.s	fsidsl0				; FA65C0
	moveq	#0,d0				; FA65C2
	rts					; FA65C4

; fsidsl0: format track 79 side 1, then read sector 1 of side 0.
; out: d0 = 1 if side 1 format or side 0 read fails, else 2.
; Note: no data compare; relies on side 0 still being readable.
fsidsl0:
	move.w	#1,fsid.w			; FA65C6  side 1
	move.w	#$4f,ftrk.w			; FA65CC
	bsr.w	setden				; FA65D2
	bsr.w	fmt_trk				; FA65D6  format side 1
	tst.w	d0				; FA65DA
	bne.s	fsidsl1				; FA65DC
	move.w	#0,fsid.w			; FA65DE  side 0
	move.w	#1,fcnt.w			; FA65E4
	bsr.w	rd_trk				; FA65EA  read side 0 sector 1
	tst.w	d0				; FA65EE
	bne.s	fsidsl1				; FA65F0
	moveq	#2,d0				; FA65F2  both sides ok
	rts					; FA65F4
fsidsl1:
	moveq	#1,d0				; FA65F6  side 0 only
	rts					; FA65F8

; tstdrv: test a drive (fdev)
; Restore; test side 0 (tstsid); if double sided, fsidsl0 side check.
; out: erflg0/erflg1 set on failure
tstdrv:
	bsr.w	flopini				; FA65FA  initialize floppy (restore)
	tst.w	d0				; FA65FE
	bne.s	finit				; FA6600
	move.w	#0,fsid.w			; FA6602
	bsr.w	tstsid				; FA6608  test side 0
	bne.s	tstdrve				; FA660C
	lea.l	driva.w,a0			; FA660E  driva/drivb
	move.w	fdev.w,d0			; FA6612
	move.b	(a0,d0.w),d1			; FA6616
	btst	#1,d1				; FA661A  double sided?
	beq.s	tstdrve				; FA661E
	bsr.s	fsidsl0				; FA6620  test side select
	cmpi.b	#2,d0				; FA6622
	beq.s	tstdrve				; FA6626
	cmpi.b	#0,d0				; FA6628
	beq.s	tstdr2				; FA662C
	cmpi.w	#0,curr_err.w			; FA662E  curr_err set?
	beq.s	tstdr2				; FA6634
	lea.l	fsiderr.l,a5			; FA6636  'FC Side select error'
	bsr.w	dspmsg				; FA663C
tstdr2:
	lea.l	erflg0.w,a0			; FA6640
	clr.l	d0				; FA6644
	move.w	fdev.w,d0			; FA6646
	move.b	#$1,(a0,d0.w)			; FA664A  set erflg
tstdrve:
	rts					; FA6650

; finit: initialisation (restore) failure: offline message
finit:
	tst.w	fdev.w				; FA6652
	bne.s	finit0				; FA6656
	bsr.w	offlina				; FA6658
	move.b	#1,erflg0.w			; FA665C  erflg0
	rts					; FA6662
finit0:
	bsr.w	offlinb				; FA6664
	move.b	#1,erflg1.w			; FA6668  erflg1
	rts					; FA666E

; tstsid: test one side: format, write, read tracks 0, 1, 79
; (trktbl). Reads go to rbuf $4000 and are compared with fillbuf.
; out: NE on error (message already displayed)
tstsid:
	move.w	#1,fint.w			; FA6670  interleave
	bsr.w	setden				; FA6676  setden
	clr.b	index1.w			; FA667A
	moveq	#0,d0				; FA667E
tstsd1:
	lea.l	trktbl.l,a0			; FA6680  trktbl: 0, 1, 79
	move.b	index1.w,d0			; FA6686
	move.b	(a0,d0.w),$709.w		; FA668A
	bsr.w	fmt_trk				; FA6690  format a track
	tst.w	d0				; FA6694
	beq.s	tstsd2				; FA6696
	rts					; FA6698
tstsd2:
	bsr.w	fillbuf				; FA669A  fillbuf
	move.w	#1,fsct.w			; FA669E  sector 1
	bsr.w	wrt_trk				; FA66A4  write the track
	tst.w	d0				; FA66A8
	beq.s	tstsd3				; FA66AA
	rts					; FA66AC
tstsd3:
	addi.b	#1,index1.w			; FA66AE
	cmpi.b	#3,index1.w			; FA66B4
	bne.s	tstsd1				; FA66BA
	clr.b	index1.w			; FA66BC
	moveq	#0,d0				; FA66C0
trkrd:
	lea.l	trktbl.l,a0			; FA66C2
	move.b	index1.w,d0			; FA66C8
	move.b	(a0,d0.w),$709.w		; FA66CC
	move.l	#$4000,fbuf.w			; FA66D2  fbuf = rbuf
	clr.w	hrderr.w			; FA66DA  hrderr = 0
	bsr.w	rd_trk				; FA66DE  read sectors, report errors, retry
	tst.w	d0				; FA66E2
	beq.s	trkrd2				; FA66E4
	rts					; FA66E6
trkrd2:
	bsr.w	cmpdata				; FA66E8  compare data
	bne.s	dspinfo				; FA66EC
	addi.b	#1,index1.w			; FA66EE
	cmpi.b	#3,index1.w			; FA66F4
	bne.s	trkrd				; FA66FA
	rts					; FA66FC

; dspinfo: display drive, side and track; return NE (ccr = 0)
; Also the fcmp exit of the compare paths.
dspinfo:
	bsr.w	dspdrv				; FA66FE
	bsr.w	dspsid				; FA6702
	bsr.w	dsptrk				; FA6706
	move.w	#0,ccr				; FA670A  return NE
	rts					; FA670E

; tstrnd: write a track selected at random, then read it
; Track = TADR & $3F (so only 0-63 are ever chosen). Up to 3 tries to find
; a track that formats. Fail sets bit 2 of erflg0/erflg1.
tstrnd:
	move.b	#3,tempb.w			; FA6710  number of attempts
	move.b	mfptadr.w,d0			; FA6716  random number from timer A count
	andi.w	#$3f,d0				; FA671A  0..63 (so tracks 64-79 never chosen)
	cmpi.b	#$4f,d0				; FA671E
	bgt.s	tstrnd				; FA6722
	move.w	d0,ftrk.w			; FA6724
	move.w	#1,fsct.w			; FA6728
	bsr.w	setden				; FA672E
	bsr.w	fmt_trk				; FA6732  format
	tst.w	d0				; FA6736
	beq.s	trnd1				; FA6738
	subi.b	#1,tempb.w			; FA673A  bad: try another track
	bne.s	tstrnd				; FA6740
trnd1:
	bsr.w	fillbuf				; FA6742
	bsr.w	wrt_trk				; FA6746  write the track
	tst.w	d0				; FA674A
	bne.s	rnd_fal				; FA674C
	move.l	#$4000,fbuf.w			; FA674E  fbuf = rbuf
	bsr.w	rd_trk				; FA6756  read the track
	tst.w	d0				; FA675A
	bne.s	rnd_fal				; FA675C
	bsr.w	cmpdata				; FA675E  compare data
	bne.s	dspinfo				; FA6762
	rts					; FA6764
rnd_fal:
	tst.w	fdev.w				; FA6766
	beq.s	rndfl1				; FA676A
	bset	#2,erflg1.w			; FA676C  erflg1 bit 2: random track failed
	rts					; FA6772
rndfl1:
	bset	#2,erflg0.w			; FA6774  erflg0 bit 2: random track failed
	rts					; FA677A

; setden: set sectors/track according to density of drive
; out: fcnt = 18 if fdev = 0 and driva bit 6, else 9
setden:
	move.w	#9,fcnt.w			; FA677C
	tst.w	fdev.w				; FA6782
	bne.s	stden0				; FA6786
	btst	#6,driva.w			; FA6788  drive A high density?
	beq.s	stden0				; FA678E
	move.w	#$12,fcnt.w			; FA6790  18 sectors/track
stden0:
	rts					; FA6796

; dspfail: display error message after read/write error,
; and drive, side and track.
; in : curr_err   out: d0.w = curr_err
dspfail:
	move.w	curr_err.w,d0			; FA6798  curr_err
	tst.w	d0				; FA679C
	beq.w	frtxit				; FA679E
	dc.w	$0c00,$fffa			; FA67A2  cmpi.b #$fa, d0  [hi byte $ff] e_seek -6
	bne.s	frt0				; FA67A6
	lea.l	fseek.l,a5			; FA67A8
	bra.w	frtret				; FA67AE
frt0:
	dc.w	$0c00,$ffef			; FA67B2  cmpi.b #$ef, d0  [hi byte $ff] e_dmasta -17
	bne.s	frt1				; FA67B6
	lea.l	fdmasta.l,a5			; FA67B8
	bra.w	frtret				; FA67BE
frt1:
	dc.w	$0c00,$fff8			; FA67C2  cmpi.b #$f8, d0  [hi byte $ff] e_rnf -8
	bne.s	frt2				; FA67C6
	lea.l	frnf.l,a5			; FA67C8
	bra.w	frtret				; FA67CE
frt2:
	dc.w	$0c00,$fffc			; FA67D2  cmpi.b #$fc, d0  [hi byte $ff] e_crc -4
	bne.s	frt3				; FA67D6
	lea.l	fcrc.l,a5			; FA67D8
	bra.s	frtret				; FA67DE
frt3:
	dc.w	$0c00,$ffee			; FA67E0  cmpi.b #$ee, d0  [hi byte $ff] e_dmacnt -18
	bne.s	frt4				; FA67E4
	lea.l	fdmacnt.l,a5			; FA67E6
	bra.s	frtret				; FA67EC
frt4:
	dc.w	$0c00,$fffe			; FA67EE  cmpi.b #$fe, d0  [hi byte $ff] e_nready -2 (timeout)
	bne.s	frt5				; FA67F2
	lea.l	notrdy.l,a5			; FA67F4
	bra.s	frtret				; FA67FA
frt5:
	dc.w	$0c00,$fff3			; FA67FC  cmpi.b #$f3, d0  [hi byte $ff] e_wp -13
	bne.s	frt6				; FA6800
	lea.l	wperr.l,a5			; FA6802
	bra.s	frtret				; FA6808
frt6:
	dc.w	$0c00,$fff1			; FA680A  cmpi.b #$f1, d0  [hi byte $ff] e_ld -15
	bne.s	frt7				; FA680E
	lea.l	lostd.l,a5			; FA6810
	bra.s	frtret				; FA6816
frt7:
	dc.w	$0c00,$fff5			; FA6818  cmpi.b #$f5, d0  [hi byte $ff] e_read -11
	bne.s	frt8				; FA681C
	lea.l	rdfal.l,a5			; FA681E
	bra.s	frtret				; FA6824
frt8:
	dc.w	$0c00,$fff0			; FA6826  cmpi.b #$f0, d0  [hi byte $ff] e_badsects -16
	bne.s	frt9				; FA682A
	lea.l	badsctm.l,a5			; FA682C
	bsr.w	dspmsg				; FA6832
	bsr.w	dspinfo				; FA6836
	lea.l	sectm.l,a5			; FA683A
	bsr.w	dspmsg				; FA6840
	movea.l	cdma.w,a2			; FA6844  bad sector list (cdma)
frt8a:
	move.w	(a2)+,d1			; FA6848  print bad sectors
	beq.s	frtret0				; FA684A
	bsr.w	dspbyt				; FA684C
	bsr.w	dspspc				; FA6850
	bra.s	frt8a				; FA6854
frt9:
	lea.l	wrtfal.l,a5			; FA6856  by default, its write error
frtret:
	bsr.w	dspmsg				; FA685C
	bsr.w	dspinfo				; FA6860
frtret0:
	bsr.w	crlf				; FA6864
frtxit:
	move.w	curr_err.w,d0			; FA6868
	rts					; FA686C

; fillbuf: fill write buffer $2000 with 9 sectors of test data.
; Per 512-byte sector: byte0 = bit7 drive, bit6 side, bits5-0 cycle (+1
; per sector); byte1 = track; byte2 = sector (fsct); byte3 = random byte
; of this pass; then 254 words counting up from $BDC6 ('worst case').
fillbuf:
	movea.l	#$2000,a0			; FA686E  wbuf
	move.w	#$bdc6,d4			; FA6874  worst case data
	move.b	fsct_lo.w,d1			; FA6878  sector (fsct low byte)
	move.b	cycle_lo.w,d0			; FA687C  cycle low byte
	andi.b	#$3f,d0				; FA6880  clear bits 6 & 7
	tst.w	fdev.w				; FA6884
	beq.s	LFA688E				; FA6888
	bset	#7,d0				; FA688A  bit 7: drive B
LFA688E:
	tst.w	fsid.w				; FA688E
	beq.s	LFA6898				; FA6892
	bset	#6,d0				; FA6894  bit 6: side 1
LFA6898:
	moveq	#8,d2				; FA6898  9 sectors
flbf3:
	move.l	#$fd,d3				; FA689A  254 words after 4 header bytes
	move.b	d0,(a0)+			; FA68A0  1st byte = drive and side
	move.b	ftrk.w,(a0)+			; FA68A2  2nd byte = track
	move.b	d1,(a0)+			; FA68A6  3rd byte = sector
	move.b	rndbyt.w,(a0)+			; FA68A8  4th byte = random number each pass
flbf4:
	move.w	d4,(a0)+			; FA68AC
	add.w	#1,d4				; FA68AE
	dbra	d3,flbf4			; FA68B2
	addq.w	#1,d0				; FA68B6  next sector
	dbra	d2,flbf3			; FA68B8
	rts					; FA68BC

; filla/fillb: fill write buffer $2000 with $1200 bytes of $AA or $BB
; (interchange test)
filla:
	move.w	#$aaaa,d1			; FA68BE
	bra.s	fillab				; FA68C2
fillb:
	move.w	#$bbbb,d1			; FA68C4
fillab:
	move.l	#$11ff,d0			; FA68C8  4608 bytes = 9 sectors
	lea.l	savbuf.w,a0			; FA68CE
fillwb:
	move.b	d1,(a0)+			; FA68D2
	dbra	d0,fillwb			; FA68D4
	rts					; FA68D8

; cmpdata: compare data written with data read
; Rebuilds wbuf (fillbuf) and compares $2000-$31FF with $4000.. (9
; sectors). Mismatch: erflg0 bit 0, red, 'F6 Read compare error' with
; written/read words, track and sector; a key stops the compare.
cmpdata:
	bsr.s	fillbuf				; FA68DA  fill write buffer with correct pattern
	lea.l	savbuf.w,a0			; FA68DC
	lea.l	rbuf.w,a1			; FA68E0
cmpd1:
	cmpm.w	(a0)+,(a1)+			; FA68E4  compare write and read buffer
	beq.s	cmpd2				; FA68E6
	bset	#0,erflg0.w			; FA68E8  erflg0 bit 0 (even for drive B)
	move.w	#$500,palette.w			; FA68EE  red
	lea.l	daterr.l,a5			; FA68F4
	bsr.w	dspmsg				; FA68FA
	suba.l	#2,a0				; FA68FE
	suba.l	#2,a1				; FA6904
	move.w	(a0)+,d1			; FA690A
	bsr.w	dspwrd				; FA690C  written
	bsr.w	dspspc				; FA6910
	move.w	(a1)+,d1			; FA6914
	bsr.w	dspwrd				; FA6916  read
	bsr.w	dspspc				; FA691A
	bsr.w	dsptrk				; FA691E
	bsr.w	dspsct				; FA6922
	bsr.w	crlf				; FA6926
	movem.l	a0-a1,-(sp)			; FA692A
	bsr.w	constat				; FA692E  constat: key stops the compare
	movem.l	(sp)+,a0-a1			; FA6932
	tst.w	d0				; FA6936
	beq.s	cmpd2				; FA6938
	rts					; FA693A
cmpd2:
	cmpa.l	#$3200,a0			; FA693C  end of 9 sectors
	blt.s	cmpd1				; FA6942
	rts					; FA6944

; fmt_trk: format a track (flopfmt), display operation/status
; Clears then (on error) sets the badtrack entry (ftrk + 80*fsid).
; A single bad sector still passes (track is then skipped).
; out: d0 = error, EQ pass, NE fail (fmt_err+1, drive re-restored)
fmt_trk:
	lea.l	fmtmsg.l,a5			; FA6946  'Formatting'
	bsr.w	dspop				; FA694C
	lea.l	badtrack.w,a2			; FA6950  badtrack table
	clr.l	d2				; FA6954
	move.w	ftrk.w,d2			; FA6956
	tst.w	fsid.w				; FA695A
	beq.s	LFA6964				; FA695E
	add.w	#$50,d2				; FA6960  side 1 entries at +80
LFA6964:
	clr.b	(a2,d2.w)			; FA6964  clear bad track flag
	bsr.w	flopfmt				; FA6968  format a track
	tst.w	d0				; FA696C
	beq.s	fmtt4				; FA696E
	tst.b	sidtst.w			; FA6970  sidtst: just return failure
	beq.s	fmtt5				; FA6974
	rts					; FA6976
fmtt5:
	lea.l	badtrack.w,a2			; FA6978
	clr.l	d2				; FA697C
	move.w	ftrk.w,d2			; FA697E
	tst.w	fsid.w				; FA6982
	beq.s	LFA698C				; FA6986
	add.w	#$50,d2				; FA6988
LFA698C:
	move.b	#$ff,(a2,d2.w)			; FA698C  flag bad track
	bsr.w	dspfail				; FA6992  display the error
	move.w	curr_err.w,d0			; FA6996
	cmpi.w	#$fff0,curr_err.w		; FA699A  bad sectors?
	bne.s	fmtt3				; FA69A0
	movea.l	cdma.w,a2			; FA69A2
	adda.l	#2,a2				; FA69A6
	tst.w	(a2)				; FA69AC  more than 1 bad sector?
	beq.s	fmtt4				; FA69AE
fmtt3:
	bsr.w	set_err				; FA69B0  set flag and red screen
	addi.w	#1,fmt_err.w			; FA69B4  fmt_err++
	move.w	d0,-(sp)			; FA69BA
	bsr.w	flopini				; FA69BC  re-initialize (restore)
	move.w	(sp)+,d0			; FA69C0
	andi.b	#$1b,ccr			; FA69C2  clear Z: return NE
fmtt4:
	rts					; FA69C6

; wrt_trk: write track from wbuf $2000 (skipped if bad track)
; On error: restore and one retry; second failure = 'Hard error',
; first failure only = 'Soft Error'. out: d0.w = error
wrt_trk:
	move.l	#$2000,fbuf.w			; FA69C8  fbuf = wbuf
	clr.w	hrderr.w			; FA69D0
	lea.l	badtrack.w,a2			; FA69D4
	clr.l	d2				; FA69D8
	move.w	ftrk.w,d2			; FA69DA
	tst.w	fsid.w				; FA69DE
	beq.s	LFA69E8				; FA69E2
	add.w	#$50,d2				; FA69E4
LFA69E8:
	tst.b	(a2,d2.w)			; FA69E8  bad track? skip (d0 not cleared)
	bne.s	wrtt4				; FA69EC
	lea.l	wrtmsg.l,a5			; FA69EE  'Writing'
	bsr.w	dspop				; FA69F4
	bsr.w	fillbuf				; FA69F8
wrtt2:
	bsr.w	flopwr				; FA69FC  write fcnt sectors
	tst.w	d0				; FA6A00
	beq.s	wrtt4				; FA6A02
	bsr.w	dspfail				; FA6A04
	move.w	d0,-(sp)			; FA6A08
	bsr.w	flopini				; FA6A0A  restore
	move.w	(sp)+,d0			; FA6A0E
	addi.w	#1,wrt_err.w			; FA6A10  wrt_err++
	tst.w	hrderr.w			; FA6A16  prev. error same track?
	beq.s	wrtt3				; FA6A1A
	bsr.w	set_err				; FA6A1C
	lea.l	harder.l,a5			; FA6A20  'Hard error'
	bsr.w	dspmsg				; FA6A26
	bra.s	wrtt5				; FA6A2A
wrtt3:
	move.w	#1,hrderr.w			; FA6A2C  if fail again, hard error
	bra.s	wrtt2				; FA6A32
wrtt4:
	tst.w	hrderr.w			; FA6A34
	beq.s	wrtt5				; FA6A38
	lea.l	sfterrm.l,a5			; FA6A3A  'Soft Error'
	bsr.w	dspmsg				; FA6A40
wrtt5:
	rts					; FA6A44

; rd_trk: read track into rbuf $4000 (bad tracks pass)
; On error: restore and one retry ('Soft Error' / 'Hard error').
; out: d0.w = error, EQ if pass
rd_trk:
	move.l	#$4000,fbuf.w			; FA6A46  fbuf = rbuf
	lea.l	badtrack.w,a2			; FA6A4E
	clr.l	d2				; FA6A52
	move.w	ftrk.w,d2			; FA6A54
	tst.w	fsid.w				; FA6A58
	beq.s	LFA6A62				; FA6A5C
	add.w	#$50,d2				; FA6A5E
LFA6A62:
	tst.b	(a2,d2.w)			; FA6A62  bad track? skip it (give a pass)
	bne.s	rd_pas				; FA6A66
	move.w	#0,hrderr.w			; FA6A68
	lea.l	rdmsg.l,a5			; FA6A6E  'Reading'
	bsr.w	dspop				; FA6A74
rdtk2:
	bsr.w	floprd				; FA6A78  read fcnt sectors
	tst.w	d0				; FA6A7C
	beq.s	rd_pas				; FA6A7E
	tst.b	sidtst.w			; FA6A80  sidtst: just return error
	beq.s	rdtk4				; FA6A84
	rts					; FA6A86
rdtk4:
	move.w	d0,-(sp)			; FA6A88
	bsr.w	dspfail				; FA6A8A
	bsr.w	flopini				; FA6A8E  restore
	move.w	(sp)+,d0			; FA6A92
	addi.w	#1,rd_err.w			; FA6A94  rd_err++
	tst.w	hrderr.w			; FA6A9A
	beq.s	rdtk3				; FA6A9E
	bsr.w	set_err				; FA6AA0
	lea.l	harder.l,a5			; FA6AA4  'Hard error'
	bsr.w	dspmsg				; FA6AAA
	rts					; FA6AAE
rdtk3:
	move.w	#1,hrderr.w			; FA6AB0  flag error and try again
	bra.s	rdtk2				; FA6AB6
rd_pas:
	clr.l	d0				; FA6AB8
	tst.w	hrderr.w			; FA6ABA
	beq.s	rdpas1				; FA6ABE
	lea.l	sfterrm.l,a5			; FA6AC0  'Soft Error'
	bsr.w	dspmsg				; FA6AC6
rdpas1:
	rts					; FA6ACA

; set_err: set erflg for fdev, red screen (hard error)
set_err:
	movem.l	d0/a0,-(sp)			; FA6ACC
	lea.l	erflg0.w,a0			; FA6AD0
	clr.l	d0				; FA6AD4
	move.w	fdev.w,d0			; FA6AD6
	move.b	#$1,(a0,d0.w)			; FA6ADA  erflg0/1 = 1
	move.w	#$500,palette.w			; FA6AE0  red
	movem.l	(sp)+,d0/a0			; FA6AE6
	rts					; FA6AEA

; offlinb/offlina: 'Disk x: F0 Not selected', red screen
offlinb:
	lea.l	drvbm.l,a5			; FA6AEC
	bra.s	offline				; FA6AF2
offlina:
	lea.l	drvam.l,a5			; FA6AF4
offline:
	bsr.w	dspmsg				; FA6AFA
	lea.l	offlin.l,a5			; FA6AFE  'F0 Not selected'
	bsr.w	dspmsg				; FA6B04
	bsr.w	crlf				; FA6B08
	move.w	#$500,palette.w			; FA6B0C  red
	rts					; FA6B12

; flopini: initialise floppy (fdev): seek rate 3, current track 0,
; floplock, select, then restore; if that fails seek to track 10 and
; restore again.
; out: d0 EQ if a drive answered (TRK00 seen), NE (e_seek) if not
flopini:
	lea.l	dsb0.w,a1			; FA6B14  dsb0
	tst.w	fdev.w				; FA6B18
	beq.s	fi_1				; FA6B1C
	lea.l	dsb1.w,a1			; FA6B1E  dsb1
fi_1:
	move.w	#3,2(a1)			; FA6B22  dseekrt = 3
	clr.w	0(a1)				; FA6B28  dcurtrack = 0: fake clean drive
	bsr.w	floplock			; FA6B2C  set up parameters
	bsr.w	select				; FA6B30  select drive and side
	move.w	#$ff00,0(a1)			; FA6B34  dcurtrack = recal (dirty)
	bsr.w	restore				; FA6B3A  attempt restore
	beq.s	fi_ok				; FA6B3E
	moveq	#10,d7				; FA6B40  attempt seek to track 10
	bsr.w	hseek1				; FA6B42
	bne.s	fi_nok				; FA6B46
	bsr.w	restore				; FA6B48  attempt restore after seek
fi_ok:
	beq.w	flopok				; FA6B4C
fi_nok:
	bra.w	flopfail			; FA6B50

; rdtrack: read a track (alignment test), data ignored
; Read-multiple ($90) from sector fsct with DMA count fcnt into $4000.
; Waits for INTRQ (timeout $40000 polls -> e_nready); then reads DMA
; status and FDC status but ignores both.
rdtrack:
	move.w	#$fff5,d0			; FA6B54  e_read
	move.l	#$4000,fbuf.w			; FA6B58  fbuf = rbuf
	bsr.w	floplock			; FA6B60
	bsr.w	select				; FA6B64
	bsr.w	go2track			; FA6B68  seek with verify
	bne.w	flopfail			; FA6B6C
	move.w	#$90,(a6)			; FA6B70  toggle DMA data direction
	move.w	#$190,(a6)			; FA6B74  (clears DMA status/FIFO)
	nop					; FA6B78
	move.w	#$90,(a6)			; FA6B7A  leave in READ, sector count reg
	move.w	ccount.w,dskctl.w		; FA6B7E  DMA sector count = fcnt
	move.w	#$80,(a6)			; FA6B84  select 1772 command register
	move.w	#$90,d7				; FA6B88  Read Sector, multiple
	bsr.w	wdiskctl			; FA6B8C
	move.l	#$40000,d7			; FA6B90  timeout count
	movea.l	edma.w,a2			; FA6B96
rdtrk2:
	btst	#5,mfp.w			; FA6B9A  1772 INTRQ (active low)?
	beq.s	rdtrk3				; FA6BA0
	subq.l	#1,d7				; FA6BA2
	bne.s	rdtrk2				; FA6BA4
	move.w	#$fffe,curr_err.w		; FA6BA6  e_nready: timeout
	bsr.w	reset1770			; FA6BAC  clobber 1772
	bra.w	flopfail			; FA6BB0
rdtrk3:
	move.w	#$90,(a6)			; FA6BB4  DMA status (ignored)
	move.w	(a6),d0				; FA6BB8
	move.w	#$80,(a6)			; FA6BBA  1772 status (ignored)
	bsr.w	rdiskctl			; FA6BBE
	bra.w	flopok				; FA6BC2

; floprd: read fcnt sectors from fsct, one Read Sector ($80) each
; Returns EQ (d0=0) or NE with d0 = e_read/e_nready/e_crc/e_rnf/e_seek/
; e_dmasta/e_dmacnt. After the last sector the DMA address registers
; must equal start + 512*count exactly, else e_dmacnt.
floprd:
	move.w	#$fff5,d0			; FA6BC6  e_read
	bsr.w	floplock			; FA6BCA
	bsr.w	select				; FA6BCE
	bsr.w	go2track			; FA6BD2  seek with verify
	bne.w	flopfail			; FA6BD6
frd1:
	move.w	#$90,(a6)			; FA6BDA  toggle DMA data direction
	move.w	#$190,(a6)			; FA6BDE  (clears DMA status/FIFO)
	nop					; FA6BE2
	move.w	#$90,(a6)			; FA6BE4  leave in READ, sector count reg
	move.w	ccount.w,dskctl.w		; FA6BE8  DMA sector count = sectors left
	move.w	#$80,(a6)			; FA6BEE  select 1772 command register
	move.w	#$80,d7				; FA6BF2  Read Sector, single
	bsr.w	wdiskctl			; FA6BF6
	move.l	#$40000,d7			; FA6BFA  timeout count
	movea.l	edma.w,a2			; FA6C00  a2 = expected end DMA address
frd2:
	btst	#5,mfp.w			; FA6C04  1772 INTRQ (active low)?
	beq.s	frd4				; FA6C0A
	subq.l	#1,d7				; FA6C0C
	bne.s	frd2				; FA6C0E
	move.w	#$fffe,curr_err.w		; FA6C10  e_nready: timeout
	bsr.w	reset1770			; FA6C16  clobber 1772
	bra.w	flopfail			; FA6C1A
frd4:
	move.w	#$90,(a6)			; FA6C1E  examine DMA status register
	move.w	(a6),d0				; FA6C22
	btst	#0,d0				; FA6C24  bit 0 = 1: no DMA error
	bne.s	frd4a				; FA6C28
	move.w	#$ffef,curr_err.w		; FA6C2A  e_dmasta
	bra.w	flopfail			; FA6C30
frd4a:
	move.w	#$80,(a6)			; FA6C34  examine 1772 status register
	bsr.w	rdiskctl			; FA6C38
	and.b	#$1c,d0				; FA6C3C  RNF, CRC, lost data?
	beq.s	frd5				; FA6C40
	bsr.w	err_bits			; FA6C42
	bra.w	flopfail			; FA6C46
frd5:
	addq.w	#1,csect.w			; FA6C4A  csect++
	addi.l	#$200,cdma.w			; FA6C4E  cdma += 512
	subq.w	#1,ccount.w			; FA6C56  more sectors?
	beq.s	frd6				; FA6C5A
	bsr.w	select1				; FA6C5C  next sector #, DMA pointer
	bra.w	frd1				; FA6C60
frd6:
	move.b	dmahigh.w,$7f5.w		; FA6C64  read hardware DMA pointer
	move.b	dmamid.w,$7f6.w			; FA6C6A
	move.b	dmalow.w,$7f7.w			; FA6C70
	cmpa.l	tmpdma.w,a2			; FA6C76  must equal start + 512*count
	beq.w	flopok				; FA6C7A
	move.w	#$ffee,curr_err.w		; FA6C7E  e_dmacnt: DMA stuck
	bra.w	flopfail			; FA6C84

; err_bits: set curr_err from 1772 status in d0
; bit6 WP -> -13, bit4 RNF -> -8, bit3 CRC -> -4, bit2 LD -> -15,
; else def_error. Uses d1.
err_bits:
	moveq	#-13,d1				; FA6C88  e_wp
	btst	#6,d0				; FA6C8A  write protect?
	bne.s	eb1				; FA6C8E
	moveq	#-8,d1				; FA6C90  e_rnf
	btst	#4,d0				; FA6C92  record not found?
	bne.s	eb1				; FA6C96
	moveq	#-4,d1				; FA6C98  e_crc
	btst	#3,d0				; FA6C9A  CRC error?
	bne.s	eb1				; FA6C9E
	moveq	#-15,d1				; FA6CA0  e_ld
	btst	#2,d0				; FA6CA2  lost data?
	bne.s	eb1				; FA6CA6
	move.w	def_error.w,d1			; FA6CA8  def_error
eb1:
	move.w	d1,curr_err.w			; FA6CAC
	rts					; FA6CB0

; flopwr: write fcnt sectors from fsct (Write Sector $A0 each)
; out: EQ won / NE (d0.l = error)
flopwr:
	moveq	#-10,d0				; FA6CB2  e_write
	bsr.w	floplock			; FA6CB4
	bsr.w	select				; FA6CB8
	bsr.w	go2track			; FA6CBC  seek with verify
	bne.w	flopfail			; FA6CC0
fwr1a:
	move.w	#$190,(a6)			; FA6CC4  toggle DMA chip to clear status
	move.w	#$90,(a6)			; FA6CC8
	move.w	#$190,(a6)			; FA6CCC  leave in WRITE, sector count reg
	move.w	#1,d7				; FA6CD0  DMA sector count = 1
	bsr.w	wdiskctl			; FA6CD4
	move.w	#$180,(a6)			; FA6CD8  select 1772 command register (write)
	move.w	#$a0,d7				; FA6CDC  Write Sector
	bsr.w	wdiskctl			; FA6CE0
	move.l	#$40000,d7			; FA6CE4  timeout count
fwr2:
	btst	#5,mfp.w			; FA6CEA  1772 INTRQ (active low)?
	beq.s	fwr4				; FA6CF0
	subq.l	#1,d7				; FA6CF2
	bne.s	fwr2				; FA6CF4
	move.w	#$fffe,curr_err.w		; FA6CF6  e_nready: timeout
	bsr.w	reset1770			; FA6CFC
	bra.w	flopfail			; FA6D00
fwr4:
	move.w	#$180,(a6)			; FA6D04  get 1772 status
	bsr.w	rdiskctl			; FA6D08
	bsr.w	err_bits			; FA6D0C
	and.b	#$5c,d0				; FA6D10  WP + RNF + CRC + lost data?
	bne.w	flopfail			; FA6D14
	addq.w	#1,csect.w			; FA6D18  csect++
	addi.l	#$200,cdma.w			; FA6D1C  cdma += 512
	subq.w	#1,ccount.w			; FA6D24
	beq.w	flopok				; FA6D28
	bsr.w	select1				; FA6D2C  next sector #, DMA pointer
	bra.s	fwr1a				; FA6D30

; flopfmt: format a track (fdat, fint, fsid, ftrk, fcnt, fdev)
; Hard seek (no verify), erase (write track of zeros), write track with
; the real format (fmtrack), then verify each sector (verify1).
; out: EQ = all sectors read back; else NE with e_badsects (-16) and a
; zero-terminated list of bad sector numbers at $2000.
; Interleave fint is stored but sectors are always 1..n in order.
flopfmt:
	moveq	#-10,d0				; FA6D32  e_write
	move.l	#$2000,fbuf.w			; FA6D34  fbuf = wbuf (prototype area)
	bsr.w	floplock			; FA6D3C
	bsr.w	select				; FA6D40
	move.w	fcnt.w,spt.w			; FA6D44  spt
	move.w	fint.w,interlv.w		; FA6D4A  interlv (never used)
	move.w	fdat.w,virgin.w			; FA6D50  virgin: sector fill data
	bsr.w	hseek				; FA6D56  hard seek to ctrack, no verify
	bne.w	flopfail			; FA6D5A
	move.w	ctrack.w,0(a1)			; FA6D5E  record current track
	bsr.w	erase				; FA6D64  erase current format (result ignored)
	move.w	#1,csect.w			; FA6D68  starting sector 1
	bsr.w	fmtrack				; FA6D6E  format track
	bne.w	flopfail			; FA6D72
	move.w	spt.w,ccount.w			; FA6D76  number of sectors to verify
	bsr.w	verify1				; FA6D7C  verify sectors
	movea.l	cdma.w,a2			; FA6D80
	tst.w	(a2)				; FA6D84  any bad sectors?
	beq.w	flopok				; FA6D86
	move.w	#$fff0,curr_err.w		; FA6D8A  e_badsects
	bra.w	flopfail			; FA6D90

; erase: write-track ($F0) of zeros: 60 + 9*606 + 1401 = 6915 bytes
; of $00 built at $2000. DMA sector count $1F so DMA never runs dry.
; Result is ignored by flopfmt.
erase:
	move.w	#$fff6,def_error.w		; FA6D94  def_error = e_write
	move.w	#1,d3				; FA6D9A
	movea.l	cdma.w,a2			; FA6D9E
	move.w	#$3b,d1				; FA6DA2  60 bytes (track lead-in)
	move.b	#0,d0				; FA6DA6
	bsr.w	wmult				; FA6DAA
	move.w	#$154d,d1			; FA6DAE  9*606 bytes (9 sectors worth)
	move.b	#0,d0				; FA6DB2
	bsr.w	wmult				; FA6DB6
	move.w	#$578,d1			; FA6DBA  1401 bytes end-of-track trailer
	move.b	#0,d0				; FA6DBE
	bsr.w	wmult				; FA6DC2
	move.b	cdma_low.w,dmalow.w		; FA6DC6  load DMA pointer: low first
	move.b	cdma_mid.w,dmamid.w		; FA6DCC
	move.b	cdma_hi.w,dmahigh.w		; FA6DD2  high byte last
	move.w	#$190,(a6)			; FA6DD8  toggle R/W flag
	move.w	#$90,(a6)			; FA6DDC  select sector-count register
	move.w	#$190,(a6)			; FA6DE0  write mode, sector count
	move.w	#$1f,d7				; FA6DE4  absurd sector count
	bsr.w	wdiskctl			; FA6DE8
	move.w	#$180,(a6)			; FA6DEC  select 1772 cmd register (write)
	move.w	#$f0,d7				; FA6DF0  Write Track (format)
	bsr.w	wdiskctl			; FA6DF4
	move.l	#$40000,d7			; FA6DF8  timeout count
erase1:
	btst	#5,mfp.w			; FA6DFE  1772 INTRQ (active low)?
	beq.s	erase2				; FA6E04
	subq.l	#1,d7				; FA6E06
	bne.s	erase1				; FA6E08
	move.w	#$fffe,curr_err.w		; FA6E0A  e_nready: timeout
	bsr.w	reset1770			; FA6E10
eraser:
	moveq	#1,d7				; FA6E14
	rts					; FA6E16
erase2:
	move.w	#$190,(a6)			; FA6E18  check DMA status bit
	move.w	(a6),d0				; FA6E1C
	btst	#0,d0				; FA6E1E  zero = DMA error (return NE)
	beq.s	eraser				; FA6E22
	move.w	#$180,(a6)			; FA6E24  get 1772 status
	bsr.w	rdiskctl			; FA6E28
	and.b	#$44,d0				; FA6E2C  write protect, lost data?
	beq.s	erase3				; FA6E30
	bsr.w	err_bits			; FA6E32
erase3:
	rts					; FA6E36

; fmtrack: build an IBM MFM track image at $2000 and write it ($F0)
; 60x$4E; per sector: 12x$00 3x$F5 $FE trk side sec $02 $F7, 22x$4E,
; 12x$00 3x$F5 $FB, 256 x virgin.w, $F7, 40x$4E; then 1401x$4E.
; (612 bytes/sector: 9 spt = 6969 bytes, 18 spt = 12477 bytes.)
; out: NE on timeout/DMA error, else flags from WP|LD check
fmtrack:
	move.w	csect.w,d3			; FA6E38  starting sector
	move.w	#$fff6,def_error.w		; FA6E3C  def_error = e_write
	movea.l	cdma.w,a2			; FA6E42
	move.w	#$3b,d1				; FA6E46  60 x $4E (track lead-in)
	move.b	#$4e,d0				; FA6E4A
	bsr.w	wmult				; FA6E4E
ot1:
	move.w	#$b,d1				; FA6E52  12 x $00
	clr.b	d0				; FA6E56
	bsr.w	wmult				; FA6E58
	move.w	#2,d1				; FA6E5C  3 x $F5 (writes A1 sync)
	move.b	#$f5,d0				; FA6E60
	bsr.w	wmult				; FA6E64
	move.b	#$fe,(a2)+			; FA6E68  $FE: ID address mark
	move.b	ctrack_lo.w,(a2)+		; FA6E6C  track#
	move.b	cside_lo.w,(a2)+		; FA6E70  side#
	move.b	d3,(a2)+			; FA6E74  sector#
	move.b	#2,(a2)+			; FA6E76  sector size 2 = 512
	move.b	#$f7,(a2)+			; FA6E7A  $F7: write CRC
	move.w	#$15,d1				; FA6E7E  22 x $4E
	move.b	#$4e,d0				; FA6E82
	bsr.w	wmult				; FA6E86
	move.w	#$b,d1				; FA6E8A  12 x $00
	clr.b	d0				; FA6E8E
	bsr.w	wmult				; FA6E90
	move.w	#2,d1				; FA6E94  3 x $F5
	move.b	#$f5,d0				; FA6E98
	bsr.w	wmult				; FA6E9C
	move.b	#$fb,(a2)+			; FA6EA0  $FB: data address mark
	move.w	#$ff,d1				; FA6EA4  256 x virgin.w = 512 bytes
ot2:
	move.b	virgin.w,(a2)+			; FA6EA8
	move.b	virgin_lo.w,(a2)+		; FA6EAC
	dbra	d1,ot2				; FA6EB0
	move.b	#$f7,(a2)+			; FA6EB4  $F7: write CRC
	move.w	#$27,d1				; FA6EB8  40 x $4E
	move.b	#$4e,d0				; FA6EBC
	bsr.w	wmult				; FA6EC0
	add.w	#1,d3				; FA6EC4  bump sector#
	subi.w	#1,ccount.w			; FA6EC8  more sectors?
	bne.s	ot1				; FA6ECE
	move.w	#$578,d1			; FA6ED0  1401 x $4E end-of-track trailer
	move.b	#$4e,d0				; FA6ED4
	bsr.w	wmult				; FA6ED8
	move.b	cdma_low.w,dmalow.w		; FA6EDC  load DMA pointer: low first
	move.b	cdma_mid.w,dmamid.w		; FA6EE2
	move.b	cdma_hi.w,dmahigh.w		; FA6EE8  high byte last
	move.w	#$190,(a6)			; FA6EEE  toggle R/W flag
	move.w	#$90,(a6)			; FA6EF2  select sector-count register
	move.w	#$190,(a6)			; FA6EF6  write mode, sector count
	move.w	#$1f,d7				; FA6EFA  absurd sector count
	bsr.w	wdiskctl			; FA6EFE
	move.w	#$180,(a6)			; FA6F02  select 1772 cmd register (write)
	move.w	#$f0,d7				; FA6F06  Write Track (format)
	bsr.w	wdiskctl			; FA6F0A
	move.l	#$40000,d7			; FA6F0E  timeout count
otw1:
	btst	#5,mfp.w			; FA6F14  1772 INTRQ (active low)?
	beq.s	otw2				; FA6F1A
	subq.l	#1,d7				; FA6F1C
	bne.s	otw1				; FA6F1E
	move.w	#$fffe,curr_err.w		; FA6F20  e_nready: timeout
	bsr.w	reset1770			; FA6F26
oterr:
	moveq	#1,d7				; FA6F2A
	rts					; FA6F2C
otw2:
	move.w	#$190,(a6)			; FA6F2E  check DMA status bit
	move.w	(a6),d0				; FA6F32
	btst	#0,d0				; FA6F34  zero = DMA error (return NE)
	beq.s	oterr				; FA6F38
	move.w	#$180,(a6)			; FA6F3A  get 1772 status
	bsr.w	rdiskctl			; FA6F3E
	and.b	#$44,d0				; FA6F42  write protect, lost data?
	beq.s	otw3				; FA6F46
	bsr.w	err_bits			; FA6F48
otw3:
	rts					; FA6F4C

; wmult: write d1+1 copies of d0.b to (a2)+
wmult:
	move.b	d0,(a2)+			; FA6F4E
	dbra	d1,wmult			; FA6F50
	rts					; FA6F54

; flopver: verify sectors on a track (no caller; Falcon has it
; commented out as _flopver)
flopver:
	moveq	#-11,d0				; FA6F56  e_read
	bsr.w	floplock			; FA6F58
	bsr.w	select				; FA6F5C
	bsr.w	go2track			; FA6F60
	bne.w	flopfail			; FA6F64
	bsr.w	verify1				; FA6F68
	bra.w	flopok				; FA6F6C

; verify1: verify sectors on a single track
; in : csect, ccount, cdma -> buffer (cdma+$200 is used for the reads)
; out: zero-terminated list of bad sectors at cdma
; Each sector: Read Sector $80, 1 sector of DMA; bad if timeout, DMA
; status bit 0 = 0, or 1772 status & $1C (RNF/CRC/LD). No retries.
verify1:
	move.w	#$fff5,def_error.w		; FA6F70  def_error = e_read
	movea.l	cdma.w,a2			; FA6F76  a2 -> bad sector list
	addi.l	#$200,cdma.w			; FA6F7A  read buffer = list + 512
tvrlp:
	move.w	#2,retrycnt.w			; FA6F82  retrycnt (never used)
	move.w	#$84,(a6)			; FA6F88  1772 sector register
	move.w	csect.w,d7			; FA6F8C
	bsr.w	wdiskctl			; FA6F90
	move.b	cdma_low.w,dmalow.w		; FA6F94  load DMA pointer
	move.b	cdma_mid.w,dmamid.w		; FA6F9A
	move.b	cdma_hi.w,dmahigh.w		; FA6FA0
	move.w	#$90,(a6)			; FA6FA6  toggle R/W (leave in READ)
	move.w	#$190,(a6)			; FA6FAA
	move.w	#$90,(a6)			; FA6FAE  sector count register
	move.w	#1,d7				; FA6FB2  DMA sector count = 1
	bsr.w	wdiskctl			; FA6FB6
	move.w	#$80,(a6)			; FA6FBA  1772 command register
	move.w	#$80,d7				; FA6FBE  Read Sector
	bsr.w	wdiskctl			; FA6FC2
	move.l	#$40000,d7			; FA6FC6  timeout count
tvr2:
	btst	#5,mfp.w			; FA6FCC  1772 INTRQ (active low)?
	beq.s	tvr4				; FA6FD2
	subq.l	#1,d7				; FA6FD4
	bne.s	tvr2				; FA6FD6
	bsr.w	reset1770			; FA6FD8  timeout: reset, sector is bad
	bra.s	tvre				; FA6FDC
tvr4:
	move.w	#$90,(a6)			; FA6FDE  read DMA status
	move.w	(a6),d0				; FA6FE2
	btst	#0,d0				; FA6FE4  bit 0 = 0: DMA error, sector bad
	beq.s	tvre				; FA6FE8
	move.w	#$80,(a6)			; FA6FEA  read 1772 status register
	bsr.w	rdiskctl			; FA6FEE
	bsr.w	err_bits			; FA6FF2
	and.b	#$1c,d0				; FA6FF6  RNF, CRC, lost data?
	bne.s	tvre				; FA6FFA
tvr6:
	addq.w	#1,csect.w			; FA6FFC  bump sector
	subq.w	#1,ccount.w			; FA7000
	bne.w	tvrlp				; FA7004
	subi.l	#$200,cdma.w			; FA7008  readjust DMA pointer
	clr.w	(a2)				; FA7010  terminate bad sector list
	rts					; FA7012
tvre:
	move.w	csect.w,(a2)+			; FA7014  record bad sector
	bra.s	tvr6				; FA7018

; floplock: lock floppies and set up floppy parameters
; in : d0.w = default error number; fcnt/fsid/ftrk/fsct/fdev/fbuf
; SR = $2400 (VBL masked), desel = 0, a6 = dmactl, copy f* -> c*.
; Density: drive A with driva bit6 -> $FFFF860E = 3 (16 MHz FDC clock,
; HD) and seek rate 0; otherwise $FFFF860E = 0 and seek rate 3.
; edma = cdma + 512*ccount. If dcurtrack < 0 recalibrate (restore,
; seek 10, restore).
floplock:
	move.w	#$2400,sr			; FA701A  mask VBL (stop floppy VBL routine)
	clr.b	desel.w				; FA701E  desel = 0
	movea.l	#0,a5				; FA7022
	lea.l	dmactl.w,a6			; FA7028  a6 -> DMA mode/status register
	move.w	d0,def_error.w			; FA702C  def_error
	move.w	d0,curr_err.w			; FA7030  curr_err
	move.l	fbuf.w,cdma.w			; FA7034  cdma = fbuf
	move.w	fdev.w,cdev.w			; FA703A  cdev = fdev
	move.w	fsct.w,csect.w			; FA7040  csect = fsct
	move.w	ftrk.w,ctrack.w			; FA7046  ctrack = ftrk
	move.w	fsid.w,cside.w			; FA704C  cside = fsid
	move.w	fcnt.w,ccount.w			; FA7052  ccount = fcnt
	move.w	#2,retrycnt.w			; FA7058  retrycnt = 2
	lea.l	dsb0.w,a1			; FA705E  dsb0
	tst.w	fdev.w				; FA7062  drive B is always DD
	bne.w	flplock1			; FA7066
	btst	#6,driva.w			; FA706A  drive A high density?
	beq.s	flplock1			; FA7070
	move.w	#3,fdcdens.w			; FA7072  16 MHz FDC clock + HD mode
	move.w	#0,2(a1)			; FA7078  dsb0 seek rate 0
	bra.s	flcdsb				; FA707E
flplock1:
	move.w	#0,fdcdens.w			; FA7080  8 MHz FDC clock, DD
	move.w	#3,2(a1)			; FA7086  dsb0 seek rate 3 (even for drive B)
flcdsb:
	lea.l	dsb0.w,a1			; FA708C
	tst.w	cdev.w				; FA7090
	beq.s	flock2				; FA7094
	lea.l	dsb1.w,a1			; FA7096
flock2:
	moveq	#0,d7				; FA709A  edma = cdma + ccount*512
	move.w	ccount.w,d7			; FA709C
	lsl.w	#8,d7				; FA70A0
	lsl.w	#1,d7				; FA70A2
	movea.l	cdma.w,a0			; FA70A4
	adda.l	d7,a0				; FA70A8
	move.l	a0,edma.w			; FA70AA
	tst.w	0(a1)				; FA70AE  dcurtrack < 0: recalibrate
	bpl.s	flockr				; FA70B2
	bsr.w	select				; FA70B4  select drive & side
	clr.w	0(a1)				; FA70B8  optimistic: assume win
	bsr.w	restore				; FA70BC  attempt restore
	beq.s	flockr				; FA70C0
	moveq	#10,d7				; FA70C2  attempt seek to track 10
	bsr.w	hseek1				; FA70C4
	bne.s	flock1				; FA70C8
	bsr.w	restore				; FA70CA  attempt restore again
	beq.s	flockr				; FA70CE
flock1:
	move.w	#$ff00,0(a1)			; FA70D0  complete failure: recal
flockr:
	rts					; FA70D6

; flopfail: return d0.l = curr_err (ext.l), fall into unlok1
flopfail:
	move.w	curr_err.w,d0			; FA70D8  get current error number
	ext.l	d0				; FA70DC  extend to long
	bra.s	unlok1				; FA70DE

; flopok: return d0.l = 0, curr_err = 0
flopok:
	clr.l	d0				; FA70E0  return 0 (success)
	clr.w	curr_err.w			; FA70E2

; unlok1: end of every disk operation: seek (no verify) to the
; current track ('force WP to real-time mode'), set desel bit 7, install
; vbflop as VBL vector, SR = $2200.
unlok1:
	move.l	d0,-(sp)			; FA70E6  save return value
	move.w	#$86,(a6)			; FA70E8  1772 data register
	move.w	0(a1),d7			; FA70EC  dest-track = current track
	bsr.w	wdiskctl			; FA70F0
	move.w	#$10,d6				; FA70F4  seek w/o verify: WP to real-time
	bsr.w	flopcmds			; FA70F8
	bset	#7,desel.w			; FA70FC  flag VBL routine to deselect
	move.l	#vbflop,vblvec.w		; FA7102  install floppy VBL routine
	move.w	#$2200,sr			; FA710A  enable VBL
	move.l	(sp)+,d0			; FA710E
	rts					; FA7110

; vbflop: vertical blank for floppy (VBL vector while unlocked)
; If desel bit 7 and the 1772 motor-on bit (status bit 7) is clear:
; deselect drives (port A = %110), restore normal VBL vector, clear desel.
vbflop:
	movem.l	d0-d7,-(sp)			; FA7112
	btst	#7,desel.w			; FA7116  need to deselect?
	beq.s	vbflp1				; FA711C
	move.w	#$80,dmactl.w			; FA711E  select 1772 status register
	bsr.w	rdiskctl			; FA7124  read status
	btst	#7,d0				; FA7128  motor on?
	bne.s	vbflp1				; FA712C
	move.b	#6,d0				; FA712E  port A bits 1,2 high
	bsr.w	setporta			; FA7132  deselect floppies
	move.l	#vblank,vblvec.w		; FA7136  disable self: normal VBL routine
	move.w	#$2400,sr			; FA713E  (overridden by rte)
	clr.b	desel.w				; FA7142
vbflp1:
	movem.l	(sp)+,d0-d7			; FA7146
	rte					; FA714A

; hseek  - seek to ctrack without verify
; hseek1 - seek to d7 without verify (curr_err = e_seek)
; hseek2 - seek to d7 without verify, keep current error number
; 1772: data reg ($86) = track, then command $10 | seek rate.
; out: EQ/NE (timeout)
hseek:
	move.w	ctrack.w,d7			; FA714C  dest track = ctrack
hseek1:
	move.w	#$fffa,curr_err.w		; FA7150  possible error = seek error
hseek2:
	move.w	#$86,(a6)			; FA7156  1772 data register = dest track
	bsr.w	wdiskctl			; FA715A
	move.w	#$10,d6				; FA715E  Seek (no verify)
	bra.s	flopcmds			; FA7162

; reseek: home head, then seek track 5, falls into go2track
; (no caller in the TT ROM; same as HFLOP.S)
reseek:
	move.w	#$fffa,curr_err.w		; FA7164  seek error
	bsr.w	restore				; FA716A  restore head
	bne.s	go2trr				; FA716E
	clr.w	0(a1)				; FA7170
	move.w	#$82,(a6)			; FA7174  1772 track register = 0
	clr.w	d7				; FA7178
	bsr.w	wdiskctl			; FA717A
	move.w	#$86,(a6)			; FA717E  seek out to track 5
	move.w	#5,d7				; FA7182
	bsr.w	wdiskctl			; FA7186
	move.w	#$10,d6				; FA718A  Seek
	bsr.w	flopcmds			; FA718E
	bne.s	go2trr				; FA7192
	move.w	#5,0(a1)			; FA7194

; go2track: seek to ctrack WITH verify (cmd $14 | rate)
; out: NE on timeout or if the 1772 status has RNF or CRC (bits 4,3)
; after the verify, i.e. no readable ID field on the target track.
go2track:
	move.w	#$fffa,curr_err.w		; FA719A  set seek error
	move.w	#$86,(a6)			; FA71A0  1772 data register
	move.w	ctrack.w,d7			; FA71A4  = ctrack
	bsr.w	wdiskctl			; FA71A8
	moveq	#20,d6				; FA71AC  $14: Seek with verify
	bsr.w	flopcmds			; FA71AE
	bne.s	go2trr				; FA71B2
	move.w	ctrack.w,0(a1)			; FA71B4  update current track number
	and.b	#$18,d7				; FA71BA  RNF or CRC after verify?
go2trr:
	rts					; FA71BE

; restore: home head (cmd $00 | rate)
; out: NE on timeout or if status bit 2 (TRK00) is not set
restore:
	clr.w	d6				; FA71C0  $00: Restore
	bsr.w	flopcmds			; FA71C2
	bne.s	res_r				; FA71C6
	btst	#2,d7				; FA71C8  TRK00 status bit
	eori.b	#4,ccr				; FA71CC  flip Z: NE if not at track 0
	bne.s	res_r				; FA71D0
	clr.w	0(a1)				; FA71D2  dcurtrack = 0
res_r:
	rts					; FA71D6

; flopcmds: execute 1772 command d6, OR'ing in the DSB seek rate
; flopcmd (at $FA71E2): timeout $40000 polls if the motor-on bit is set,
; $60000 if not (spin-up). Polls GPIP bit 5 until 0 (INTRQ).
; out: EQ + d7 = 1772 status; NE (d6=1) after timeout and reset1770.
; Unlike HFLOP.S no 'Time-out waiting for interrupt' message.
flopcmds:
	move.w	2(a1),d0			; FA71D8  floppy's seek rate bits
	and.b	#3,d0				; FA71DC
	or.b	d0,d6				; FA71E0  OR into command
	move.l	#$40000,d7			; FA71E2  flopcmd: short timeout (motor on)
	move.w	#$80,(a6)			; FA71E8  select 1772 status register
	bsr.w	rdiskctl			; FA71EC  read it (clears INTRQ)
	btst	#7,d0				; FA71F0  motor on?
	bne.s	flopcm				; FA71F4
	move.l	#$60000,d7			; FA71F6  long timeout for motor spin-up
flopcm:
	bsr.w	wdiskct6			; FA71FC  write command
flopc1:
	subq.l	#1,d7				; FA7200  timeout?
	beq.s	flopcto				; FA7202
	btst	#5,mfp.w			; FA7204  1772 INTRQ (active low)?
	bne.s	flopc1				; FA720A
	bsr.w	rdiskct7			; FA720C  return 1772 status in d7
	clr.w	d6				; FA7210  EQ
	rts					; FA7212
flopcto:
	bsr.w	reset1770			; FA7214  bash controller
	moveq	#1,d6				; FA7218  return NE
	rts					; FA721A

; reset1770: reset disk controller after a catastrophe
; 1772 Force Interrupt $D0, short delay, read status into d7
reset1770:
	move.w	#$80,(a6)			; FA721C  select 1772 command register
	move.w	#$d0,d7				; FA7220  Force Interrupt, no interrupt
	bsr.w	wdiskctl			; FA7224
	move.w	#$14,d7				; FA7228  wait for 1772 to settle
r1770:
	dbra	d7,r1770			; FA722C
	bsr.w	rdiskct7			; FA7230  return 1772 status in d7
	rts					; FA7234

; select: set up drive select, 1772 and DMA registers
; PSG port A bits 2..0 = ~((cdev+1)<<1 | cside): bit0 side (0 = side 1),
; bit1 drive A select, bit2 drive B select (active low).
; 1772 track reg = dcurtrack; tmpdma high byte = 0.
; select1: 1772 sector reg = csect; DMA address = cdma (low, mid, high).
select:
	move.w	cdev.w,d0			; FA7236  device number
	addq.b	#1,d0				; FA723A  drive select into bits 1 and 2
	lsl.b	#1,d0				; FA723C
	or.w	cside.w,d0			; FA723E  side into bit 0
	eori.b	#7,d0				; FA7242  selects are active low
	and.b	#7,d0				; FA7246
	bsr.w	setporta			; FA724A  drive select
	move.w	#$82,(a6)			; FA724E  1772 track register
	move.w	0(a1),d7			; FA7252  = current track number
	bsr.w	wdiskctl			; FA7256
	clr.b	tmpdma.w			; FA725A  bits 24..31 of target DMA addr
select1:
	move.w	#$84,(a6)			; FA725E  1772 sector register
	move.w	csect.w,d7			; FA7262  = csect
	bsr.w	wdiskctl			; FA7266
	move.b	cdma_low.w,dmalow.w		; FA726A  DMA address low byte first
	move.b	cdma_mid.w,dmamid.w		; FA7270
	move.b	cdma_hi.w,dmahigh.w		; FA7276  DMA address high byte last
	rts					; FA727C

; setporta: set floppy select bits in PORT A on the sound chip
; in : d0.b low three bits (0=side, 1=ds0, 2=ds1)
; out: d1 = value written, d2 = old port A value. Runs at IPL 7.
setporta:
	move.w	sr,-(sp)			; FA727E
	ori.w	#$700,sr			; FA7280  IPL 7: critical section
	move.b	#$e,psgsel.w			; FA7284  select PSG register 14 (port A)
	move.b	psgsel.w,d1			; FA728A  read current port A bits
	move.b	d1,d2				; FA728E  old bits for caller
	and.b	#$f8,d1				; FA7290  strip low three bits
	or.b	d0,d1				; FA7294  or in new select bits
	move.b	d1,psgwr.w			; FA7296  write port A
	move.w	(sp)+,sr			; FA729A
	rts					; FA729C

; 1772 access primitives: each read/write of dskctl ($FFFF8604) is
; surrounded by rwdelay. wdiskct6 writes d6, wdiskctl writes d7,
; rdiskct7 reads into d7, rdiskctl reads into d0.
wdiskct6:
	bsr.w	rwdelay				; FA729E
	move.w	d6,dskctl.w			; FA72A2  write 1772 register (d6)
	bra.s	rwdelay				; FA72A6
wdiskctl:
	bsr.w	rwdelay				; FA72A8
	move.w	d7,dskctl.w			; FA72AC  write 1772 register (d7)
	bra.s	rwdelay				; FA72B0
rdiskct7:
	bsr.w	rwdelay				; FA72B2
	move.w	dskctl.w,d7			; FA72B6  read 1772 register (d7)
	bra.s	rwdelay				; FA72BA
rdiskctl:
	bsr.w	rwdelay				; FA72BC
	move.w	dskctl.w,d0			; FA72C0  read 1772 register (d0)

; rwdelay: busy loop (dbra 20 = 21 turns) so the 1772 can keep up
rwdelay:
	move.w	sr,-(sp)			; FA72C4
	move.w	d7,-(sp)			; FA72C6
	move.w	#$14,d7				; FA72C8  21 turns
rwdly1:
	dbra	d7,rwdly1			; FA72CC
	move.w	(sp)+,d7			; FA72D0
	move.w	(sp)+,sr			; FA72D2
	rts					; FA72D4

	.data			; $FAD4E6-$FADB40

; trkseq: 80-byte shuffled track order for the exerciser reads
; (0,79,46,32,1,10,60,22,67,44, 59,45,17,33,47,20,74,21,66,68,
;  18,72,56,71,16,73,4,34,69,27, 58,57,6,70,39,48,53,8,75,76,
;  28,29,38,77,23,9,40,65,26,61, 78,37,12,52,19,49,14,15,54,35,
;  36,30,13,5,51,7,63,25,55,62, 11,64,42,41,24,50,31,43,3,2)
; A permutation of 0..79, identical to trkseq in HFLOP.S.
trkseq:
	dc.b	0,'O. ',1,$a,'<',$16,'C,',$3b,'-',$11,'!/',$14 ; FAD4E6
	dc.b	'J',$15,'BD',$12,'H8G',$10,'I',4,$22,'E',$1b,':9',6
	dc.b	'F',$27,'05',8,'KL',$1c,$1d,'&M',$17,9,'(A',$1a
	dc.b	'=N%',$c,'4',$13,'1',$e,$f,'6#$',$1e,$d,5,'3',7
	dc.b	'?',$19,'7>',$b,'@*)',$18,'2',$1f,'+',3,2

; trktbl: tracks for the Quick Test (0, 1, 79)
trktbl:
	dc.b	0,1,'O'				; FAD536

; trktb3: tracks for the interchange test (0, 39, 79)
trktb3:
	dc.b	0,$27,'O'			; FAD539
flpmen:
	dc.b	9,'Floppy disk drive routines:',$d,$a,9,'(WARNING--all choices except 2,6,7 write to the disk)',$d,$a,9,'1 Quick Test',$d,$a ; FAD53C
	dc.b	9,'2 Read Alignment Disk',$d,$a,9,'3 Disk Interchange Test',$d,$a,9,'4 Disk Exerciser',$d,$a
	dc.b	9,'5 Check copy protect tracks (80-82)',$d,$a,9,'6 Test Speed',$d,$a,9,'7 Install disk drives',$d,$a
	dc.b	0
instlm:
	dc.b	'1  Single sided',$d,$a,'2  Double sided',$d,$a,'3  High Density',$d,$a,'Any other key will de-install this drive.',$d,$a ; FAD634
	dc.b	0
gettrkm:
	dc.b	'Enter track number (if none entered, default=40): ',0,'Select single sided (1) or double sided (2)',$d,$a,0 ; FAD693

; algntrk runs on into A_or_B (no terminator)
algntrk:
	dc.b	'Read analog alignment disk',$d,$a ; FAD6F4
A_or_B:
	dc.b	'Disk A or B?',$d,$a,0		; FAD710
flpexm:
	dc.b	'Disk Exerciser',$d,$a,0	; FAD71F
intchgm:
	dc.b	'Disk interchange test',$d,$a,'Insert disks in both drives, hit any key to start',$d,$a,0 ; FAD730
swapm:
	dc.b	'Swap disks A and B, Hit any key when ready',$d,$d,$a,0 ; FAD77B
notswap:
	dc.b	'Disks were not swapped!',$d,$a,0 ; FAD7A9
rptesc:
	dc.b	'Hit esc to quit, any other key to repeat',$d,$a,0 ; FAD7C3
chkflpm:
	dc.b	'Checking drive type...',$d,$a,0 ; FAD7EE
drvam:
	dc.b	'Disk A: ',0			; FAD807
drvbm:
	dc.b	'Disk B: ',0			; FAD810
wrtdska:
	dc.b	'Cannot write drive A',$d,$a,0	; FAD819
wrtdskb:
	dc.b	'Cannot write drive B',$d,$a,0	; FAD830
hidenm:
	dc.b	'High Density ',$d,$a,0		; FAD847
snglsid:
	dc.b	'SS ',$d,$a,0			; FAD857
dblsid:
	dc.b	'DS ',$d,$a,0			; FAD85D
nodrivm:
	dc.b	'No floppies ',$d,$a,0		; FAD863
sectm:
	dc.b	'Sector ',0			; FAD872
trackm:
	dc.b	'Track ',0			; FAD87A
sidmsg:
	dc.b	'Side ',0			; FAD881
fmtmsg:
	dc.b	'Formatting ',0			; FAD887
wrtmsg:
	dc.b	'Writing    ',0			; FAD893
rdmsg:
	dc.b	'Reading    ',0			; FAD89F
cpymsg:
	dc.b	'Check Tracks 80-82',$d,$a,0	; FAD8AB
cpypas:
	dc.b	'Copy protect tracks PASS                         ',$d,$a,0 ; FAD8C0
cpyfalm:
	dc.b	'Copy protect tracks FAIL                         ',$d,$a,0 ; FAD8F4
spdmsg:
	dc.b	'Floppy disk speed test',$d,$a,0 ; FAD928
spdrng:
	dc.b	'Testing speed',9,'Allowable range = 196 - 204 milliseconds/revolution',$d,$a,0 ; FAD941
tomsg:
	dc.b	'Time-out waiting for index',$d,$a,0 ; FAD985
spdata:
	dc.b	'Max      Min      Current speed',0 ; FAD9A2
sfterrm:
	dc.b	'Soft Error',$d,$a,0		; FAD9C2
badsctm:
	dc.b	'Bad Sector: ',0		; FAD9CF
offlin:
	dc.b	'F0 Not selected ',0,'Side 0 ',0,'Side 1 ',0 ; FAD9DC
fmtfal:
	dc.b	'Error formating ',0		; FAD9FD
wrtfal:
	dc.b	'Error writing',$d,$a,0		; FADA0E
rdfal:
	dc.b	'Error reading',$d,$a,0		; FADA1E
fseek:
	dc.b	'F4 Seek error ',0		; FADA2E
wperr:
	dc.b	'F5 Write Protected ',0		; FADA3D
daterr:
	dc.b	'F6 Read compare error ',0	; FADA51
fdmasta:
	dc.b	'F7 DMA error ',0		; FADA68
fdmacnt:
	dc.b	'F8 DMA count error ',0		; FADA76
fcrc:
	dc.b	'F9 CRC error ',0		; FADA8A
frnf:
	dc.b	'FA Record not found ',0	; FADA98
lostd:
	dc.b	'FB Lost data ',0		; FADAAD
fsiderr:
	dc.b	'FC Side select error--single sided drive',$d,$a,0 ; FADABB
notrdy:
	dc.b	'FD Drive not ready ',0		; FADAE6
pausem:
	dc.b	'Stopped. ESC to quit, any other key to continue.',0 ; FADAFA
harder:
	dc.b	'Hard error',$d,$a,0		; FADB2B
failm:
	dc.b	'Fail ',0,0,0			; FADB38

;----------------------------------------------------------------------------
; excep.s : exception handlers and interrupt service routines
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; Exception and interrupt handlers, installed by init (vecinit) from three
; tables: vectb1 ($FAB8F0 -> $008-$02C), vectb2 ($FAB918 -> $060-$07C),
; vectb3 ($FAB938 -> $100-$13C, MFP #1 with VR = $48).
; CPU exceptions:
;   $08 bus error      excep2: red, "EB Bus Error  Access Address: x
;                      Program Counter: y", RTE (the cycle is rerun)
;   $0C address error  excep3: same with "EA Address Error"
;   $10 illegal        excep4: "E9 Bad instruction fetch", halt
;   $14-$24 zero divide, CHK, TRAPV, privilege, trace: excep5 "E8", halt
;   $28 line A, $2C line F: "E9", halt
; A bus/address error at the same PC twice in a row stops (excdon loop).
; If the E (examine memory) utility is active (wrflg), a bus/address error
; returns to its prompt instead.
; Autovectors: $60 spurious "E7 Spurious Interrupt"; $68 level 2 (HSYNC)
; clears intflg; $70 level 4 (VSYNC) clears lcount; levels 1,3,5,6,7
; "E6 Autovector error" (red, RTE).
; MFP #1 channels: 0 centronics busy, 1 DCD, 2 CTS (clear intflg bits);
; 3 blitter done; 4/5/8/13 timers D/C/B/A (timerin: timing test);
; 6 ACIA (midikey: keyboard and MIDI receive); 7 FDC (dskint);
; 9-12 USART TX error/TX empty/RX error/RX full (serial test);
; 14 RI; 15 mono detect (monomon: restart the diagnostic at start).
; All MFP handlers clear their in-service bit (MFP in software-EOI mode).
; Not installed by init but used by other tests: hiresi ($FA107A, hires),
; horizbl ($FA1112, timing), timer A count ($FA1576, timing).
; Unreferenced: hblank colour-bar ISR ($FA1136) and timerav ($FA155E).

	.include	"hdr.s"

	.globl	aciaexit,excep11,excep2,hiresi,horizbl,midikey
	.globl	monomon,timerac,timerin,vblank,vectb1,vectb2
	.globl	vectb3
	.extern	aciastat,comlin,crlf,dspadd,dspmsg,ikbdptr
	.extern	midiptr,rsinit,start

	.text			; $FA0F8A-$FA1622

; excep2: bus error handler, vector $08 (Falcon excep2).
; Red screen, re-init the MFP USART, d7 = $FFFF (flag), print
; "EB Bus Error  Access Address: <frame+$10>  Program Counter: <frame+2>".
; 68030 frame: +2 PC, +$A SSW, +$10 data fault address.
; Same PC as the previous error (errorpc $200) -> print it and halt.
; If wrflg ($288) is set (E utility): resume at the wr prompt with SSW
; DF/RC/RB cleared, errorpc = 0.  Otherwise plain RTE: the 68030 reruns
; the faulted cycle, which normally faults again -> second report, halt.
; Init replaces this vector while probing (RAM sizing, VME, bus error).
excep2:
	movea.l	#buserr,a5			; FA0F8A
excep2a:
	move.w	#$500,palette.w			; FA0F90  red screen
	bsr.w	rsinit				; FA0F96  re-init MFP USART (rsinit)
	move.w	#$ffff,d7			; FA0F9A  flag for callers
	bsr.w	dspmsg				; FA0F9E
	lea.l	accadd.l,a5			; FA0FA2
	bsr.w	dspmsg				; FA0FA8
	movea.l	$10(sp),a0			; FA0FAC  frame +$10: data cycle fault address
	bsr.w	dspadd				; FA0FB0
	lea.l	pcmsg.l,a5			; FA0FB4
	bsr.w	dspmsg				; FA0FBA
	movea.l	2(sp),a0			; FA0FBE  frame +2: PC
	move.l	a0,d0				; FA0FC2
	cmp.l	errorpc.w,d0			; FA0FC4  same as last error?
	beq.s	rpterr				; FA0FC8
	move.l	a0,errorpc.w			; FA0FCA  errorpc
	bsr.w	dspadd				; FA0FCE
	bsr.w	crlf				; FA0FD2
	tst.b	wrflg.w				; FA0FD6  wrflg: E utility active?
	beq.s	excep1				; FA0FDA
	move.l	#comlin,2(sp)			; FA0FDC  resume at the wr prompt
	move.w	$a(sp),d0			; FA0FE4  SSW
	and.w	#$ceff,d0			; FA0FE8  clear DF, RC, RB: do not rerun the cycle
	move.w	d0,$a(sp)			; FA0FEC
	move.l	#0,errorpc.w			; FA0FF0  errorpc = 0
excep1:
	rte					; FA0FF8  RTE: 68030 reruns the faulted cycle
rpterr:
	bsr.w	dspadd				; FA0FFA
	bra.s	excdon				; FA0FFE  halt

; excep3: address error, vector $0C: as excep2 with "EA".
excep3:
	movea.l	#adderr,a5			; FA1000
	bra.s	excep2a				; FA1006

; excep4..excep11: vectors $10-$2C (illegal, zero divide, CHK, TRAPV,
; privilege, trace, line A, line F): red, message, halt in excdon.
; Unlike the Falcon no address is printed.
excep4:
	movea.l	#illins,a5			; FA1008
	bra.s	fatexc				; FA100E
excep5:
	movea.l	#ex68k,a5			; FA1010
	bra.s	fatexc				; FA1016
excep10:
	movea.l	#illins,a5			; FA1018
	bra.s	fatexc				; FA101E
excep11:
	movea.l	#illins,a5			; FA1020
fatexc:
	move.w	#$500,palette.w			; FA1026  red screen
	bsr.w	crlf				; FA102C
	bsr.w	dspmsg				; FA1030

; excdon: endless loop: no return from these exceptions.
excdon:
	bra.s	excdon				; FA1034

; spuri: spurious interrupt, vector $60 (no DTACK/VPA during the
; interrupt acknowledge): red, "E7 Spurious Interrupt", RTE.
spuri:
	move.w	#$500,palette.w			; FA1036  red screen
	movea.l	#spurina,a5			; FA103C
	bsr.w	dspmsg				; FA1042
	rte					; FA1046

; autov: unexpected autovector (levels 1, 3, 5, 6, 7 at $64, $6C, $74,
; $78, $7C): red, "E6 Autovector error", RTE.  The MFPs (level 6) and
; the SCC (level 5) supply vectors, so they never come here.
autov:
	move.w	#$500,palette.w			; FA1048  red screen
	movea.l	#autovm,a5			; FA104E
	bsr.w	dspmsg				; FA1054
	rte					; FA1058

; vblank: level 4 autovector ($70) = VSYNC: lcount ($29E) = 0.
vblank:
	clr.b	lcount.w			; FA105A  lcount = 0
	rte					; FA105E

; hblanka: level 2 autovector ($68) = HSYNC: intflg ($20C) = 0.
; Interrupts run at IPL 4 after init, so this only fires when a test
; lowers the mask.
hblanka:
	clr.w	intflg.w			; FA1060  intflg = 0
	rte					; FA1064

; monomon: MFP #1 channel 15 (GPIP 7, mono monitor detect), vector
; $13C, enabled by init.  Replaces the return PC with start: a monitor
; change restarts the whole diagnostic.
monomon:
	bclr	#7,mfpisra.w			; FA1066  MFP ISRA bit 7: end of interrupt
	move.w	(sp)+,d1			; FA106C
	move.l	(sp)+,d0			; FA106E
	move.l	#start,-(sp)			; FA1070  return to start instead
	move.w	d1,-(sp)			; FA1076
	rte					; FA1078

; hiresi: interrupt used by the H (high-res) test (installed by hires
; as MFP channel 15).  Waits for a VSYNC (lcount cleared by vblank, SR
; lowered to $2200), then writes $00000600 to $FF8260: ST shift mode 0,
; TT shift mode $0600 = TT high (1280x960).  Background colour = $003.
hiresi:
	move.w	d0,-(sp)			; FA107A
	move.w	sr,d0				; FA107C
	move.w	#$2200,sr			; FA107E  let VSYNC (level 4) in
	move.b	#1,lcount.w			; FA1082  lcount = 1
hires1:
	tst.b	lcount.w			; FA1088  wait for vblank to clear it
	bne.s	hires1				; FA108C
	move.w	d0,sr				; FA108E
	move.l	#$600,v_shf_mod.w		; FA1090  $FF8260 := 0, $FF8262 := $0600 (TT high)
	move.w	#3,palette.w			; FA1098  background $003
	bclr	#7,mfpisra.w			; FA109E  end of interrupt
	move.w	(sp)+,d0			; FA10A4
	rte					; FA10A6

; ringin: MFP channel 14 (RS232 RI): clear intflg bit 6.
ringin:
	bclr	#6,intflg.w			; FA10A8  intflg bit 6
	bclr	#6,mfpisra.w			; FA10AE  end of interrupt (channel 14)
	rte					; FA10B4

; rcvrint: MFP channel 12 (USART receive buffer full): OR RSR bits
; 4-6 (frame, parity, overrun) into rsistat ($28E), byte -> rcvbyt.
rcvrint:
	move.l	d0,-(sp)			; FA10B6
	move.b	mfprsr.w,d0			; FA10B8  MFP RSR
	andi.b	#$70,d0				; FA10BC  frame, parity, overrun error bits
	or.b	d0,rsistat.w			; FA10C0  rsistat |= errors
	move.b	mfpudr.w,rcvbyt.w		; FA10C4  UDR -> rcvbyt
	bclr	#4,mfpisra.w			; FA10CA  end of interrupt (channel 12)
	move.l	(sp)+,d0			; FA10D0
	rte					; FA10D2

; txrint: MFP channel 10 (USART transmit buffer empty): TSR ->
; rsostat ($28F); send xmtbyt+1 until it reaches $FF.
txrint:
	move.b	mfptsr.w,rsostat.w		; FA10D4  TSR -> rsostat
	cmpi.b	#$ff,xmtbyt.w			; FA10DA  xmtbyt reached $FF: stop
	beq.s	txr1				; FA10E0
	addi.b	#1,xmtbyt.w			; FA10E2
	move.b	xmtbyt.w,mfpudr.w		; FA10E8  send next byte
txr1:
	bclr	#2,mfpisra.w			; FA10EE  end of interrupt (channel 10)
	rte					; FA10F4

; rxerror: MFP channel 11 (USART receive error): RSR -> rsistat.
rxerror:
	move.b	mfprsr.w,rsistat.w		; FA10F6  RSR -> rsistat
	bclr	#3,mfpisra.w			; FA10FC  end of interrupt (channel 11)
	rte					; FA1102

; txerror: MFP channel 9 (USART transmit error): TSR -> rsostat.
txerror:
	move.b	mfptsr.w,rsostat.w		; FA1104  TSR -> rsostat
	bclr	#1,mfpisra.w			; FA110A  end of interrupt (channel 9)
	rte					; FA1110

; horizbl: MFP channel 8 (timer B, display-enable count) handler for
; the timing test: count intflg down; at zero disable timer B (IERA 0).
horizbl:
	tst.b	intflg.w			; FA1112  intflg used as a down-counter
	beq.s	horizb1				; FA1116
	subi.b	#1,intflg.w			; FA1118
	beq.s	horizb1				; FA111E
	bclr	#0,mfpisra.w			; FA1120  end of interrupt (channel 8)
	rte					; FA1126
horizb1:
	bclr	#0,mfpiera.w			; FA1128  IERA bit 0: stop timer B interrupts
	bclr	#0,mfpisra.w			; FA112E  end of interrupt
	rte					; FA1134

; hblank: colour-bar ISR (Falcon hblank, colour test).  Not
; referenced anywhere in this ROM.  Every interrupt (lines 0-63) wait
; 34 DBRA loops, then load all 16 palette entries from coltbl.
hblank:
	movem.l	d0-d1/a0,-(sp)			; FA1136
	cmpi.b	#$3f,lcount.w			; FA113A  lcount > 63: past the bars
	bgt.s	hbquit				; FA1140
	cmpi.b	#0,lcount.w			; FA1142
	bne.s	setcol				; FA1148
	clr.b	collin.w			; FA114A  collin = 0 at the top
setcol:
	moveq	#33,d0				; FA114E
setcol1:
	dbra	d0,setcol1			; FA1150  delay: change colour off screen
	movea.l	#coltbl,a0			; FA1154
	moveq	#0,d0				; FA115A
	move.b	collin.w,d0			; FA115C
	move.w	(a0,d0.w),d1			; FA1160
	moveq	#15,d0				; FA1164
	movea.l	#palette,a0			; FA1166
setclp:
	move.w	d1,(a0)+			; FA116C  all 16 ST palette entries
	dbra	d0,setclp			; FA116E
	addq.b	#2,collin.w			; FA1172  collin += 2
hbquit:
	movea.l	#mfp,a0				; FA1176
	bclr	#0,$e(a0)			; FA117C  MFP ISRA bit 0: end of interrupt
	addq.b	#1,lcount.w			; FA1182  lcount + 1
	movem.l	(sp)+,d0-d1/a0			; FA1186
	rte					; FA118A

; coltbl: colour ramps for hblank (red, green, blue, cyan, magenta,
; yellow, white).
coltbl:
	dc.w	$0000,$0000,$0100,$0200,$0300,$0400,$0500,$0600 ; FA118C
	dc.w	$0700,$0000,$0000,$0010,$0020,$0030,$0040,$0050
	dc.w	$0060,$0070,$0000,$0000,$0001,$0002,$0003,$0004
	dc.w	$0005,$0006,$0007,$0000,$0000,$0011,$0022,$0033
	dc.w	$0044,$0055,$0066,$0077,$0000,$0000,$0110,$0220
	dc.w	$0330,$0440,$0550,$0660,$0770,$0000,$0000,$0101
	dc.w	$0202,$0303,$0404,$0505,$0606,$0707,$0000,$0000
	dc.w	$0111,$0222,$0333,$0444,$0555,$0666,$0777,$0000

; dskint: MFP channel 7 (FDC/ACSI): clear intflg bit 0.  BCLR #$80 on
; memory uses the bit number mod 8, so it clears ISRB bit 0, not bit 7
; (same bug in the Falcon source).
dskint:
	bclr	#0,intflg.w			; FA120C  intflg bit 0
	bclr	#$80,mfpisrb.w			; FA1212  bit number mod 8 = 0: clears ISRB bit 0!
	rte					; FA1218

; midikey: MFP channel 6 (IKBD and MIDI ACIAs), vector $118 (Falcon
; midikey).  Services MIDI, then keyboard, clears ISRB bit 6, and
; repeats while GPIP bit 4 (ACIA IRQ, active low) is still low.
midikey:
	movem.l	d0-d7/a0-a6,-(sp)		; FA121A
midiky2:
	bsr.w	midiptr				; FA121E  MIDI ACIA
	movea.l	vmiderr.w,a3			; FA1222  vmiderr (not used by astatus)
	bsr.w	astatus				; FA1226
	bsr.w	ikbdptr				; FA122A  keyboard ACIA
	movea.l	vkbderr.w,a3			; FA122E  vkbderr (not used by astatus)
	bsr.w	astatus				; FA1232
	movea.l	#mfp,a1				; FA1236
	bclr	#6,$10(a1)			; FA123C  ISRB bit 6: end of interrupt
	btst	#4,0(a1)			; FA1242  GPIP bit 4: ACIA IRQ still low?
	bne.s	midiky1				; FA1248
	bra.s	midiky2				; FA124A
midiky1:
	movem.l	(sp)+,d0-d7/a0-a6		; FA124C
	rte					; FA1250

; astatus: read the ACIA status (aciastat, midi module) into d7.
; Bit 7 (IRQ) and bit 0 (RDRF): receive a byte.  On an error bit
; (2-6), or IRQ without data, master-reset the ACIA and re-program it
; to $96 (/64, 8N1, RX interrupt).
astatus:
	bsr.w	aciastat			; FA1252  d7 = ACIA status
	btst	#7,d7				; FA1256  IRQ bit
	beq.s	aciaexit			; FA125A
	btst	#0,d7				; FA125C  RDRF: receive data register full
	beq.s	mk1				; FA1260
	movem.l	a0-a3,-(sp)			; FA1262
	bsr.w	arcvrint			; FA1266
	movem.l	(sp)+,a0-a3			; FA126A
	andi.b	#$7c,d7				; FA126E  error bits 2-6
	tst.b	d7				; FA1272
	beq.s	aciaexit			; FA1274
mk1:
	move.b	#3,0(a1)			; FA1276  ACIA master reset
	move.b	#$96,0(a1)			; FA127C  /64, 8N1, RTS low, RX interrupt
aciaexit:
	rts					; FA1282

; arcvrint: read the ACIA data byte.  For the MIDI record just
; buffer it; for the keyboard (kbufrec $466) decode IKBD packets:
; $F0-$F3 completion code only in reset-test state, $FC time-of-day
; (6 bytes -> timestat $282), $FD joystick (2 bytes -> $23A),
; $F8-$FB mouse (2 bytes, header -> $49F).  Make codes become
; scancode<<8 | ASCII in the keyboard buffer; break codes go to brkcod
; ($290) and the 8-byte queue $48C-$493.  Shift = $2A/$36.
arcvrint:
	moveq	#0,d0				; FA1284
	move.b	2(a1),d0			; FA1286  ACIA data
	cmpa.l	#$466,a0			; FA128A  keyboard record?
	bne.w	midibyte			; FA1290
	tst.b	kindex.w			; FA1294  kindex: packet bytes pending
	beq.w	keycod0				; FA1298
	subi.b	#1,kindex.w			; FA129C
	bne.w	keypak				; FA12A2
	clr.b	kstate.w			; FA12A6  kstate = 0: packet complete
keypak:
	btst	#1,kstate.w			; FA12AA  kstate bit 1: time-of-day packet
	bne.w	timpak				; FA12B0
	lea.l	jstat1.w,a0			; FA12B4  jstat1: joystick/mouse packet
	bra.s	datpak				; FA12B8
timpak:
	lea.l	timestat.w,a0			; FA12BA  timestat
datpak:
	moveq	#0,d1				; FA12BE
	move.b	kindex.w,d1			; FA12C0
	move.b	d0,(a0,d1.w)			; FA12C4
	rts					; FA12C8
keycod0:
	move.b	d0,d1				; FA12CA
	andi.w	#$f0,d1				; FA12CC
	cmpi.b	#$f0,d1				; FA12D0
	bne.s	itsakey				; FA12D4
	cmpi.b	#$f3,d0				; FA12D6  $F0-$F3
	bgt.s	keycod1				; FA12DA
	btst	#3,kstate.w			; FA12DC  kstate bit 3: reset test expects completion
	beq.w	itsakey				; FA12E2
	clr.b	kstate.w			; FA12E6
	lsl.w	#8,d0				; FA12EA
	bra.w	conin26				; FA12EC
keycod1:
	cmpi.b	#$fc,d0				; FA12F0  $FC time-of-day header
	bne.s	keycod2				; FA12F4
	bset	#1,kstate.w			; FA12F6
	move.b	#6,kindex.w			; FA12FC  6 bytes follow
	rts					; FA1302
keycod2:
	cmpi.b	#$fd,d0				; FA1304  $FD joystick header
	bne.s	keycod3				; FA1308
	bset	#0,kstate.w			; FA130A
	move.b	#2,kindex.w			; FA1310  2 bytes follow
	rts					; FA1316
keycod3:
	move.b	#2,kindex.w			; FA1318  $F8-$FB mouse: 2 bytes follow
	move.b	d0,rmb.w			; FA131E  rmb: mouse buttons
	rts					; FA1322
itsakey:
	moveq	#0,d1				; FA1324
	move.b	d0,d1				; FA1326
	cmpi.b	#$2a,d0				; FA1328  left shift make
	bne.s	key2				; FA132C
	bset	#7,kbshift.w			; FA132E  kbshift bit 7
key1:
	andi.w	#$ff,d0				; FA1334
	bra.s	askey				; FA1338
key2:
	cmpi.b	#$36,d0				; FA133A  right shift make
	bne.s	key3				; FA133E
	bset	#7,kbshift.w			; FA1340
	bra.s	key1				; FA1346
key3:
	cmpi.b	#$aa,d0				; FA1348  left shift break
	bne.s	key4				; FA134C
	bclr	#7,kbshift.w			; FA134E
key4:
	cmpi.b	#$b6,d0				; FA1354  right shift break
	bne.s	key5				; FA1358
	bclr	#7,kbshift.w			; FA135A
key5:
	btst	#7,d0				; FA1360  break code?
	beq.s	askey				; FA1364
	move.b	d0,brkcod.w			; FA1366  brkcod
	movea.l	brkptrh.w,a0			; FA136A  brkptrh
	move.b	d0,(a0)+			; FA136E
	cmpa.l	#$494,a0			; FA1370  end of the 8-byte queue
	bne.s	brk1				; FA1376
	movea.l	#$48c,a0			; FA1378  wrap
brk1:
	move.l	a0,brkptrh.w			; FA137E
	rts					; FA1382
askey:
	move.l	a0,-(sp)			; FA1384
	movea.l	#keytbl_norm,a0			; FA1386
	add.b	kbshift.w,d0			; FA138C  +128 if shifted
	adda.w	d0,a0				; FA1390
	move.b	(a0),d0				; FA1392
	asl.w	#8,d1				; FA1394  scancode to high byte
	add.w	d1,d0				; FA1396
	movea.l	(sp)+,a0			; FA1398
conin26:
	move.w	8(a0),d1			; FA139A  tail
	addq.w	#2,d1				; FA139E
	cmp.w	4(a0),d1			; FA13A0  buffer size
	bcs.s	conin1				; FA13A4
	moveq	#0,d1				; FA13A6
conin1:
	cmp.w	6(a0),d1			; FA13A8  full when tail+2 = head
	beq.s	ariend				; FA13AC
	movea.l	0(a0),a2			; FA13AE
	move.w	d0,(a2,d1.w)			; FA13B2
	move.w	d1,8(a0)			; FA13B6
ariend:
	rts					; FA13BA

; midibyte: store d0 in the MIDI buffer record (a0).
midibyte:
	move.w	8(a0),d1			; FA13BC  tail
	addq.w	#1,d1				; FA13C0
	cmp.w	4(a0),d1			; FA13C2
	bcs.s	mi13				; FA13C6
	moveq	#0,d1				; FA13C8
mi13:
	cmp.w	6(a0),d1			; FA13CA  full
	beq.s	mi14				; FA13CE
	movea.l	0(a0),a2			; FA13D0
	move.b	d0,(a2,d1.w)			; FA13D4
	move.w	d1,8(a0)			; FA13D8
mi14:
	rts					; FA13DC
keytbl_norm:
	dc.b	0,$1b,'1234567890-=',8,9,'QWERTYUIOP[]',$d,0,'ASDFGHJKL',$3b,$27,'`',0 ; FA13DE
	dc.b	$5c,'ZXCVBNM,./',0,0,0,' ',0,0,0,0,0,0
	dc.b	0,0,0,0,0,0,0,0,0,0,'-',0
	dc.b	0,0,'+',0,0,0,0,$7f,0,0,0,0
	dc.b	0,0,0,0,0,0,0,0,0,0,0,'()/*7894561230.',$d
	dc.b	0,0,0,0,0,0,0,0,0,0,0,0
	dc.b	0
keytbl_shift:
	dc.b	0,$1b,'!@#$%^&*()_+',8,9,'QWERTYUIOP{}',$d,0,'ASDFGHJKL:',$22,'~',0 ; FA145E
	dc.b	'|ZXCVBNM<>?',0,0,0,' ',0,0,0,0,0,0,0
	dc.b	0,0,0,0,0,0,'78',0,'-4',0,'6+',0
	dc.b	'2',0,'0',$7f,0,0,0,0,0,0,0,0
	dc.b	0,0,0,0,0,0,0,'()/*7894561230.',$d,0,0,0
	dc.b	0,0,0,0,0,0,0,0,0,0
keytbl_caps:
	dc.b	0,$1b,'1234567890-=',8,9,'QWERTYUIOP[]',$d,0,'ASDFGHJKL',$3b,$27,'`',0 ; FA14DE
	dc.b	$5c,'ZXCVBNM,./',0,0,0,' ',0,0,0,0,0,0
	dc.b	0,0,0,0,0,0,0,0,'8',0,'-4',0
	dc.b	'6+',0,'2',0,0,$7f,0,0,0,0,0,0
	dc.b	0,0,0,0,0,0,0,0,0,'()/*7894561230.',$d,0
	dc.b	0,0,0,0,0,0,0,0,0,0,0,0

; timerav: timer A ISR (Falcon timerav): count timout down, clear
; timflg.  Not referenced anywhere in this ROM.
timerav:
	tst.b	timout.w			; FA155E  timout
	beq.s	timera1				; FA1562
	subi.b	#1,timout.w			; FA1564
timera1:
	clr.b	timflg.w			; FA156A  timflg = 0
	bclr	#5,mfpisra.w			; FA156E  ISRA bit 5: timer A end of interrupt
	rte					; FA1574

; timerac: timer A ISR used by the timing test ($FA3D02): count timer
; A interrupts in timout ($20E) as a word.
timerac:
	addq.w	#1,timout.w			; FA1576  timout counts interrupts
	bclr	#5,mfpisra.w			; FA157A  ISRA bit 5: timer A end of interrupt
	rte					; FA1580

; timerin: timer A/B/C/D ISR for the MFP timer test (Falcon timerin).
; in : d0 = channel under test (13 A, 8 B, 5 C, else D)
; Clears timflg bit 1 if that timer's in-service bit was set (and clears
; it), always clears timflg bit 0 = "interrupt arrived".
timerin:
	cmpi.b	#$d,d0				; FA1582  timer A?
	bne.s	timein1				; FA1586
	btst	#5,mfpisra.w			; FA1588  ISRA bit 5 (timer A) in service?
	beq.s	timret				; FA158E
	bclr	#1,timflg.w			; FA1590  clear error flag
	bclr	#5,mfpisra.w			; FA1596
	bra.s	timret				; FA159C
timein1:
	cmpi.b	#8,d0				; FA159E  timer B?
	bne.s	timein2				; FA15A2
	btst	#0,mfpisra.w			; FA15A4  ISRA bit 0 (timer B)
	beq.s	timret				; FA15AA
	bclr	#1,timflg.w			; FA15AC
	bclr	#0,mfpisra.w			; FA15B2
	bra.s	timret				; FA15B8
timein2:
	cmpi.b	#5,d0				; FA15BA  timer C?
	bne.s	timein3				; FA15BE
	btst	#5,mfpisrb.w			; FA15C0  ISRB bit 5 (timer C)
	beq.s	timret				; FA15C6
	bclr	#1,timflg.w			; FA15C8
	bclr	#5,mfpisrb.w			; FA15CE
timein3:
	btst	#4,mfpisrb.w			; FA15D4  ISRB bit 4 (timer D)
	beq.s	timret				; FA15DA
	bclr	#1,timflg.w			; FA15DC
	bclr	#4,mfpisrb.w			; FA15E2
timret:
	bclr	#0,timflg.w			; FA15E8  timflg bit 0: interrupt seen
	rte					; FA15EE

; gpudon: MFP channel 3 (blitter done): clear ISRB bit 3.
gpudon:
	bclr	#3,mfpisrb.w			; FA15F0  ISRB bit 3: blitter done
	rte					; FA15F6

; ctsint / dcdint / cbusy: MFP channels 2, 1, 0 (CTS, DCD, centronics
; busy): clear intflg bit 2 / 1 / 0 and the ISRB bit.
ctsint:
	bclr	#2,intflg.w			; FA15F8  intflg bit 2
	bclr	#2,mfpisrb.w			; FA15FE  ISRB bit 2: CTS
	rte					; FA1604
dcdint:
	bclr	#1,intflg.w			; FA1606  intflg bit 1
	bclr	#1,mfpisrb.w			; FA160C  ISRB bit 1: DCD
	rte					; FA1612
cbusy:
	bclr	#0,intflg.w			; FA1614  intflg bit 0
	bclr	#0,mfpisrb.w			; FA161A  ISRB bit 0: centronics busy
	rte					; FA1620

	.data			; $FAB8F0-$FABA1E

; vectb1: vectors 2-11 ($08-$2C).
vectb1:
	dc.l	excep2				; FAB8F0
	dc.l	excep3
	dc.l	excep4
	dc.l	excep5
	dc.l	excep5
	dc.l	excep5
	dc.l	excep5
	dc.l	excep5
	dc.l	excep10
	dc.l	excep11

; vectb2: vectors 24-31 ($60-$7C): spurious + autovectors 1-7.
vectb2:
	dc.l	spuri				; FAB918
	dc.l	autov
	dc.l	hblanka
	dc.l	autov
	dc.l	vblank
	dc.l	autov
	dc.l	autov
	dc.l	autov

; vectb3: MFP #1 vectors 64-79 ($100-$13C), channel 0 first.
vectb3:
	dc.l	cbusy				; FAB938
	dc.l	dcdint
	dc.l	ctsint
	dc.l	gpudon
	dc.l	timerin
	dc.l	timerin
	dc.l	midikey
	dc.l	dskint
	dc.l	timerin
	dc.l	txerror
	dc.l	txrint
	dc.l	rxerror
	dc.l	rcvrint
	dc.l	timerin
	dc.l	ringin
	dc.l	monomon
autovm:
	dc.b	'E6 Autovector error',$d,$a,0	; FAB978
spurina:
	dc.b	'E7 Spurious Interrupt',$d,$a,0	; FAB98E
ex68k:
	dc.b	'E8 Exception error',$d,$a,0	; FAB9A6
illins:
	dc.b	'E9 Bad instruction fetch ',$d,$a,0 ; FAB9BB
buserr:
	dc.b	$d,$a,'EB Bus Error ',0		; FAB9D7
adderr:
	dc.b	'EA Address Error ',0		; FAB9E7
accadd:
	dc.b	' Access Address: ',0		; FAB9F9
pcmsg:
	dc.b	' Program Counter: ',0		; FABA0B

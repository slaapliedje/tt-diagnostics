;----------------------------------------------------------------------------
; menu.s : main menu, banner, test dispatch, auto modes Q and Z
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; Main menu, entered from init (screen0) after power-up.
; screen0: keyboard reset test (keybd keyres); if it fails the operator is
; told to connect an RS232 terminal.  menu: clear screen, blue background,
; disable mouse, stop sound, check for an RS232 loopback plug (send a byte,
; wait 41 x wait, anything received = loopback, RS232 input disabled).
; Banner (Rev 1.5 text, or the Rev 1.6 text in bch2016), "<n> Mbytes ST
; RAM.  <n> Mbytes TT RAM.", keyboard revision, TOS version, the test menu.
;
; Input (getbuf): letters + optional decimal cycle count + RETURN, e.g.
; "RSM25"; 0 = run forever.  Immediate keys: ESC, HELP/? (help text),
; E (examine/modify memory), B (RS232 rate), $ (version date; then ~ for
; author), ! (toggle PSG port A bit 7, "select bit"), @ (clear it),
; # (set it), ~ (undocumented: jumps to the address in d4).
; Test letters (DFAB130, handler table DFAB156):
;   R RAM  O ROM  C colour  K keyboard  M MIDI  S serial  A audio
;   T timing  D DMA  P printer/joystick  H high-res  F floppy
;   L real-time clock  I SCSI  V VME  J SCC  Q auto long  Z auto internal
; Q runs R O L T F I V M D P S J; Z runs R O L T F I V.
; Pass/fail: a test signals failure by leaving palette colour 0 = $500
; (red).  After each test the sequencer sets $020 (green) if not red.
; Cycle counter (BCD) at column 65, line 1.  ESC during a run: "Stopped.
; Press RET to continue, other key to quit."  After a run, SPACE returns
; to the menu.
; Console input: keyboard (IKBD ACIA interrupt buffer) or the MFP USART
; (polled), unless the loopback flag is set.
; Falcon equivalent: MENU.S screen0..getbuf, CONSOLE.S constat/conin.

	.include	"hdr.s"

	.globl	ascdec,chkesc,chkred,clr2lin,cnvdec,conin
	.globl	constat,dspcycl,falmsg,fullbuf,getbuf,ikbdptr
	.globl	ikbdput,kbempty,menu,pasmsg,pause,rsstat
	.globl	screen0,stmbmsg,stmbmsg1,ttmbmsg,ttmbmsg1
	.extern	ascii_out,audiotst,bchbanner,bchttmb,bckspc,clearsc
	.extern	colortst,crlf,dmatst,dspadd,dspasc,dspdec
	.extern	dspinv,dspmsg,dsppf,dsprate,dsprs,dspspcs
	.extern	dsptab,dsptst,dspvers,escK,escfn8,escjs
	.extern	escks,floptst,gensnd,hires,keyres,keytst
	.extern	miditst,move_cursor,nolan,nospeak,portst,ramtst
	.extern	romtst,rs232tst,rsinit,rtctst,scctst,scsitst
	.extern	timtst,vmetst,wait,wrmem,yeslan

	.text			; $FA0828-$FA0F8A

; screen0: arrive here from init (Falcon screen0).
; Reset the keyboard (keybd keyres, $FA2CBA); if it fails with the kfail
; bit (consol bit 0) set, print "Keyboard failed, connect RS232 terminal".
screen0:
	clr.b	driva.w				; FA0828  driva = 0
	clr.b	drivb.w				; FA082C  drivb = 0
	clr.b	consol.w			; FA0830  consol = 0
	bsr.w	keyres				; FA0834  keyboard reset test (keybd)
	beq.s	menu0				; FA0838
	btst	#0,consol.w			; FA083A  kfail: keyboard unusable
	beq.s	menu0				; FA0840
	lea.l	keybdm.l,a5			; FA0842
	bsr.w	dspmsg				; FA0848

; menu0: disable mouse, pass/fail sound, keep the screen if it is red
; (power-up error), otherwise fall into menu.
menu0:
	moveq	#18,d1				; FA084C  IKBD $12: disable mouse
	bsr.w	ikbdput				; FA084E
	bsr.w	gensnd				; FA0852  pass/fail sound (audio)
	bsr.w	chkred				; FA0856  red screen from power-up?
	beq.s	menu1				; FA085A

; menu: return point after every command (Falcon menu).
; Clears keybuf/tstbuf/numbuf ($23D-$27C), clears the screen, blue
; background, consol &= $C7, disables the mouse, stops sound.
menu:
	lea.l	keybuf.w,a4			; FA085C  clear keybuf, tstbuf, numbuf
	moveq	#63,d0				; FA0860
clrkbuf0:
	clr.b	(a4)+				; FA0862
	dbra	d0,clrkbuf0			; FA0864
	lea.l	keybuf.w,a4			; FA0868
	bsr.w	kbempty				; FA086C  kbempty
	bsr.w	clearsc				; FA0870  clear screen
	move.w	#3,palette.w			; FA0874  background $003
	andi.b	#$c7,consol.w			; FA087A  clear test-mode flags (bits 3-5)
	moveq	#18,d1				; FA0880  IKBD $12: disable mouse
	bsr.w	ikbdput				; FA0882
	bsr.w	nospeak				; FA0886  sound off (audio)

; menu1: RS232 loopback check.  Flush the USART, send one byte, wait
; 41 x wait; if a byte came back the port has a loopback plug (or a
; host echoing): consol bit 1 set = no console input from RS232.
; Note: dsprs sends d1, not the CR loaded into d0 (also in the Falcon);
; d1 still holds the IKBD command $12 here.
menu1:
	bclr	#1,consol.w			; FA088A  assume no loopback
	move.b	mfpudr.w,d0			; FA0890  flush MFP USART receiver
	move.b	#$d,d0				; FA0894
	bsr.w	dsprs				; FA0898  dsprs: sends d1 (not this CR)
	moveq	#40,d0				; FA089C  41 x wait for the echo
wtrs:
	bsr.w	wait				; FA089E
	dbra	d0,wtrs				; FA08A2
	bsr.w	rsstat				; FA08A6  rsstat: byte received?
	beq.s	menu2				; FA08AA
	move.b	mfpudr.w,d0			; FA08AC  read it
	bset	#1,consol.w			; FA08B0  loopback: no RS232 console input
	.if	BCH2016

; menu2: title and configuration.  Rev 1.5 prints hdrmsg; Rev 1.6
; prints the new banner in bch2016 ($FAEDA0, "Rev. 1.6 ... Parts (c) 2016,
; Black Cat Hardware").  ST RAM size = topram >> 20 printed with
; $FA4858 (0-19 only).
menu2:
	movea.l	#bchbanner,a5			; FA08B6  banner (1.5 hdrmsg / 1.6 bch2016)
	.else
menu2:
	movea.l	#hdrmsg,a5			; FA08B6  banner (1.5 hdrmsg / 1.6 bch2016)
	.endif
	bsr.w	dspmsg				; FA08BC
	bsr.w	dsptab				; FA08C0
	move.l	topram.w,d1			; FA08C4  topram
	swap	d1				; FA08C8
	lsr.w	#4,d1				; FA08CA  bytes -> MB
	bsr.w	dspdec				; FA08CC  decimal, correct for 0-19 only
	lea.l	stmbmsg.l,a5			; FA08D0
	bsr.w	dspmsg				; FA08D6
	bsr.w	dsptab				; FA08DA
	bsr.w	dsptab				; FA08DE

; TT RAM size = ($208 - $01000000) >> 20.  Rev 1.5 prints it with
; $FA4858 (correct for 0-19 MB only) and " Mbytes TT RAM.".  Rev 1.6
; replaces this with a call to $FA82A2 (bch2016), which prints any size
; in decimal followed by "MBytes TT RAM." (and the 1.6 strings say
; "MBytes" instead of "Mbytes").
	move.l	ttramtop.w,d1			; FA08E2  TT RAM end
	sub.l	#$1000000,d1			; FA08E6  minus TT RAM base
	.if	BCH2016
	jsr	bchttmb.l			; FA08EC  1.5: bytes -> MB | 1.6: call bch2016 printer
	nop					; FA08F2
	nop					; FA08F4
	nop					; FA08F6
	nop					; FA08F8
	nop					; FA08FA
	nop					; FA08FC
	.else
	swap	d1				; FA08EC  1.5: bytes -> MB | 1.6: call bch2016 printer
	lsr.w	#4,d1				; FA08EE
	bsr.w	dspdec				; FA08F0
	lea.l	ttmbmsg.l,a5			; FA08F4
	bsr.w	dspmsg				; FA08FA
	.endif
	tst.b	kbrev.w				; FA08FE  kbrev negative: no keyboard revision
	bmi.s	syncmd				; FA0902
	lea.l	kbrevm.l,a5			; FA0904
	bsr.w	dspmsg				; FA090A
	move.b	kbrev.w,d0			; FA090E  keyboard revision
	bsr.w	cnvdec				; FA0912  to BCD
	bsr.w	dspasc				; FA0916  print the low digit
syncmd:
	bsr.w	dsptab				; FA091A
	lea.l	tosmsg.l,a5			; FA091E
	bsr.w	dspmsg				; FA0924
	bsr.w	dspvers				; FA0928  TOS version (rom module)
	bsr.w	crlf				; FA092C
	movea.l	#menumsg,a5			; FA0930
	bsr.w	dspinv				; FA0936
	lea.l	menumsg2.l,a5			; FA093A
	bsr.w	dspinv				; FA0940
	btst	#0,consol.w			; FA0944  kfail: keyboard dead
	bne.s	getkey				; FA094A
	moveq	#26,d1				; FA094C  IKBD $1A: disable joysticks
	bsr.w	ikbdput				; FA094E

; getkey: read a command line (getbuf) and split it (Falcon getkey).
; Trailing digits -> numbuf (reversed); valid test letters -> tstbuf in
; reverse order; anything else is dropped.
getkey:
	bsr.w	getbuf				; FA0952
	tst.w	d0				; FA0956  empty or immediate command
	beq.w	menu				; FA0958
	move.l	#1,cycle.w			; FA095C  cycle = 1 (BCD)
	bclr	#6,consol.w			; FA0964  savscr: clear screen at first test
	lea.l	tstbuf.w,a6			; FA096A  tstbuf
	lea.l	numbuf.w,a3			; FA096E  numbuf
popkey:
	move.b	-(a4),d0			; FA0972
	cmpi.b	#$30,d0				; FA0974
	blt.s	gtkey1				; FA0978
	cmpi.b	#$39,d0				; FA097A
	bgt.s	gtkey1				; FA097E
	move.b	d0,(a3)+			; FA0980
	bra.s	popkey				; FA0982
gtkey0:
	cmpa.l	#$23d,a4			; FA0984
	ble.s	endlin				; FA098A
	move.b	-(a4),d0			; FA098C
gtkey1:
	lea.l	testl.l,a0			; FA098E
	moveq	#0,d7				; FA0994
gtkey2:
	cmp.b	(a0,d7.w),d0			; FA0996
	beq.s	savtst				; FA099A
	addq.w	#1,d7				; FA099C
	cmpi.b	#$12,d7				; FA099E
	bne.s	gtkey2				; FA09A2
	bra.s	gtkey0				; FA09A4
savtst:
	move.b	d0,(a6)+			; FA09A6
	bra.s	gtkey0				; FA09A8

; endlin: cycle count: none = 1, else decimal (0 = endless, really
; 2^32).  consol bit 5 = more than one cycle, bit 4 = more than one test,
; autotst = $FF if any of bits 3-5 is set.
endlin:
	bclr	#5,consol.w			; FA09AA
	cmpa.l	#$26d,a3			; FA09B0  no digits typed
	bne.s	endln1				; FA09B6
	move.l	#1,togo.w			; FA09B8  togo = 1
	bra.s	endln2				; FA09C0
endln1:
	lea.l	numbuf.w,a0			; FA09C2
	clr.l	togo.w				; FA09C6
	bsr.w	ascdec				; FA09CA  digits -> binary
	move.l	d2,togo.w			; FA09CE  togo
endln2:
	bset	#5,consol.w			; FA09D2  mltpas
	bset	#4,consol.w			; FA09D8  mlttst
	cmpi.l	#1,togo.w			; FA09DE
	bne.s	endln3				; FA09E6
	bclr	#5,consol.w			; FA09E8
endln3:
	cmpa.l	#$25e,a6			; FA09EE  only one test letter?
	bgt.s	startcd				; FA09F4
	bclr	#4,consol.w			; FA09F6
startcd:
	clr.b	autotst.w			; FA09FC  autotst = 0
	move.b	consol.w,d0			; FA0A00
	andi.b	#$38,d0				; FA0A04
	beq.w	strcd1				; FA0A08
	move.b	#$ff,autotst.w			; FA0A0C  autotst = $FF
strcd1:
	suba.l	#1,a6				; FA0A12
	move.l	a6,tstbufl.w			; FA0A18  tstbufl -> first test

; start0: run the tests in tstbuf from the last entry down (= the
; order typed), for each: clear screen on the first one (two lines are
; kept for messages, scrtop = 2), else clear those lines; call the test.
start0:
	move.l	tstbufl.w,tstptr.w		; FA0A1C
nxttst:
	movea.l	tstptr.w,a0			; FA0A22
	move.b	(a0),d0				; FA0A26
	lea.l	testl.l,a1			; FA0A28
	clr.l	d2				; FA0A2E
nxttst2:
	cmp.b	(a1,d2.w),d0			; FA0A30
	beq.s	gotcmd				; FA0A34
	addq.w	#1,d2				; FA0A36
	cmpi.b	#$12,d2				; FA0A38
	beq.w	menu				; FA0A3C  not a test letter (cannot happen)
	bra.s	nxttst2				; FA0A40
gotcmd:
	btst	#6,consol.w			; FA0A42
	bne.s	gotcmd1				; FA0A48
	bsr.w	clearsc				; FA0A4A
	move.w	#2,scrtop.w			; FA0A4E  scrtop = 2
	bsr.w	crlf				; FA0A54
	bsr.w	crlf				; FA0A58
	bra.s	gotcmd2				; FA0A5C
gotcmd1:
	bsr.w	clr2lin				; FA0A5E
gotcmd2:
	bset	#6,consol.w			; FA0A62
	lea.l	testad.l,a0			; FA0A68  testad
	lsl.b	#2,d2				; FA0A6E
	movea.l	(a0,d2.w),a1			; FA0A70
	jsr	(a1)				; FA0A74  run the test

; rettst: pass/fail check after a test: if colour 0 is not red, set
; it to $020 (green).  Between tests wait 301 x wait.
rettst:
	bsr.w	chkred				; FA0A76
	beq.s	rettst1				; FA0A7A
	move.w	#$20,palette.w			; FA0A7C  green: passed
rettst1:
	move.b	consol.w,d0			; FA0A82
	andi.b	#$30,d0				; FA0A86
	beq.s	alldone				; FA0A8A
	bsr.w	chkesc				; FA0A8C
	beq.s	wtmsg				; FA0A90
	bne.w	menu				; FA0A92
wtmsg:
	move.w	#$12c,d1			; FA0A96  301 x wait between tests
wtmsg0:
	bsr.w	wait				; FA0A9A
	dbra	d1,wtmsg0			; FA0A9E
inctst:
	subi.l	#1,tstptr.w			; FA0AA2  next test in tstbuf
	move.l	tstptr.w,d0			; FA0AAA
	cmp.l	#$25d,d0			; FA0AAE
	bge.w	nxttst				; FA0AB4

; nxtpas: one cycle done: show "Cycle: n", decrement togo, repeat
; with a pass/fail sound, or finish.
nxtpas:
	bsr.w	dspcycl				; FA0AB8
	subi.l	#1,togo.w			; FA0ABC  togo - 1
	tst.l	togo.w				; FA0AC4
	beq.s	alldone				; FA0AC8
	bsr.w	gensnd				; FA0ACA  pass/fail sound
	bra.w	start0				; FA0ACE

; alldone: if consol bit 7 (autoky) was not set: sound, then wait for
; SPACE before going back to the menu.
alldone:
	bclr	#7,consol.w			; FA0AD2  autoky: no wait for SPACE
	bne.s	alldn2				; FA0AD8
	bsr.w	gensnd				; FA0ADA  pass/fail sound
alldn1:
	bsr.w	conin				; FA0ADE
	cmpi.b	#$20,d0				; FA0AE2  wait for SPACE
	bne.s	alldn1				; FA0AE6
alldn2:
	bra.w	menu				; FA0AE8

; qtest: Q = automatic long sequence R O L T F I V M D P S J.
qtest:
	move.l	#qtbl,tst_tbl.w			; FA0AEC
	move.b	#$c,tst_len.w			; FA0AF4  12 tests
	move.l	#qcomplt,tst_msg.w		; FA0AFA
	bra.s	tst_mult			; FA0B02

; ztest: Z = automatic internal sequence R O L T F I V.
ztest:
	move.l	#ztbl,tst_tbl.w			; FA0B04
	move.b	#7,tst_len.w			; FA0B0C  7 tests
	move.l	#zcomplt,tst_msg.w		; FA0B12

; tst_mult: run the sequence in tst_tbl (tst_len tests), togo times
; (Falcon tst_mult without the production-test code).  After each test:
; green + "Pass" if not red, ESC check, 301 x wait, clear message lines.
; At the end prints tst_msg; if other letters were typed too, carries on
; with them (inctst).
tst_mult:
	move.b	#$ff,autotst.w			; FA0B1A  autotst = $FF
	bset	#3,consol.w			; FA0B20  qztest: tests must not wait for keys
	bsr.w	crlf				; FA0B26
	bsr.w	crlf				; FA0B2A
	move.w	#2,scrtop.w			; FA0B2E  scrtop = 2
qcycle:
	clr.b	alltst.w			; FA0B34  alltst = 0
nextq:
	clr.l	d0				; FA0B38
	move.b	alltst.w,d0			; FA0B3A
	movea.l	tst_tbl.w,a0			; FA0B3E
	move.b	(a0,d0.w),d1			; FA0B42
	lea.l	testl.l,a1			; FA0B46
	clr.l	d2				; FA0B4C
nxtq:
	cmp.b	(a1,d2.w),d1			; FA0B4E
	beq.s	gotq				; FA0B52
	addq.w	#1,d2				; FA0B54
	bra.s	nxtq				; FA0B56
gotq:
	lea.l	testad.l,a0			; FA0B58
	lsl.w	#2,d2				; FA0B5E
	movea.l	(a0,d2.w),a1			; FA0B60
	jsr	(a1)				; FA0B64  run the test
	bsr.w	chkred				; FA0B66
	beq.s	gotq1				; FA0B6A
	move.w	#$20,palette.w			; FA0B6C  green: passed
	lea.l	pasmsg.l,a5			; FA0B72
	bsr.w	dsppf				; FA0B78  print "Pass"
gotq1:
	bsr.w	chkesc				; FA0B7C
	bne.w	menu				; FA0B80
	bsr.w	qdsp				; FA0B84  301 x wait, clear message lines
	bclr	#7,consol.w			; FA0B88  autoky
	addi.b	#1,alltst.w			; FA0B8E  alltst + 1
	move.b	tst_len.w,d0			; FA0B94
	cmp.b	alltst.w,d0			; FA0B98
	bne.s	nextq				; FA0B9C
qcomp:
	movea.l	tst_msg.w,a5			; FA0B9E
	bsr.w	dsptst				; FA0BA2  "Q/Z Tests Completed"
	btst	#4,consol.w			; FA0BA6  other letters typed too?
	bne.w	inctst				; FA0BAC
	bsr.w	dspcycl				; FA0BB0
	subi.l	#1,togo.w			; FA0BB4  togo - 1
	tst.l	togo.w				; FA0BBC
	bne.w	qcycle				; FA0BC0
	bsr.w	chkred				; FA0BC4
	beq.s	allq				; FA0BC8
	move.w	#$20,palette.w			; FA0BCA  green: passed
	lea.l	pasmsg.l,a5			; FA0BD0
	bsr.w	dsppf				; FA0BD6
allq:
	bra.w	alldone				; FA0BDA

; qdsp: wait 301 x wait, then clear the two message lines.
qdsp:
	move.w	#$12c,d1			; FA0BDE  301 x wait
qdsp1:
	bsr.w	wait				; FA0BE2
	dbra	d1,qdsp1			; FA0BE6
	bsr.w	clr2lin				; FA0BEA
	rts					; FA0BEE

; clr2lin: save cursor, home, overwrite 145 characters with blanks
; (lines 0 and most of 1, keeping the cycle count), restore cursor.
clr2lin:
	bsr.w	escjs				; FA0BF0
	bsr.w	escfn8				; FA0BF4
	move.w	#$91,d1				; FA0BF8  145 blanks
	bsr.w	dspspcs				; FA0BFC
	bsr.w	escks				; FA0C00
	rts					; FA0C04

; chkesc: drain pending keys; if one was ESC fall into pause.
; out: Z set = continue, Z clear = quit.
chkesc:
	bsr.w	constat				; FA0C06
	beq.s	tstcont				; FA0C0A
	bsr.w	conin				; FA0C0C
	cmp.b	#$1b,d0				; FA0C10  ESC?
	bne.s	chkesc				; FA0C14

; pause: "Stopped. Press RET to continue, other key to quit.", wait
; for a key, erase the line.  out: Z set if RETURN.
pause:
	lea.l	stopm.l,a5			; FA0C16
	bsr.w	dspmsg				; FA0C1C
	bsr.w	conin				; FA0C20
	move.b	d0,-(sp)			; FA0C24
	move.w	v_cur_cy.w,d1			; FA0C26  cursor row
	clr.w	d0				; FA0C2A
	bsr.w	move_cursor			; FA0C2C  column 0
	bsr.w	escK				; FA0C30  erase to end of line
	move.b	(sp)+,d0			; FA0C34
	cmpi.b	#$d,d0				; FA0C36  RETURN = continue
	beq.s	tstcont				; FA0C3A
	andi.b	#$1b,ccr			; FA0C3C
	rts					; FA0C40
tstcont:
	ori.b	#4,ccr				; FA0C42
	rts					; FA0C46

; dspcycl: print "Cycle: " + 6-digit BCD cycle count at column 65,
; line 1, then add 1 to the BCD count (3-byte ABCD chain via templ).
dspcycl:
	bsr.w	escjs				; FA0C48
	moveq	#65,d0				; FA0C4C  column 65
	moveq	#1,d1				; FA0C4E  line 1
	bsr.w	move_cursor			; FA0C50
	lea.l	cyclem.l,a5			; FA0C54
	bsr.w	dspmsg				; FA0C5A
	movea.l	cycle.w,a0			; FA0C5E  cycle (BCD)
	bsr.w	dspadd				; FA0C62  6 hex digits = 6 BCD digits
	bsr.w	crlf				; FA0C66
	move.l	#1,templ.w			; FA0C6A  templ = 1
	lea.l	tstbufl.w,a1			; FA0C72
	lea.l	templ.w,a0			; FA0C76
	moveq	#2,d0				; FA0C7A
dspcyc1:
	abcd.b	-(a1),-(a0)			; FA0C7C  cycle += 1 in BCD
	dbra	d0,dspcyc1			; FA0C7E
	bsr.w	escks				; FA0C82
	rts					; FA0C86

; chkred: Z set if palette colour 0 (masked $777) is $500 = red, i.e.
; some test has failed.  This colour is THE pass/fail flag.
chkred:
	move.w	palette.w,d0			; FA0C88  colour 0
	andi.w	#$777,d0			; FA0C8C
	cmpi.w	#$500,d0			; FA0C90  red?
	rts					; FA0C94

; getbuf: read keys into keybuf ($23D, 32 chars) until RETURN.
; Immediate keys: ESC (stored), HELP scancode $62 / ?, E, B, $, ~, !,
; @, #.  BS deletes.  After RETURN from the keyboard it waits for the
; RETURN ($9C) or ENTER ($F2) break code (brkcod).
; out: a4 -> end of input, d0 = 0 if empty, full, or an immediate key.
getbuf:
	lea.l	keybuf.w,a4			; FA0C96
getbf0:
	bsr.w	conin				; FA0C9A
	cmpi.b	#$1b,d0				; FA0C9E
	beq.w	getbf3				; FA0CA2
	cmpi.b	#$62,d1				; FA0CA6  HELP key scancode
	beq.w	mhelp				; FA0CAA
	cmpi.b	#$3f,d0				; FA0CAE  '?'
	beq.w	mhelp				; FA0CB2
	cmpi.b	#$45,d0				; FA0CB6  'E'
	beq.w	w_r_mem				; FA0CBA
	cmpi.b	#$42,d0				; FA0CBE  'B'
	beq.w	bpsrate				; FA0CC2
	cmpi.b	#$24,d0				; FA0CC6  '$'
	beq.w	date				; FA0CCA
	cmpi.b	#$7e,d0				; FA0CCE  '~'
	beq.w	jmpd4				; FA0CD2
	cmpi.b	#$21,d0				; FA0CD6  '!'
	beq.w	togsel				; FA0CDA
	cmpi.b	#$40,d0				; FA0CDE  '@'
	beq.w	clrsel				; FA0CE2
	cmpi.b	#$23,d0				; FA0CE6  '#'
	beq.w	setsel				; FA0CEA
	cmpi.b	#8,d0				; FA0CEE  backspace
	bne.s	getbf2				; FA0CF2
	cmpa.l	#$23d,a4			; FA0CF4
	beq.s	getbf0				; FA0CFA
	bsr.w	bckspc				; FA0CFC  erase character on screen
	clr.b	-(a4)				; FA0D00
	bra.s	getbf0				; FA0D02
getbf2:
	cmpi.b	#$d,d0				; FA0D04  RETURN
	beq.s	getbf6				; FA0D08
getbf3:
	move.b	d0,(a4)+			; FA0D0A
	move.b	d0,d1				; FA0D0C
	bsr.w	ascii_out			; FA0D0E  echo
	cmpa.l	#$25c,a4			; FA0D12  keybuf + 31
	ble.s	getbf0				; FA0D18
	lea.l	fullbuf.l,a5			; FA0D1A
	bsr.w	dspmsg				; FA0D20
getbf4:
	moveq	#0,d0				; FA0D24
	rts					; FA0D26
getbf6:
	cmpa.l	#$23d,a4			; FA0D28
	beq.s	getbf4				; FA0D2E
	tst.b	d1				; FA0D30  from RS232: no break code to wait for
	beq.s	getbf7				; FA0D32
	cmpi.b	#$9c,brkcod.w			; FA0D34  RETURN break code
	beq.s	getbf7				; FA0D3A
	cmpi.b	#$f2,brkcod.w			; FA0D3C  ENTER break code
	bne.s	getbf6				; FA0D42
getbf7:
	rts					; FA0D44

; w_r_mem: E key - examine/modify memory (wr module).
w_r_mem:
	bsr.w	wrmem				; FA0D46
	bra.w	gb_ret				; FA0D4A

; date: $ key - show the version date "OCT 18, 1991"; a following ~
; shows " by T.F.".
date:
	bsr.w	clearsc				; FA0D4E
	lea.l	datem.l,a5			; FA0D52
	bsr.w	dspmsg				; FA0D58
	bsr.w	conin				; FA0D5C
	cmpi.b	#$7e,d0				; FA0D60  '~' shows the author
	bne.s	dateX				; FA0D64
	lea.l	myname.l,a5			; FA0D66
	bsr.w	dspmsg				; FA0D6C
	bsr.w	conin				; FA0D70
dateX:
	bra.s	gb_ret				; FA0D74

; jmpd4: ~ key at the command prompt: MOVEM.L D4,-(SP) / RTS jumps to
; the address in d4, which getbuf does not set.  Purpose unknown (debug
; hook?); in practice it jumps to whatever d4 holds.
jmpd4:
	movem.l	d4,-(sp)			; FA0D76  push d4 ...
	rts					; FA0D7A  ... and "return" to it

; togsel: ! key - toggle PSG port A bit 7 (the SCC channel A LAN /
; RS-232 select line), print " toggle select bit", wait for a key.
; @ = clear the bit (scc $FA7CE0), # = set it (scc $FA7CC6).
togsel:
	move.b	#$e,psgsel.w			; FA0D7C  PSG reg 14 (port A)
	move.b	psgsel.w,d0			; FA0D82  read port A
	bchg	#7,d0				; FA0D86  toggle bit 7
	move.b	#$e,psgsel.w			; FA0D8A  PSG reg 14
	move.b	d0,psgwr.w			; FA0D90  write port A
	bsr.w	clearsc				; FA0D94
	lea.l	togselm.l,a5			; FA0D98
	bsr.w	dspmsg				; FA0D9E
	bsr.w	conin				; FA0DA2
	bra.w	gb_ret				; FA0DA6
clrsel:
	bsr.w	yeslan				; FA0DAA  clear port A bit 7 (scc module)
	bsr.w	clearsc				; FA0DAE
	lea.l	clrselm.l,a5			; FA0DB2
	bsr.w	dspmsg				; FA0DB8
	bsr.w	conin				; FA0DBC
	bra.w	gb_ret				; FA0DC0
setsel:
	bsr.w	nolan				; FA0DC4  set port A bit 7 (scc module)
	bsr.w	clearsc				; FA0DC8
	lea.l	setselm.l,a5			; FA0DCC
	bsr.w	dspmsg				; FA0DD2
	bsr.w	conin				; FA0DD6
	bra.w	gb_ret				; FA0DDA

; mhelp: HELP or ? - help screen, wait for a key.
mhelp:
	bsr.w	clearsc				; FA0DDE
	lea.l	help1.l,a5			; FA0DE2
	bsr.w	dspmsg				; FA0DE8
	bsr.w	conin				; FA0DEC
gb_ret:
	moveq	#0,d0				; FA0DF0
	rts					; FA0DF2

; bpsrate: B key - set the RS232 (MFP USART) rate.  Shows the rate
; (serial module), up arrow = faster (timer D data / 2, 1 wraps to
; 64), down arrow = slower (x 2, 64 wraps to 1), RETURN/SPACE = done.
; Each change reprograms the USART at once (rsinit).
bpsrate:
	bsr.w	clearsc				; FA0DF4
	lea.l	bpsmsg.l,a5			; FA0DF8
	bsr.w	dspmsg				; FA0DFE
bpsrate1:
	moveq	#0,d0				; FA0E02
	moveq	#1,d1				; FA0E04  line 1
	bsr.w	move_cursor			; FA0E06
	clr.l	d0				; FA0E0A
	move.w	rsrate.w,d0			; FA0E0C  rsrate
	bsr.w	dsprate				; FA0E10  print the baud rate (serial module)
bpsrate2:
	bsr.w	conin				; FA0E14
	cmp.b	#$d,d0				; FA0E18
	beq.s	bpsratex			; FA0E1C
	cmp.b	#$20,d0				; FA0E1E
	bne.s	bpsrate3			; FA0E22
bpsratex:
	bra.s	gb_ret				; FA0E24
bpsrate3:
	move.w	rsrate.w,d0			; FA0E26
	cmp.b	#$48,d1				; FA0E2A  up arrow scancode
	beq.s	bpsfaster			; FA0E2E
	cmp.b	#$50,d1				; FA0E30  down arrow scancode
	bne.s	bpsrate2			; FA0E34
	lsl.w	#1,d0				; FA0E36  slower
	cmp.w	#$40,d0				; FA0E38  past 300 bps?
	bls.s	bpsset				; FA0E3C
	move.w	#1,d0				; FA0E3E  wrap to 19200 bps
	bra.s	bpsset				; FA0E42
bpsfaster:
	lsr.w	#1,d0				; FA0E44  faster
	cmp.w	#0,d0				; FA0E46
	bhi.s	bpsset				; FA0E4A
	move.w	#$40,d0				; FA0E4C  wrap to 300 bps
bpsset:
	move.w	d0,rsrate.w			; FA0E50  rsrate
	bsr.w	rsinit				; FA0E54  reprogram the MFP USART
	bra.s	bpsrate1			; FA0E58

; cnvdec: d0.w binary -> d1.l BCD (Falcon cnvdec).
cnvdec:
	clr.l	d3				; FA0E5A
	clr.l	d1				; FA0E5C
div10:
	andi.l	#$ffff,d0			; FA0E5E
	divu.w	#$a,d0				; FA0E64
	move.l	d0,d2				; FA0E68
	swap	d2				; FA0E6A
	bsr.w	hexbcd2				; FA0E6C
	cmp.w	#$a,d0				; FA0E70
	bge.s	div10				; FA0E74
	move.w	d0,d2				; FA0E76
	bsr.w	hexbcd2				; FA0E78
	rts					; FA0E7C
hexbcd2:
	andi.l	#$ff,d2				; FA0E7E
	lsl.w	d3,d2				; FA0E84
	or.l	d2,d1				; FA0E86
	add.w	#4,d3				; FA0E88
	rts					; FA0E8C

; ascdec: ASCII decimal digits (a0 = least significant .. a3) -> d2.
ascdec:
	clr.l	d2				; FA0E8E
	clr.l	d0				; FA0E90
	cmpa.l	a0,a3				; FA0E92
	beq.s	ascdec1				; FA0E94
	moveq	#1,d1				; FA0E96
ascdec2:
	move.b	(a0)+,d0			; FA0E98
	andi.l	#$f,d0				; FA0E9A
	mulu.w	d1,d0				; FA0EA0
	add.l	d0,d2				; FA0EA2
	mulu.w	#$a,d1				; FA0EA4
	cmpa.l	a0,a3				; FA0EA8
	bhi.s	ascdec2				; FA0EAA
ascdec1:
	rts					; FA0EAC

; ikbdptr: a0 = kbufrec ($466), a1 = keyboard ACIA ($FFFFFC00).
ikbdptr:
	movea.l	#$466,a0			; FA0EAE
	movea.l	#keyboard,a1			; FA0EB4  keyboard ACIA
	rts					; FA0EBA

; ikbdput: send d1 to the IKBD.  Polls ACIA status bit 1 (TDRE).
; The Falcon source says "moveq #200,d7"; MOVEQ sign-extends it to -56
; and SUBQ.W counts from $FFC8, so the time-out is 65480 polls.
; out: Z set = sent, Z clear = time-out.
ikbdput:
	movem.l	d7/a0-a1,-(sp)			; FA0EBC
	bsr.s	ikbdptr				; FA0EC0
	moveq	#-56,d7				; FA0EC2  MOVEQ #200 sign-extends: 65480 polls
ikput0:
	btst	#1,0(a1)			; FA0EC4  ACIA status bit 1: TX data register empty
	bne.s	ikput1				; FA0ECA
	subq.w	#1,d7				; FA0ECC
	beq.s	ikput2				; FA0ECE
	bra.s	ikput0				; FA0ED0
ikput1:
	move.b	d1,2(a1)			; FA0ED2  ACIA data
	ori.b	#4,ccr				; FA0ED6
ikput3:
	movem.l	(sp)+,d7/a0-a1			; FA0EDA
	rts					; FA0EDE
ikput2:
	andi.b	#$fb,ccr			; FA0EE0
	bra.s	ikput3				; FA0EE4

; kbempty: empty the keyboard buffer, read the USART data register.
kbempty:
	move.w	d0,-(sp)			; FA0EE6
	clr.w	kibufhead.w			; FA0EE8  kibufhead = 0
	clr.w	kibuftail.w			; FA0EEC  kibuftail = 0
	move.b	mfpudr.w,d0			; FA0EF0  read MFP USART data
	move.w	(sp)+,d0			; FA0EF4
	rts					; FA0EF6

; constat: d0 = -1 if a key is buffered, else falls into conrs.
constat:
	moveq	#0,d0				; FA0EF8
	bsr.s	ikbdptr				; FA0EFA
	lea.l	6(a0),a2			; FA0EFC  kibufhead
	lea.l	8(a0),a3			; FA0F00  kibuftail
	cmpm.w	(a3)+,(a2)+			; FA0F04
	beq.s	conrs				; FA0F06
	moveq	#-1,d0				; FA0F08
	rts					; FA0F0A

; conrs/rsstat: RS232 input waiting?  Not checked when consol bit 1
; (loopback) is set.  rsstat polls MFP RSR bit 7 (buffer full).
; out: d0 = $7F if a byte is waiting, else 0.
conrs:
	btst	#1,consol.w			; FA0F0C  loopback: ignore RS232
	bne.s	norsin				; FA0F12
rsstat:
	tst.b	mfprsr.w			; FA0F14  MFP RSR bit 7: receive buffer full
	bpl.s	norsin				; FA0F18
	moveq	#127,d0				; FA0F1A
	rts					; FA0F1C
norsin:
	moveq	#0,d0				; FA0F1E
	rts					; FA0F20

; conin: wait for a key from the keyboard buffer or the MFP USART.
; out: d0.b = ASCII (a-z folded to A-Z), d1.b = scancode (0 from RS232).
conin:
	movem.l	a0-a3,-(sp)			; FA0F22
cpoll:
	bsr.s	constat				; FA0F26
	tst.w	d0				; FA0F28
	beq.s	cpoll				; FA0F2A
	bmi.s	cpoll1				; FA0F2C
	btst	#1,consol.w			; FA0F2E
	bne.s	cpoll				; FA0F34
	move.b	mfpudr.w,d0			; FA0F36  MFP USART data
	clr.b	d1				; FA0F3A
	bra.s	cwi3				; FA0F3C
cpoll1:
	movea.l	#$466,a0			; FA0F3E
	move.w	sr,-(sp)			; FA0F44
	ori.w	#$700,sr			; FA0F46  mask interrupts
	move.w	6(a0),d1			; FA0F4A
	cmp.w	8(a0),d1			; FA0F4E
	beq.s	cwi2				; FA0F52
	addq.w	#2,d1				; FA0F54
	cmp.w	4(a0),d1			; FA0F56
	bcs.s	cwi1				; FA0F5A
	moveq	#0,d1				; FA0F5C
cwi1:
	movea.l	0(a0),a1			; FA0F5E
	move.w	(a1,d1.w),d0			; FA0F62
	move.w	d1,6(a0)			; FA0F66
cwi2:
	move.w	(sp)+,sr			; FA0F6A
	move.w	d0,d1				; FA0F6C
	and.w	#$7f,d0				; FA0F6E  ASCII
	lsr.w	#8,d1				; FA0F72  scancode
cwi3:
	cmpi.b	#$61,d0				; FA0F74
	blt.s	cwi4				; FA0F78
	cmpi.b	#$7a,d0				; FA0F7A
	bgt.s	cwi4				; FA0F7E
	andi.b	#$df,d0				; FA0F80  to upper case
cwi4:
	movem.l	(sp)+,a0-a3			; FA0F84
	rts					; FA0F88

	.data			; $FAB130-$FAB8F0

; testl: test letters; index = entry in testad (18 entries).
testl:
	dc.b	'ROCKMSATDPHFLIVJQZ'		; FAB130

; qtbl / ztbl: letter sequences for Q (12) and Z (7).
qtbl:
	dc.b	'ROLTFIVMDPSJ'			; FAB142
ztbl:
	dc.b	'ROLTFIV',0			; FAB14E

; testad: test entry points, parallel to testl.
testad:
	dc.l	ramtst				; FAB156
	dc.l	romtst
	dc.l	colortst
	dc.l	keytst
	dc.l	miditst
	dc.l	rs232tst
	dc.l	audiotst
	dc.l	timtst
	dc.l	dmatst
	dc.l	portst
	dc.l	hires
	dc.l	floptst
	dc.l	rtctst
	dc.l	scsitst
	dc.l	vmetst
	dc.l	scctst
	dc.l	qtest
	dc.l	ztest
togselm:
	dc.b	' toggle select bit',0		; FAB19E
setselm:
	dc.b	' set select bit',0		; FAB1B1
clrselm:
	dc.b	' clear select bit',0		; FAB1C1
stmbmsg:
	dc.b	' '				; FAB1D3
stmbmsg1:
	dc.b	'M'				; FAB1D4
	.if	BCH2016
	dc.b	'B'				; FAB1D5
	.else
	dc.b	'b'				; FAB1D5
	.endif
	dc.b	'ytes ST RAM.  ',0		; FAB1D6
ttmbmsg:
	dc.b	' '				; FAB1E5
ttmbmsg1:
	dc.b	'M'				; FAB1E6
	.if	BCH2016
	dc.b	'B'				; FAB1E7
	.else
	dc.b	'b'				; FAB1E7
	.endif
	dc.b	'ytes TT RAM.',$d,$a,0		; FAB1E8
	.if	BCH2016

; hdrmsg: Rev 1.5 banner.  In Rev 1.6 the text is zeroed and menu2
; points at the bch2016 banner instead.
hdrmsg:
	dcb.b	68,0				; FAB1F7
	.else
hdrmsg:
	dc.b	$d,$a,9,9,'TT Field Service Diagnostic Rev. 1.5',$d,$a,9,9,9,9,6 ; FAB1F7
	dc.b	' 1991, Atari Corp.',$d,$a,$a
	.endif
	dc.b	0				; FAB23B
datem:
	dc.b	$d,$a,9,'OCT 18, 1991',$d,$a,0	; FAB23C
myname:
	dc.b	9,' by T.F.',$d,$a,0		; FAB24E
bpsmsg:
	dc.b	'Increase ',1,', Decrease ',2,$d,$a,0 ; FAB25A
tosmsg:
	dc.b	9,'  TOS ',0			; FAB273
kbrevm:
	dc.b	9,'Keyboard rev. ',0		; FAB27B
menumsg:
	dc.b	$d,$a,9,5,'R RAM        ',9,9,5,'O O.S. ROM',9,9,5 ; FAB28B
	dc.b	'C Color',$d,$a,9,5,'K Keyboard   ',9,9,5,'M MIDI    ',9,9
	dc.b	5,'S Serial Port',$d,$a,9,5,'A Audio      ',9,9,5,'T Timing  ',9
	dc.b	9,5,'D DMA Port',$d,$a,9,5,'F Floppy Disk',9,9,5,'P Printer/Joy Ports ',5
	dc.b	'H High resolution',$d,$a,9,5,'I SCSI BUS   ',9,9,5,'J SCC               ',5,'L Real-time Clock',$d
	dc.b	$a,9,5,'V VME ',$d,$a,0
menumsg2:
	dc.b	$a,9,5,'Q Run auto-mode long (R,O,L,T,F,I,V,M,D,P,S,J)',$d,$a,9,5,'Z Run auto-mode internal (R,O,L,T,F,I,V)',$d,$a,$a ; FAB38D
	dc.b	9,5,'E Examine/Modify memory',$d,$a,9,5,'B Set RS232 rate',$d,$a,9,5
	dc.b	'? Help',$d,$a,$a,9,'Enter letter(s), and RETURN: ',0
pasmsg:
	dc.b	'Pass',0			; FAB446
falmsg:
	dc.b	'Fail at cycle:',0		; FAB44B
qcomplt:
	dc.b	'Q Tests Completed',0		; FAB45A
zcomplt:
	dc.b	'Z Tests Completed',0		; FAB46C
keybdm:
	dc.b	'Keyboard failed, connect RS232 terminal',$d,$a,0 ; FAB47E
cyclem:
	dc.b	'Cycle: ',0			; FAB4A8
stopm:
	dc.b	'Stopped. Press RET to continue, other key to quit.',0 ; FAB4B0
fullbuf:
	dc.b	'Keyboard buffer full',$d,$a,0	; FAB4E3
help1:
	dc.b	'Select  a single  test or any combination of  tests by typing  the correspondingletter or  letters,  then typing the RETURN key.   To run repeated cycles of thetest or (tests), follow the last letter with the number of cycles to run.',$d,$a,$a,'For example,  ',$22,'RSM25',$22,',  will run RAM, Serial, and MIDI tests 25 times.   If 0 isentered, testing will be continuous.',$d,$a,$a ; FAB4FA
	dc.b	'Use the  ESC  key to quit the test cycle.  In some cases  there will be a  delaybefore control returns to the keyboard.',$d,$a,$a,'An RS232 terminal may be used for input and display.  The Serial RS232 test willnot pass if a terminal is installed in place of the loopback plug.',$d,$a,$a,'If an error occurs,  an error message will be displayed and the screen will turnred. When  the test completes,  Pass or Fail will  be displayed,  and the screenwill turn green or red.',$d,$a,$a
	dc.b	'If multiple  tests are run  and an  error occurs  on any test,  the screen  willremain red, although successive tests pass.  Once the test has halted, the SPACEBAR  is used to return to the menu.',$d,$a,$a,$d,$a,0,0

;----------------------------------------------------------------------------
; keybd.s : K: keyboard test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; K: keyboard test.  Falcon equivalent: KEYBD.S keytst (older form:
; no KeyStruck 'all keys hit' tracking, no RTC pass flags).
;  1. keyres: enable the MFP ACIA interrupt, send IKBD reset ($80,$01),
;     wait for the self-test reply (counted timeout $F000 constat polls).
;     K1 'Keyboard not responding'  - no byte before the timeout
;     K2 'Keyboard status error'    - reply & $F0 <> $F0
;     K0 'Stuck key: <key>'         - a break code $80-$EF arrived
;     OK: kbrev ($281) = (reply & $0F) + 1, consol bit 0 cleared.
;  2. In multiple-test mode (consol & $38) only step 1 runs: Pass/Fail.
;  3. Otherwise interactive: draw the keyboard in reverse video, MOUSE
;     block (L R buttons and 4 arrows); each make code redraws its key in
;     normal video, clicks the PSG and logs the key name below; mouse
;     packets light the buttons/arrows.  Shift+Esc returns (consol bit 7
;     set), without a Pass/Fail line.

	.include	"hdr.s"

	.globl	keyres,keytst,lar
	.extern	ascii_out,clearsc,conin,constat,crlf,disint
	.extern	dspmsg,dsppf,dspspc,dsptst,enabint,falmsg
	.extern	grnsound,ikbdput,move_cursor,pasmsg,sndoff

	.text			; $FA294E-$FA2DA4

; keytst: K - keyboard test (menu entry)
; out: Pass/Fail after keyres in multi-test mode; interactive otherwise
; Falcon KEYBD.S keytst.
keytst:
	movea.l	#keytstm,a5			; FA294E
	bsr.w	dsptst				; FA2954  dsptst: title
	bsr.w	keyres				; FA2958  IKBD reset test
	tst.w	d0				; FA295C
	bne.s	krfail				; FA295E
	move.b	consol.w,d1			; FA2960  consol
	andi.b	#$38,d1				; FA2964  multiple-test bits
	beq.s	keyfull				; FA2968
	tst.w	d0				; FA296A
	bne.s	krfail				; FA296C
	lea.l	pasmsg.l,a5			; FA296E
	bra.s	krdsp				; FA2974
krfail:
	lea.l	falmsg.l,a5			; FA2976
krdsp:
	bsr.w	dsppf				; FA297C  dsppf
	rts					; FA2980

; keyfull: interactive keyboard display
; Clear screen, key log starts at (0,16).  Keyboard type from the TOS
; configuration byte $E0001D: non-zero (not USA) clears usrom ($29A).
; TT bug: usrom is never set to $FF here (Falcon does), so the U.S.
; layout is shown only if $29A was already non-zero.
keyfull:
	bsr.w	clearsc				; FA2982  clearsc
	move.w	#0,sav_x.w			; FA2986  sav_x: key log column
	move.w	#$10,sav_y.w			; FA298C  sav_y: key log row
	move.w	#$10,scrtop.w			; FA2992  scrtop
	tst.b	$e0001d.l			; FA2998  TOS config low byte: 0 = USA NTSC
	beq.s	kbegin				; FA299E
	clr.b	usrom.w				; FA29A0  usrom = 0: European
kbegin:
	bclr	#4,v_stat_0.w			; FA29A4  v_stat_0 bit 4 off: normal video
	lea.l	ukkey.l,a5			; FA29AA
	tst.b	usrom.w				; FA29B0
	beq.s	kbtype				; FA29B4
	lea.l	uskey.l,a5			; FA29B6
kbtype:
	bsr.w	dspmsg				; FA29BC
	lea.l	escmsg.l,a5			; FA29C0
	bsr.w	dspmsg				; FA29C6
	bset	#4,v_stat_0.w			; FA29CA  reverse video
	moveq	#1,d2				; FA29D0  scan codes 1..$72
kbdsp:
	bsr.w	dspkey				; FA29D2
	addi.b	#1,d2				; FA29D6
	cmpi.b	#$73,d2				; FA29DA
	bne.s	kbdsp				; FA29DE
	moveq	#58,d0				; FA29E0
	moveq	#4,d1				; FA29E2
	bsr.w	move_cursor			; FA29E4  gotoxy(58,4)
	lea.l	mousmsg.l,a5			; FA29E8
	bsr.w	dspmsg				; FA29EE
	bsr.w	mov_lb				; FA29F2
	bsr.w	mov_rb				; FA29F6
	bsr.w	mov_lf				; FA29FA
	bsr.w	mov_rt				; FA29FE
	bsr.w	mov_up				; FA2A02
	bsr.w	mov_dn				; FA2A06

; keydsp: main loop.  New make code -> kdsp1.  Otherwise check the
; mouse, then the break-code ring $48C-$493 (head $484, tail $488) that
; the ACIA interrupt handler fills; a break plays a tone (audio SFA363A)
; and should redraw the key in reverse video.  NOTE: SFA363A returns
; with d2 = 0, so dspkey draws nothing: released keys stay highlighted.
keydsp:
	bsr.w	constat				; FA2A0A  constat: make code waiting?
	tst.w	d0				; FA2A0E
	bne.s	kdsp1				; FA2A10
	bsr.w	chkmouse			; FA2A12  mouse activity
	movea.l	brkptrt.w,a0			; FA2A16  break ring tail
	cmpa.l	brkptrh.w,a0			; FA2A1A  head: empty?
	beq.s	keydsp				; FA2A1E
	move.b	(a0)+,d2			; FA2A20  break code
	andi.b	#$7f,d2				; FA2A22
	cmpa.l	#$494,a0			; FA2A26  end of ring $48C-$493?
	bne.w	kbrk1				; FA2A2C
	movea.l	#$48c,a0			; FA2A30
kbrk1:
	move.l	a0,brkptrt.w			; FA2A36
	bsr.w	grnsound			; FA2A3A  audio: break tone (clobbers d2)
	bset	#4,v_stat_0.w			; FA2A3E
	bsr.w	dspkey				; FA2A44  dspkey (d2 = 0 here)
	bra.s	keydsp				; FA2A48

; kdsp1: get the key (conin: d0 ASCII, d1 scan code), click.
; Shift+Esc (kbshift $49E bit 7): set consol bit 7 and return.
; Else redraw the key in normal video and append its name to the log
; (RETURN, ENTER and SPACE use short names).
kdsp1:
	bsr.w	conin				; FA2A4A  conin: d0 ASCII, d1 scan code
	bsr.w	click				; FA2A4E  click
	cmpi.b	#$1b,d0				; FA2A52  Esc?
	bne.s	kvid				; FA2A56
	btst	#7,kbshift.w			; FA2A58  kbshift bit 7 (shift)
	beq.w	kvid				; FA2A5E
	bclr	#4,v_stat_0.w			; FA2A62
	bset	#7,consol.w			; FA2A68  consol bit 7 (autoky)
	rts					; FA2A6E
kvid:
	bclr	#4,v_stat_0.w			; FA2A70
	move.b	d1,d2				; FA2A76
	bsr.w	dspkey				; FA2A78
	bset	#4,v_stat_0.w			; FA2A7C
	andi.w	#$ff,d2				; FA2A82
	cmpi.b	#$1c,d2				; FA2A86  Return
	bne.w	kdsp2				; FA2A8A
	lea.l	sret.l,a5			; FA2A8E
	bra.w	kdsp5				; FA2A94
kdsp2:
	cmpi.b	#$72,d2				; FA2A98  Enter
	bne.w	kdsp3				; FA2A9C
	lea.l	senter.l,a5			; FA2AA0
	bra.w	kdsp5				; FA2AA6
kdsp3:
	cmpi.b	#$39,d2				; FA2AAA  Space
	bne.w	kdsp4				; FA2AAE
	lea.l	sspace.l,a5			; FA2AB2
	bra.w	kdsp5				; FA2AB8
kdsp4:
	lsl.w	#2,d2				; FA2ABC
	lea.l	keychr.l,a0			; FA2ABE
	movea.l	(a0,d2.w),a5			; FA2AC4
kdsp5:
	move.w	sav_y.w,d1			; FA2AC8
	move.w	sav_x.w,d0			; FA2ACC
	bsr.w	move_cursor			; FA2AD0  gotoxy log position
	bsr.w	dspmsg				; FA2AD4
	bsr.w	dspspc				; FA2AD8
	move.w	v_cur_cx.w,sav_x.w		; FA2ADC
	move.w	v_cur_cy.w,sav_y.w		; FA2AE2
	bra.w	keydsp				; FA2AE8

; chkmouse: show mouse activity
; rmb ($49F) bit 0 right / bit 1 left button: normal video while down.
; jstat0 ($23B, x) / jstat1 ($23A, y) non-zero: light the arrow for the
; sign of the movement, remember it in tempb ($2A2), 5-pass hold count
; in timflg ($28A).  nomouse: when the count expires, dim them again.
chkmouse:
	tst.b	rmb.w				; FA2AEC  rmb: mouse buttons changed?
	beq.w	nomouse				; FA2AF0
	bset	#4,v_stat_0.w			; FA2AF4
	btst	#0,rmb.w			; FA2AFA  right button down?
	beq.s	rmous0				; FA2B00
	bclr	#4,v_stat_0.w			; FA2B02
rmous0:
	bsr.w	mov_rb				; FA2B08
	bset	#4,v_stat_0.w			; FA2B0C
	btst	#1,rmb.w			; FA2B12  left button down?
	beq.s	rmous1				; FA2B18
	bclr	#4,v_stat_0.w			; FA2B1A
rmous1:
	bsr.w	mov_lb				; FA2B20
	tst.b	jstat0.w			; FA2B24  jstat0: mouse x moved?
	beq.s	rmous2				; FA2B28
	bclr	#4,v_stat_0.w			; FA2B2A
	btst	#7,jstat0.w			; FA2B30  negative = left
	beq.s	rmxp				; FA2B36
	bsr.w	mov_lf				; FA2B38
	bset	#0,tempb.w			; FA2B3C
	bra.s	rmous2				; FA2B42
rmxp:
	bsr.w	mov_rt				; FA2B44
	bset	#1,tempb.w			; FA2B48
rmous2:
	clr.b	jstat0.w			; FA2B4E
	tst.b	jstat1.w			; FA2B52  jstat1: mouse y moved?
	beq.s	rmous3				; FA2B56
	bclr	#4,v_stat_0.w			; FA2B58
	btst	#7,jstat1.w			; FA2B5E  negative = up
	bne.s	rmyp				; FA2B64
	bsr.w	mov_dn				; FA2B66
	bset	#3,tempb.w			; FA2B6A
	bra.s	rmous3				; FA2B70
rmyp:
	bsr.w	mov_up				; FA2B72
	bset	#2,tempb.w			; FA2B76
rmous3:
	clr.b	jstat1.w			; FA2B7C
	clr.b	rmb.w				; FA2B80
	move.b	#5,timflg.w			; FA2B84  timflg: hold arrows for 5 passes
	rts					; FA2B8A
nomouse:
	tst.b	tempb.w				; FA2B8C  tempb: arrows lit?
	beq.w	chkmousx			; FA2B90
	subi.b	#1,timflg.w			; FA2B94
	bne.w	chkmousx			; FA2B9A
	bset	#4,v_stat_0.w			; FA2B9E
	btst	#0,tempb.w			; FA2BA4
	beq.w	nmous1				; FA2BAA
	bsr.w	mov_lf				; FA2BAE
nmous1:
	btst	#1,tempb.w			; FA2BB2
	beq.w	nmous2				; FA2BB8
	bsr.w	mov_rt				; FA2BBC
nmous2:
	btst	#2,tempb.w			; FA2BC0
	beq.w	nmous3				; FA2BC6
	bsr.w	mov_up				; FA2BCA
nmous3:
	btst	#3,tempb.w			; FA2BCE
	beq.w	nmous4				; FA2BD4
	bsr.w	mov_dn				; FA2BD8
nmous4:
	clr.b	tempb.w				; FA2BDC
chkmousx:
	rts					; FA2BE0

; mov_rb .. mov_up: draw the mouse button / arrow legends of the
; MOUSE block (columns 58-62, rows 6-12).
mov_rb:
	moveq	#61,d0				; FA2BE2
	moveq	#6,d1				; FA2BE4
	bsr.w	move_cursor			; FA2BE6  gotoxy(61,6)
	move.b	#$52,d1				; FA2BEA
	bsr.w	ascii_out			; FA2BEE  ascii_out 'R'
	rts					; FA2BF2
mov_lb:
	moveq	#59,d0				; FA2BF4
	moveq	#6,d1				; FA2BF6
	bsr.w	move_cursor			; FA2BF8  gotoxy(59,6)
	move.b	#$4c,d1				; FA2BFC
	bsr.w	ascii_out			; FA2C00  ascii_out 'L'
	rts					; FA2C04
mov_lf:
	moveq	#58,d0				; FA2C06
	moveq	#10,d1				; FA2C08
	bsr.w	move_cursor			; FA2C0A
	lea.l	lar.l,a5			; FA2C0E
	bsr.w	dspmsg				; FA2C14
	rts					; FA2C18
mov_rt:
	moveq	#62,d0				; FA2C1A
	moveq	#10,d1				; FA2C1C
	bsr.w	move_cursor			; FA2C1E
	lea.l	rar.l,a5			; FA2C22
	bsr.w	dspmsg				; FA2C28
	rts					; FA2C2C
mov_dn:
	moveq	#60,d0				; FA2C2E
	moveq	#12,d1				; FA2C30
	bsr.w	move_cursor			; FA2C32
	lea.l	dnar.l,a5			; FA2C36
	bsr.w	dspmsg				; FA2C3C
	rts					; FA2C40
mov_up:
	moveq	#60,d0				; FA2C42
	moveq	#8,d1				; FA2C44
	bsr.w	move_cursor			; FA2C46
	lea.l	upar.l,a5			; FA2C4A
	bsr.w	dspmsg				; FA2C50
	rts					; FA2C54

; dspkey: draw the legend of key d2 (scan code $01-$72) at its keypos
; position.  Non-US layout: $2B shows '#' and $60 (ISO key) shows '\'.
dspkey:
	move.l	d2,-(sp)			; FA2C56
	cmpi.b	#$72,d2				; FA2C58  beyond $72: no key
	bgt.s	dspkey1				; FA2C5C
	andi.l	#$ff,d2				; FA2C5E
	lsl.b	#1,d2				; FA2C64  word index
	lea.l	keypos.l,a0			; FA2C66
	move.w	(a0,d2.w),d1			; FA2C6C  column<<8 | row
	beq.s	dspkey1				; FA2C70
	move.l	d2,-(sp)			; FA2C72
	move.w	d1,d0				; FA2C74
	andi.w	#$ff,d1				; FA2C76
	lsr.w	#8,d0				; FA2C7A
	bsr.w	move_cursor			; FA2C7C  gotoxy
	move.l	(sp)+,d2			; FA2C80
	tst.b	usrom.w				; FA2C82  usrom
	bne.s	dspkey5				; FA2C86
	cmpi.w	#$2b00,d2			; FA2C88  UK '#' key
	beq.s	dspkey2				; FA2C8C
	cmpi.w	#$6000,d2			; FA2C8E  ISO key
	beq.s	dspkey3				; FA2C92
dspkey5:
	lsl.w	#1,d2				; FA2C94  long index
	lea.l	keychr.l,a0			; FA2C96
	movea.l	(a0,d2.w),a5			; FA2C9C
	beq.s	dspkey1				; FA2CA0
dspkey4:
	bsr.w	dspmsg				; FA2CA2
dspkey1:
	move.l	(sp)+,d2			; FA2CA6
	rts					; FA2CA8
dspkey2:
	lea.l	numsgn.l,a5			; FA2CAA
	bra.s	dspkey4				; FA2CB0
dspkey3:
	lea.l	bslash.l,a5			; FA2CB2
	bra.s	dspkey4				; FA2CB8

; keyres: IKBD reset and self-test check
; out: d0 = 0 pass, -1 fail (red background)
; Enables MFP channel 6 (ACIA), sends $80,$01 through ikbdput (polls
; the keyboard ACIA TDRE at $FFFFFC00 bit 1, writes $FFFFFC02), clears
; brkcod ($290) and the input ring, sets kstate ($49C) bit 3 so the
; interrupt handler buffers the completion code.  Timeout: $F000 calls
; of constat (loop count, depends on CPU/ROM speed).
; Stuck key: break code < $F0 (signed compare, so $80-$EF) in brkcod;
; break codes of $70-$72 equal completion codes and are not detected.
; K1/K2 also set consol bit 0 and disable the ACIA interrupt.
keyres:
	moveq	#6,d0				; FA2CBA  MFP channel 6: ACIA
	bsr.w	enabint				; FA2CBC  enabint
	moveq	#-128,d1			; FA2CC0  IKBD reset command $80
	bsr.w	ikbdput				; FA2CC2  ikbdput
	moveq	#1,d1				; FA2CC6  $01
	bsr.w	ikbdput				; FA2CC8
	clr.b	brkcod.w			; FA2CCC  brkcod
	clr.w	kibufhead.w			; FA2CD0  kibufhead
	clr.w	kibuftail.w			; FA2CD4  kibuftail
	bset	#3,kstate.w			; FA2CD8  kstate bit 3: buffer the completion code
	move.l	#$f000,d7			; FA2CDE  timeout count
keycomp:
	bsr.w	constat				; FA2CE4  constat
	tst.w	d0				; FA2CE8
	bne.s	gotstat				; FA2CEA
	sub.l	#1,d7				; FA2CEC
	bne.s	keycomp				; FA2CF2
	lea.l	kbto.l,a5			; FA2CF4  K1 Keyboard not responding
	bsr.w	dspmsg				; FA2CFA
	bra.s	kbfail				; FA2CFE
badstat:
	lea.l	kbresm.l,a5			; FA2D00  K2 Keyboard status error
kbfail:
	bset	#0,consol.w			; FA2D06  consol bit 0: keyboard failed
	moveq	#6,d0				; FA2D0C
	bsr.w	disint				; FA2D0E  disint: ACIA interrupt off
kbfal0:
	move.w	#$500,palette.w			; FA2D12  red background
	moveq	#-1,d0				; FA2D18
	rts					; FA2D1A
gotstat:
	bsr.w	conin				; FA2D1C  conin
	move.b	d1,kbrev.w			; FA2D20  kbrev
	andi.b	#$f0,d1				; FA2D24
	cmp.b	#$f0,d1				; FA2D28  completion code $Fx?
	bne.s	badstat				; FA2D2C
	cmpi.b	#$f0,brkcod.w			; FA2D2E  brkcod: break code seen? (signed)
	blt.w	stuck				; FA2D34
	andi.b	#$f,kbrev.w			; FA2D38
	addi.b	#1,kbrev.w			; FA2D3E  revision = code + 1
	bclr	#0,consol.w			; FA2D44  consol bit 0 clear
	moveq	#0,d0				; FA2D4A
	rts					; FA2D4C
stuck:
	lea.l	kstuck.l,a5			; FA2D4E  K0 Stuck key:
	bsr.w	dspmsg				; FA2D54
	move.b	brkcod.w,d1			; FA2D58
	andi.w	#$7f,d1				; FA2D5C
	lsl.w	#2,d1				; FA2D60
	lea.l	keychr.l,a0			; FA2D62
	movea.l	(a0,d1.w),a5			; FA2D68
	bsr.w	dspmsg				; FA2D6C
	bsr.w	crlf				; FA2D70
	bra.s	kbfal0				; FA2D74

; click: key click on the PSG.  Writes clicktb register/value pairs
; via $FFFF8800/$FFFF8802, waits $C00 loops, then sndoff (volume of
; channels A-C = 0).
click:
	lea.l	psgsel.w,a1			; FA2D76  PSG register select
	lea.l	psgwr.w,a2			; FA2D7A  PSG write data
	lea.l	clicktb.l,a0			; FA2D7E
click1:
	move.b	(a0)+,(a1)			; FA2D84  select register
	move.b	(a0)+,(a2)			; FA2D86  write value
	cmpa.l	#keypos,a0			; FA2D88
	bne.s	click1				; FA2D8E
	move.l	#$c00,d7			; FA2D90
wtclic:
	sub.l	#1,d7				; FA2D96  wait
	bne.s	wtclic				; FA2D9C
	bsr.w	sndoff				; FA2D9E  sndoff
	rts					; FA2DA2

	.data			; $FAC1A6-$FAC668

; clicktb: PSG register,value pairs: tone A period $3B, noise 0,
; mixer $FE (tone A only, ports A/B output), A volume = envelope,
; envelope shape 3, envelope period $0180.
clicktb:
	dc.b	0,$3b,6,0,7,$fe,8,$10,$d,3,$b,$80 ; FAC1A6
	dc.b	$c,1

; keypos: column,row of each scan code $00-$72 (0,0 = no key).
; Identical to the Falcon KEYBD.S table.
keypos:
	dc.b	0,0,5,6,7,6,9,6,$b,6,$d,6	; FAC1B4
	dc.b	$f,6,$11,6,$13,6,$15,6,$17,6,$19,6
	dc.b	$1b,6,$1d,6,'!',6,5,8,8,8,$a,8
	dc.b	$c,8,$e,8,$10,8,$12,8,$14,8,$16,8
	dc.b	$18,8,$1a,8,$1c,8,$1e,8,' ',8,5,$a
	dc.b	9,$a,$b,$a,$d,$a,$f,$a,$11,$a,$13,$a
	dc.b	$15,$a,$17,$a,$19,$a,$1b,$a,$1d,$a,$1f,6
	dc.b	5,$c,$22,$a,$a,$c,$c,$c,$e,$c,$10,$c
	dc.b	$12,$c,$14,$c,$16,$c,$18,$c,$1a,$c,$1c,$c
	dc.b	$1e,$c,0,0,7,$e,$b,$e,$1d,$e,6,4
	dc.b	9,4,$c,4,$f,4,$12,4,$15,4,$18,4
	dc.b	$1b,4,$1e,4,'!',4,0,0,0,0,'*',8
	dc.b	'(',8,0,0,'4',8,'&',$a,0,0,'*',$a
	dc.b	'4',$a,0,0,'(',$a,0,0,'&',8,$22,8
	dc.b	0,0,0,0,0,0,0,0,0,0,0,0
	dc.b	0,0,0,0,0,0,0,0,0,0,0,0
	dc.b	8,$c,')',6,'&',6,'.',6,'0',6,'2',6
	dc.b	'4',6,'.',8,'0',8,'2',8,'.',$a,'0',$a
	dc.b	'2',$a,'.',$c,'0',$c,'2',$c,'.',$e,'2',$e
	dc.b	'4',$c

; keychr: legend string pointer for each scan code $00-$72
keychr:
	dc.l	0				; FAC29A
	dc.l	kescape
	dc.l	k1
	dc.l	k2
	dc.l	k3
	dc.l	k4
	dc.l	k5
	dc.l	k6
	dc.l	k7
	dc.l	k8
	dc.l	k9
	dc.l	k0
	dc.l	kminus
	dc.l	kequal
	dc.l	bacsp
	dc.l	tabk
	dc.l	kq
	dc.l	kw
	dc.l	ke
	dc.l	kr
	dc.l	kt
	dc.l	ky
	dc.l	ku
	dc.l	ki
	dc.l	ko
	dc.l	kp
	dc.l	lbrack
	dc.l	rbrack
	dc.l	retk
	dc.l	cntl
	dc.l	ka
	dc.l	ks
	dc.l	kd
	dc.l	kf
	dc.l	kg
	dc.l	kh
	dc.l	kj
	dc.l	kk
	dc.l	kl
	dc.l	semi
	dc.l	rapos
	dc.l	lapos
	dc.l	lshf
	dc.l	bslash
	dc.l	kz
	dc.l	kx
	dc.l	kc
	dc.l	kv
	dc.l	kb
	dc.l	kn
	dc.l	km
	dc.l	kcomma
	dc.l	kperiod
	dc.l	fslash
	dc.l	rshf
	dc.l	0
	dc.l	kalt
	dc.l	spcbar
	dc.l	caploc
	dc.l	kf1
	dc.l	kf2
	dc.l	kf3
	dc.l	kf4
	dc.l	kf5
	dc.l	kf6
	dc.l	kf7
	dc.l	kf8
	dc.l	kf9
	dc.l	kf10
	dc.l	0
	dc.l	0
	dc.l	khome
	dc.l	upar
	dc.l	0
	dc.l	kminus
	dc.l	lar
	dc.l	0
	dc.l	rar
	dc.l	kplus
	dc.l	0
	dc.l	dnar
	dc.l	0
	dc.l	kinsert
	dc.l	kdel
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	0
	dc.l	kiso
	dc.l	kundo
	dc.l	khelp
	dc.l	lparen
	dc.l	rparen
	dc.l	fslash
	dc.l	asterisk
	dc.l	k7
	dc.l	k8
	dc.l	k9
	dc.l	k4
	dc.l	k5
	dc.l	k6
	dc.l	k1
	dc.l	k2
	dc.l	k3
	dc.l	kzero
	dc.l	kperiod
	dc.l	kenter
kescape:
	dc.b	$1b,0				; FAC466
k1:
	dc.b	'1',0				; FAC468
k2:
	dc.b	'2',0				; FAC46A
k3:
	dc.b	'3',0				; FAC46C
k4:
	dc.b	'4',0				; FAC46E
k5:
	dc.b	'5',0				; FAC470
k6:
	dc.b	'6',0				; FAC472
k7:
	dc.b	'7',0				; FAC474
k8:
	dc.b	'8',0				; FAC476
k9:
	dc.b	'9',0				; FAC478
k0:
	dc.b	'0',0				; FAC47A
kminus:
	dc.b	'-',0				; FAC47C
kplus:
	dc.b	'+',0				; FAC47E
kequal:
	dc.b	'=',0				; FAC480
bacsp:
	dc.b	'BS',0				; FAC482
tabk:
	dc.b	'TB',0				; FAC485
kq:
	dc.b	'Q',0				; FAC488
kw:
	dc.b	'W',0				; FAC48A
ke:
	dc.b	'E',0				; FAC48C
kr:
	dc.b	'R',0				; FAC48E
kt:
	dc.b	'T',0				; FAC490
ky:
	dc.b	'Y',0				; FAC492
ku:
	dc.b	'U',0				; FAC494
ki:
	dc.b	'I',0				; FAC496
ko:
	dc.b	'O',0				; FAC498
kp:
	dc.b	'P',0				; FAC49A
lbrack:
	dc.b	'[',0				; FAC49C
rbrack:
	dc.b	']',0				; FAC49E
retk:
	dc.b	' ',$a,8,' ',$a,8,8,'RT',0	; FAC4A0
cntl:
	dc.b	'CTL',0				; FAC4AA
ka:
	dc.b	'A',0				; FAC4AE
ks:
	dc.b	'S',0				; FAC4B0
kd:
	dc.b	'D',0				; FAC4B2
kf:
	dc.b	'F',0				; FAC4B4
kg:
	dc.b	'G',0				; FAC4B6
kh:
	dc.b	'H',0				; FAC4B8
kj:
	dc.b	'J',0				; FAC4BA
kk:
	dc.b	'K',0				; FAC4BC
kl:
	dc.b	'L',0				; FAC4BE
semi:
	dc.b	$3b,0				; FAC4C0
rapos:
	dc.b	$27,0				; FAC4C2
lapos:
	dc.b	'`',0				; FAC4C4
lshf:
	dc.b	' SH ',0			; FAC4C6
bslash:
	dc.b	$5c,0				; FAC4CB
kz:
	dc.b	'Z',0				; FAC4CD
kx:
	dc.b	'X',0				; FAC4CF
kc:
	dc.b	'C',0				; FAC4D1
kv:
	dc.b	'V',0				; FAC4D3
kb:
	dc.b	'B',0				; FAC4D5
kn:
	dc.b	'N',0				; FAC4D7
km:
	dc.b	'M',0				; FAC4D9
kcomma:
	dc.b	',',0				; FAC4DB
kperiod:
	dc.b	'.',0				; FAC4DD
fslash:
	dc.b	'/',0				; FAC4DF
rshf:
	dc.b	'SH',0				; FAC4E1
kalt:
	dc.b	'AL',0				; FAC4E4
spcbar:
	dc.b	'      SPACE      ',0		; FAC4E7
caploc:
	dc.b	'CL',0				; FAC4F9
kf1:
	dc.b	'F1',0				; FAC4FC
kf2:
	dc.b	'F2',0				; FAC4FF
kf3:
	dc.b	'F3',0				; FAC502
kf4:
	dc.b	'F4',0				; FAC505
kf5:
	dc.b	'F5',0				; FAC508
kf6:
	dc.b	'F6',0				; FAC50B
kf7:
	dc.b	'F7',0				; FAC50E
kf8:
	dc.b	'F8',0				; FAC511
kf9:
	dc.b	'F9',0				; FAC514
kf10:
	dc.b	'F10',0				; FAC517
khome:
	dc.b	'H',0				; FAC51B
upar:
	dc.b	1,0				; FAC51D
lar:
	dc.b	4,0				; FAC51F
rar:
	dc.b	3,0				; FAC521
dnar:
	dc.b	2,0				; FAC523
kinsert:
	dc.b	'I',0				; FAC525
kdel:
	dc.b	'D',0				; FAC527
kiso:
	dc.b	' ',0				; FAC529
kundo:
	dc.b	'UN',0				; FAC52B
khelp:
	dc.b	'HP',0				; FAC52E
lparen:
	dc.b	'(',0				; FAC531
rparen:
	dc.b	')',0				; FAC533
asterisk:
	dc.b	'*',0				; FAC535
kzero:
	dc.b	'0  ',0				; FAC537
kenter:
	dc.b	'E',$a,8,' ',$a,8,' ',0		; FAC53B
numsgn:
	dc.b	'#',0				; FAC543
keytstm:
	dc.b	'Keyboard test',0		; FAC545
mousmsg:
	dc.b	'MOUSE',0			; FAC553
sret:
	dc.b	'RT',0				; FAC559
senter:
	dc.b	'ENTER',0			; FAC55C
sspace:
	dc.b	'SPACE',0			; FAC562
kstuck:
	dc.b	$d,$a,'K0 Stuck key: ',0	; FAC568
kbto:
	dc.b	$d,$a,'K1 Keyboard not responding',$d,$a,0 ; FAC579
kbresm:
	dc.b	$d,$a,'K2 Keyboard status error',$d,$a,0 ; FAC598
ukkey:
	dc.b	9,'European keyboard (U.K. keytops shown)',$d,$a,9,'Press keys and watch screen to verify closure',$d,$a,0 ; FAC5B5
uskey:
	dc.b	9,'U.S. keyboard',$d,$a,9,'Press keys and watch screen to verify closure',$d,$a,0 ; FAC60F
escmsg:
	dc.b	9,'Hit shift Esc to exit',0,0	; FAC650

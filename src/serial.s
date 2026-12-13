;----------------------------------------------------------------------------
; serial.s : S: MFP RS232 loopback test
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; S: RS232 loopback test on the MFP (68901) USART and PSG port A
; handshake lines.  Needs a loopback plug: TxD-RxD, DTR-RI and DCD,
; RTS-CTS.  Falcon equivalent: SERIAL.S rs232tst (same code).
;  1. PSG reg 7 = $C0, port A = $18 (DTR, RTS high).  Drop DTR and wait
;     (wait = 1000 loops) for the RI interrupt (MFP ch 14), then DCD
;     (ch 1); drop RTS and wait for CTS (ch 2).  Handlers clear intflg
;     ($20C) bits 6/1/2; still set -> S9 / SA / SB.
;  2. 9600 bps polled: send 'No loopback connector' with echo check.
;  3. UCR $9C (odd parity), polled: $55,$AA,$00,$FF,$E5,$D1 at 300, 600,
;     1200, 2400, 4800, 9600, 19200 bps (timer D 64..1).
;  4. Interrupt-driven at 9600: tx-empty handler sends 1..255, rx-full
;     handler stores into rcvbyt; wait until rcvbyt = $FF (S5 if not).
;     Then transmitter underrun must have been seen (TSR bit 6).
;  5. Receiver overrun: send $55, wait for it, send $AA without reading;
;     the rx-error interrupt must report RSR bit 6 (overrun).
; Error bits: erflg0 ($4A6) 0 S4 overrun, 1 S3 parity, 2 S2 framing,
; 3 S1 mismatch, 4 S0 not received, 5 S5 no IRQ, 6 S7, 7 S8 (never set
; here); erflg1 ($4A7) 0 S9, 1 SA, 2 SB, 3 S6 transmit timeout, 4 SC
; (never set), 6 no underrun, 7 no overrun interrupt (Fail, no message).

	.include	"hdr.s"

	.globl	dsprate,rs232tst
	.extern	disint,dspmsg,dsppf,dsptst,enabint,falmsg
	.extern	pasmsg,rsinit,setbps,wait

	.text			; $FA2F9A-$FA327E

; rs232tst: S - RS232 loopback test (menu entry)
; out: Pass/Fail; erflg0/erflg1 error bits (see module header)
; Falcon SERIAL.S rs232tst.  consol bit 1 (no terminal I/O) set during
; the test and restored.  RS232 rate restored from rsrate ($232).
; The bclr/bset on $FFFF8802 are read-modify-write: reading $FFFF8802
; must return PSG register 14 (port A) for this to work.
rs232tst:
	clr.b	erflg0.w			; FA2F9A  clear erflg0
	clr.b	erflg1.w			; FA2F9E  clear erflg1
	movea.l	#rs232m,a5			; FA2FA2
	bsr.w	dsptst				; FA2FA8  dsptst: title
	move.b	consol.w,-(sp)			; FA2FAC  save consol
	bset	#1,consol.w			; FA2FB0  consol bit 1: no terminal I/O
	lea.l	psgwr.w,a0			; FA2FB6  PSG write data
	move.b	#7,psgsel.w			; FA2FBA  PSG reg 7: mixer / port direction
	move.b	#$c0,(a0)			; FA2FC0  ports A and B output
	move.b	#$e,psgsel.w			; FA2FC4  PSG reg 14: port A
	move.b	#$18,(a0)			; FA2FCA  DTR (bit 4), RTS (bit 3) high
	bset	#6,intflg.w			; FA2FCE  intflg bit 6: RI interrupt pending
	moveq	#14,d0				; FA2FD4  MFP channel 14: RS232 RI
	bsr.w	enabint				; FA2FD6  enabint
	bclr	#4,(a0)				; FA2FDA  DTR low (RMW of $FFFF8802)
	bsr.w	wait				; FA2FDE  wait
	btst	#6,intflg.w			; FA2FE2  cleared by the RI handler?
	beq.s	dtr1				; FA2FE8
	bset	#0,erflg1.w			; FA2FEA  S9 RI-DTR not connected
dtr1:
	moveq	#14,d0				; FA2FF0
	bsr.w	disint				; FA2FF2  disint
	bset	#4,(a0)				; FA2FF6  DTR high
	bset	#1,intflg.w			; FA2FFA  intflg bit 1: DCD
	moveq	#1,d0				; FA3000  MFP channel 1: RS232 DCD
	bsr.w	enabint				; FA3002
	bclr	#4,(a0)				; FA3006  DTR low
	bsr.w	wait				; FA300A
	btst	#1,intflg.w			; FA300E  cleared by the DCD handler?
	beq.s	dtr2				; FA3014
	bset	#1,erflg1.w			; FA3016  SA DCD-DTR not connected
dtr2:
	moveq	#1,d0				; FA301C
	bsr.w	disint				; FA301E
	bset	#2,intflg.w			; FA3022  intflg bit 2: CTS
	moveq	#2,d0				; FA3028  MFP channel 2: RS232 CTS
	bsr.w	enabint				; FA302A
	bclr	#3,(a0)				; FA302E  RTS low
	bsr.w	wait				; FA3032
	btst	#2,intflg.w			; FA3036  cleared by the CTS handler?
	beq.s	ctsfin				; FA303C
	bset	#2,erflg1.w			; FA303E  SB RTS-CTS not connected
ctsfin:
	moveq	#2,d0				; FA3044
	bsr.w	disint				; FA3046

; Polled transfer at 9600 bps of 'No loopback connector' (shown on a
; terminal if one is attached).  d7 = 1000 polls per wait: one 11-bit
; character at 9600 bps (1.15 ms) must arrive within 1000 RSR polls.
	moveq	#2,d0				; FA304A  timer D 2 = 9600 bps
	bsr.w	setbps				; FA304C  setbps
	move.w	#$3e8,d7			; FA3050  1000 polls
	lea.l	loopm.l,a5			; FA3054
	bsr.w	xmtrcv				; FA305A
	tst.b	erflg0.w			; FA305E
	bne.w	rserror				; FA3062

; UCR $9C: /16 clock, 8 data bits, 2 stop bits, parity on, odd.
; Timer D 64, 32 .. 1 = 300 .. 19200 bps, timeout 32000 polls per
; character (a 12-bit character at 300 bps takes 40 ms).
	move.b	#$9c,$28(a0)			; FA3066  UCR: odd parity on
	lea.l	rsmsgs.l,a5			; FA306C  $55,$AA,$00,$FF,$E5,$D1
	move.l	#$7d00,d7			; FA3072  32000 polls
	move.b	#$40,index1.w			; FA3078  timer D 64 = 300 bps
rsrept:
	move.b	index1.w,d0			; FA307E
	bsr.w	setbps				; FA3082  setbps
	bsr.w	xmtrcv				; FA3086
	tst.b	erflg0.w			; FA308A
	beq.s	rpt1				; FA308E
	move.b	index1.w,d0			; FA3090
	bsr.w	dsprate				; FA3094  print the failing rate
	bra.w	rserror				; FA3098
rpt1:
	move.b	index1.w,d1			; FA309C
	lsr.b	#1,d1				; FA30A0  next rate (double speed)
	move.b	d1,index1.w			; FA30A2
	tst.b	index1.w			; FA30A6
	bne.s	rsrept				; FA30AA

; Interrupt test: enable MFP channels 9-12 (tx error, tx empty, rx
; error, rx full), 9600 bps (UCR $98 again: no parity).  The handlers
; in excep send xmtbyt+1 on each tx-empty and store each received byte
; in rcvbyt.  Wait for rcvbyt = $FF: 54000 polls of rcvbyt for 256
; characters (about 293 ms at 9600 bps 8N2).
	moveq	#9,d0				; FA30AC  MFP channels 9..12
rsint1:
	bsr.w	enabint				; FA30AE
	addq.w	#1,d0				; FA30B2
	cmpi.b	#$d,d0				; FA30B4
	bne.s	rsint1				; FA30B8
	moveq	#2,d0				; FA30BA  9600 bps
	bsr.w	setbps				; FA30BC
	clr.b	xmtbyt.w			; FA30C0  xmtbyt = 0
	clr.b	rcvbyt.w			; FA30C4  rcvbyt = 0
	clr.b	rsistat.w			; FA30C8  rsistat = 0
	move.w	#$d2f0,d3			; FA30CC  54000 polls
	move.b	xmtbyt.w,$2e(a0)		; FA30D0  send first byte (UDR)
rcvint:
	cmpi.b	#$ff,rcvbyt.w			; FA30D6  all 256 bytes received?
	beq.s	ridone				; FA30DC
	subi.w	#1,d3				; FA30DE
	bne.s	rcvint				; FA30E2
	bset	#5,erflg0.w			; FA30E4  S5 RS232 IRQ
	moveq	#10,d0				; FA30EA  tx empty interrupt off
	bsr.w	disint				; FA30EC
	moveq	#12,d0				; FA30F0  rx full interrupt off
	bsr.w	disint				; FA30F2
	bra.w	rserror				; FA30F6
ridone:
	bsr.w	wait				; FA30FA
	btst	#6,rsostat.w			; FA30FE  rsostat: TSR underrun seen?
	bne.s	ur1				; FA3104
	bset	#6,erflg1.w			; FA3106  no underrun (Fail, no message)
ur1:
	moveq	#9,d0				; FA310C
	bsr.w	disint				; FA310E  tx error interrupt off
	moveq	#10,d0				; FA3112
	bsr.w	disint				; FA3114
	moveq	#12,d0				; FA3118
	bsr.w	disint				; FA311A

; Receiver overrun test with only channel 11 (rx error) enabled:
; send $55, wait for RSR buffer full, send $AA, wait, read UDR; the
; rx-error handler copies RSR to rsistat, which must show overrun.
ovr1:
	tst.b	$2c(a0)				; FA311E  TSR bit 7: buffer empty?
	bpl.s	ovr1				; FA3122
	move.b	#$55,$2e(a0)			; FA3124  send $55
ovr2:
	btst	#7,$2a(a0)			; FA312A  RSR bit 7: buffer full?
	beq.s	ovr2				; FA3130
	move.b	#$aa,$2e(a0)			; FA3132  send $AA without reading $55
	bsr.w	wait				; FA3138
	tst.b	$2e(a0)				; FA313C  read UDR
	bsr.w	wait				; FA3140
	btst	#6,rsistat.w			; FA3144  rsistat: overrun reported?
	bne.s	ovr3				; FA314A
	bset	#7,erflg1.w			; FA314C  no overrun interrupt (no message)
ovr3:
	moveq	#11,d0				; FA3152
	bsr.w	disint				; FA3154  rx error interrupt off
	tst.b	$2e(a0)				; FA3158  drain UDR
	tst.b	$2a(a0)				; FA315C  and RSR
	move.b	erflg0.w,d0			; FA3160
	or.b	erflg1.w,d0			; FA3164
	bne.s	rserror				; FA3168
	tst.b	erflg0.w			; FA316A
	beq.s	rspass				; FA316E

; rserror: print the message for each set bit of erflg1:erflg0
; (bits 0-12, table rsermsg), restore the normal rate (rsinit), red.
rserror:
	moveq	#0,d1				; FA3170
	moveq	#0,d0				; FA3172
	move.b	erflg1.w,d2			; FA3174
	lsl.w	#8,d2				; FA3178
	move.b	erflg0.w,d2			; FA317A
	lea.l	rsermsg.l,a0			; FA317E  message table
rse2:
	btst	d0,d2				; FA3184
	beq.s	rse1				; FA3186
	movea.l	(a0,d1.w),a5			; FA3188
	bsr.w	dspmsg				; FA318C
rse1:
	addq.w	#4,d1				; FA3190
	addq.w	#1,d0				; FA3192
	cmp.w	#$d,d0				; FA3194  13 error bits
	bne.s	rse2				; FA3198
	bsr.w	rsinit				; FA319A  rsinit: restore rate
	movea.l	#falmsg,a5			; FA319E
	move.w	#$500,palette.w			; FA31A4  red background
	bra.s	rsret				; FA31AA
rspass:
	movea.l	#pasmsg,a5			; FA31AC
rsret:
	bsr.w	dsppf				; FA31B2  dsppf
	move.b	(sp)+,consol.w			; FA31B6  restore consol
	move.w	rsrate.w,d0			; FA31BA  rsrate
	bsr.w	setbps				; FA31BE  setbps
	rts					; FA31C2

; xmtrcv: send string a5 (0-terminated) and check the echo
; in : a5 = string, d7 = poll count for each wait, a0 = MFP
; out: erflg0 bits 0-4, erflg1 bit 3
; For each byte: wait TSR bit 7 (buffer empty; timeout -> erflg1 bit 3,
; give up), write UDR, poll RSR bit 7 (buffer full; timeout -> erflg0
; bit 4 and go on with the next byte), check RSR errors, compare UDR.
xmtrcv:
	lea.l	mfp.w,a0			; FA31C4
	move.b	$2a(a0),d0			; FA31C8  RSR: clear status
	move.b	$2e(a0),d0			; FA31CC  UDR: flush
	clr.l	d0				; FA31D0
xmtt:
	move.l	d7,d3				; FA31D2
xmt1:
	tst.b	$2c(a0)				; FA31D4  TSR bit 7: buffer empty?
	bmi.w	xmt2				; FA31D8
	subi.w	#1,d3				; FA31DC
	bne.s	xmt1				; FA31E0
	bset	#3,erflg1.w			; FA31E2  S6 transmit timeout
	bra.s	xmtdon				; FA31E8
xmt2:
	move.b	(a5,d0.w),d1			; FA31EA
	addq.w	#1,d0				; FA31EE
	cmpi.b	#0,d1				; FA31F0
	beq.s	xmtdon				; FA31F4
	move.b	d1,$2e(a0)			; FA31F6  write UDR
	move.w	d7,d3				; FA31FA
xmt3:
	subi.w	#1,d3				; FA31FC
	bne.s	xmt4				; FA3200
	bset	#4,erflg0.w			; FA3202  S0 not received; send next
	bra.s	xmtt				; FA3208
xmt4:
	move.b	$2a(a0),d6			; FA320A  RSR bit 7: buffer full?
	bpl.s	xmt3				; FA320E
	bsr.w	rstatus				; FA3210
	move.b	$2e(a0),d2			; FA3214  read UDR
	cmp.b	d2,d1				; FA3218
	beq.s	xmt5				; FA321A
	bset	#3,erflg0.w			; FA321C  S1 data mismatch
xmt5:
	bra.s	xmtt				; FA3222
xmtdon:
	rts					; FA3224

; rstatus: RSR bit 4 framing -> erflg0 bit 2, bit 5 parity ->
; bit 1, bit 6 overrun -> bit 0
rstatus:
	btst	#4,d6				; FA3226  framing error?
	beq.s	rstat1				; FA322A
	bset	#2,erflg0.w			; FA322C
rstat1:
	btst	#5,d6				; FA3232  parity error?
	beq.s	rstat2				; FA3236
	bset	#1,erflg0.w			; FA3238
rstat2:
	btst	#6,d6				; FA323E  overrun?
	beq.w	rstat3				; FA3242
	bset	#0,erflg0.w			; FA3246
rstat3:
	rts					; FA324C

; dsprate: print the rate name for timer-D value d0 (1..64)
dsprate:
	andi.b	#$7f,d0				; FA324E
	lea.l	ratetb1.l,a0			; FA3252
	clr.l	d1				; FA3258
drate1:
	cmp.b	(a0,d1.w),d0			; FA325A
	beq.w	drate2				; FA325E
	addq.w	#1,d1				; FA3262
	cmp.w	#7,d1				; FA3264
	bne.s	drate1				; FA3268
	rts					; FA326A
drate2:
	lea.l	ratemsg.l,a0			; FA326C
	lsl.w	#2,d1				; FA3272
	movea.l	(a0,d1.w),a5			; FA3274
	bsr.w	dspmsg				; FA3278
	rts					; FA327C

	.data			; $FAC6FE-$FAC99E

; bpstbl: timer-D values 1,2,4,..64 (19200..300 bps), the Falcon
; SERIAL.S bpstbl.  Not referenced; belongs to the serial module.
bpstbl:
	dc.b	1,2,4,8,$10,' @',0		; FAC6FE
rsermsg:
	dc.l	e_over				; FAC706
	dc.l	e_parity
	dc.l	e_frame
	dc.l	e_match
	dc.l	e_rcv_to
	dc.l	e_int_to
	dc.l	e_te_int
	dc.l	e_re_int
	dc.l	e_ri
	dc.l	e_dcd
	dc.l	e_rts
	dc.l	e_xmt_to
	dc.l	e_shrt
ratetb1:
	dc.b	1,2,4,8,$10,' @',0		; FAC73A
ratemsg:
	dc.l	bps192				; FAC742
	dc.l	bps96
	dc.l	bps48
	dc.l	bps24
	dc.l	bps12
	dc.l	bps6
	dc.l	bps3
bps192:
	dc.b	'19.2k bps',0			; FAC75E
bps96:
	dc.b	'9600 bps ',0			; FAC768
bps48:
	dc.b	'4800 bps ',0			; FAC772
bps24:
	dc.b	'2400 bps ',0			; FAC77C
bps12:
	dc.b	'1200 bps ',0			; FAC786
bps6:
	dc.b	'600 bps  ',0			; FAC790
bps3:
	dc.b	'300 bps  ',0			; FAC79A
loopm:
	dc.b	'No loopback connector',$d,$a,0	; FAC7A4
rsmsgs:
	dc.b	'U',$aa,0,$ff,$e5,$d1,0		; FAC7BC
rs232m:
	dc.b	'Testing RS232 loopback',$d,$a,0 ; FAC7C3
rsbutn:
	dc.b	'Hold down button (or remove loopback), and press key.',$d,$a,'Press ESC to skip this test.',$d,$a,0 ; FAC7DC
e_rcv_to:
	dc.b	'S0 RS232 not received',$d,$a,0	; FAC832
e_match:
	dc.b	'S1 RS232 data mismatch',$d,$a,0 ; FAC84A
e_frame:
	dc.b	'S2 RS232 framing',$d,$a,0	; FAC863
e_parity:
	dc.b	'S3 RS232 parity',$d,$a,0	; FAC876
e_over:
	dc.b	'S4 RS232 data overrun',$d,$a,0	; FAC888
e_int_to:
	dc.b	'S5 RS232 IRQ',$d,$a,0		; FAC8A0
e_xmt_to:
	dc.b	'S6 RS232 transmit error (68901)',$d,$a,0 ; FAC8AF
e_te_int:
	dc.b	'S7 RS232 Transmit error interrupt',$d,$a,0 ; FAC8D1
e_re_int:
	dc.b	'S8 RS232 Receive error interrupt',$d,$a,0 ; FAC8F5
e_ri:
	dc.b	'S9 RS232 RI-DTR not connected',$d,$a,0 ; FAC918
e_dcd:
	dc.b	'SA RS232 DCD-DTR not connected',$d,$a,0 ; FAC938
e_rts:
	dc.b	'SB RS232 RTS-CTS not connected',$d,$a,0 ; FAC959
e_shrt:
	dc.b	'SC RS232 input shorted to output',$d,$a,0,0 ; FAC97A

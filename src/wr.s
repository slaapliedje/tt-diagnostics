;----------------------------------------------------------------------------
; wr.s : E: examine/modify memory utility
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; E key at the menu prompt (immediate, no RETURN): Write/Read Memory
; Utility.  Prompt ">", one command line (up to 32 chars, RETURN):
;   W addr[,addr2]=data   write; 1-2 hex digits = byte, 3-4 = word,
;                         fills addr..addr2 (default addr2 = addr+1)
;   R addr[ addr2]        read and dump bytes, 16 per line, the address
;                         printed at every 256-byte boundary
;   RW addr               read one word
;   ?                     help, ESC = back to the menu
; Any delimiter (space, comma) separates addresses.  Addresses are up to
; 8 hex digits (help says 1-6) and are used as full 32-bit addresses.
; A key during a long R/W stops it (ESC = prompt, other = continue).
; While active, wrflg ($288) = $FF: a bus or address error (excep2/3)
; prints "EB Bus Error"/"EA Address Error" with access address and PC and
; comes back to the prompt instead of rerunning the cycle.  The header
; warns that byte access to a word-only register bus-errors.

	.include	"hdr.s"

	.globl	comlin,wrmem
	.extern	ascii_out,bckspc,clearsc,conin,constat,crlf
	.extern	dspadd,dspbyt,dspmsg,dspspc,dspwrd,fullbuf
	.extern	kbempty,rsstat

	.text			; $FA1622-$FA18BA

; wrmem: E - examine/modify memory (Falcon wrmem).  Returns to the menu
; on ESC.  Header text printed with dspmsg (Falcon uses dspinv).
wrmem:
	bsr.w	clearsc				; FA1622  clear screen
	lea.l	cmdhdr.l,a5			; FA1626
	bsr.w	dspmsg				; FA162C

; comlin: prompt and command loop; also the resume address used by
; the bus/address error handler while wrflg is set.
comlin:
	lea.l	prompt.l,a5			; FA1630
	bsr.w	dspmsg				; FA1636
	bsr.w	getcmd				; FA163A  read a command line
	lea.l	keybuf.w,a2			; FA163E
	move.b	#$ff,wrflg.w			; FA1642  wrflg: bus/address errors return here
comln1:
	cmpa.l	a2,a4				; FA1648
	beq.s	badcmd0				; FA164A
	move.b	(a2)+,d0			; FA164C
	cmpi.b	#$1b,d0				; FA164E  ESC
	beq.s	comx				; FA1652
	cmpi.b	#$3f,d0				; FA1654  '?'
	beq.w	comhelp				; FA1658
	cmpi.b	#$57,d0				; FA165C  'W'
	beq.s	wrtlin				; FA1660
	cmpi.b	#$52,d0				; FA1662  'R'
	beq.w	rdlin				; FA1666
	bne.s	comln1				; FA166A
badcmd0:
	lea.l	badcom0.l,a5			; FA166C
badcmd:
	bsr.w	crlf				; FA1672
	bsr.w	dspmsg				; FA1676
	bra.s	comlin				; FA167A
badcmd1:
	lea.l	badcom1.l,a5			; FA167C
	bra.s	badcmd				; FA1682
badcmd2:
	lea.l	badcom2.l,a5			; FA1684
	bra.s	badcmd				; FA168A
badcmd3:
	lea.l	badcom3.l,a5			; FA168C
	bra.s	badcmd				; FA1692
comx:
	clr.b	wrflg.w				; FA1694  wrflg = 0
	rts					; FA1698

; wrtlin: W addr[,addr2]=data.  Writes byte or word (by digit count)
; to every location addr..addr2 inclusive.  A word write to an odd
; address gives an address error (back to the prompt).  A key stops it.
wrtlin:
	bsr.w	getadd				; FA169A
	bne.s	badcmd1				; FA169E
	move.l	a0,addr1.w			; FA16A0  addr1
	move.l	a0,addr2.w			; FA16A4  addr2 = addr1 + 1 by default
	addi.l	#1,addr2.w			; FA16A8
	cmpi.b	#$3d,d0				; FA16B0  '=': data follows
	beq.s	wrtln1				; FA16B4
	bsr.w	getadd				; FA16B6
	bne.s	badcmd1				; FA16BA
	move.l	a0,addr2.w			; FA16BC
	cmpi.b	#$3d,d0				; FA16C0  '=' must follow the end address
	bne.s	badcmd2				; FA16C4
wrtln1:
	bsr.w	getnum				; FA16C6
	bne.s	badcmd3				; FA16CA
	movea.l	addr1.w,a4			; FA16CC
wrtl1:
	cmpi.b	#2,d3				; FA16D0  more than 2 digits: word
	bgt.s	wrtl2				; FA16D4
	move.b	d1,(a4)+			; FA16D6  byte write
	bra.s	wrtl3				; FA16D8
wrtl2:
	move.w	d1,(a4)+			; FA16DA  word write (odd address -> address error)
wrtl3:
	bsr.w	constat				; FA16DC  key in the keyboard buffer?
	tst.w	d0				; FA16E0
	bne.w	comlin				; FA16E2
	bsr.w	rsstat				; FA16E6  byte at the RS232 port?
	tst.w	d0				; FA16EA
	bne.w	comlin				; FA16EC
	cmpa.l	addr2.w,a4			; FA16F0
	ble.s	wrtl1				; FA16F4
	bra.w	comlin				; FA16F6

; rdlin: R addr[ addr2] (bytes) or RW addr (one word).  Prints 16
; items per line; a key pauses (ESC = prompt).
rdlin:
	move.b	(a2)+,d3			; FA16FA
	cmpi.b	#$57,d3				; FA16FC  'RW': word read
	beq.s	rdln1				; FA1700
	move.b	-(a2),d3			; FA1702
rdln1:
	bsr.w	getadd				; FA1704
	bne.w	badcmd1				; FA1708
	move.l	a0,addr1.w			; FA170C
	move.l	a0,addr2.w			; FA1710
	cmpi.b	#$57,d3				; FA1714
	bne.s	rdlinb				; FA1718
	addi.l	#1,addr2.w			; FA171A
	bra.s	rdlin0				; FA1722
rdlinb:
	tst.b	(a2)				; FA1724  more in the buffer: end address
	beq.s	rdlin0				; FA1726
	bsr.w	getadd				; FA1728
	bne.w	badcmd1				; FA172C
	move.l	a0,addr2.w			; FA1730
rdlin0:
	movea.l	addr1.w,a4			; FA1734
rdlin1:
	moveq	#15,d0				; FA1738  16 per line
	bsr.w	crlf				; FA173A
rd16:
	move.l	a4,d1				; FA173E
	tst.b	d1				; FA1740  256-byte boundary: print the address
	bne.s	rd16a				; FA1742
	bsr.w	crlf				; FA1744
	movea.l	a4,a0				; FA1748
	bsr.w	dspadd				; FA174A
	bsr.w	crlf				; FA174E
rd16a:
	cmpi.b	#$57,d3				; FA1752
	bne.s	rd16b				; FA1756
	move.w	(a4)+,d1			; FA1758  word read
	bsr.w	dspwrd				; FA175A
	bra.s	rd16c				; FA175E
rd16b:
	move.b	(a4)+,d1			; FA1760  byte read
	bsr.w	dspbyt				; FA1762
rd16c:
	bsr.w	dspspc				; FA1766
	cmpa.l	addr2.w,a4			; FA176A  past addr2?
	bgt.s	rdlin2				; FA176E
	dbra	d0,rd16				; FA1770
	bsr.w	constat				; FA1774  key in the keyboard buffer?
	tst.w	d0				; FA1778
	bne.s	rdkey				; FA177A
	bsr.w	rsstat				; FA177C  byte at the RS232 port?
	tst.w	d0				; FA1780
	bne.s	rdkey				; FA1782
	bra.s	rdlin1				; FA1784
rdlin2:
	bsr.w	crlf				; FA1786
	bra.w	comlin				; FA178A
rdkey:
	movea.l	a4,a0				; FA178E
	suba.l	#1,a0				; FA1790
	bsr.w	dspadd				; FA1796  show the last address read
	bsr.w	conin				; FA179A
	cmpi.b	#$1b,d0				; FA179E  ESC: back to the prompt
	beq.w	comlin				; FA17A2
	bsr.w	conin				; FA17A6  any other key: wait, then continue
	bra.s	rdlin1				; FA17AA
comhelp:
	bsr.w	clearsc				; FA17AC
	lea.l	chelpm.l,a5			; FA17B0
	bsr.w	dspmsg				; FA17B6
	bra.w	comlin				; FA17BA

; getcmd: read a line into keybuf ($23D) (Falcon getcmd).
; ESC returns at once; BS deletes; after RETURN from the keyboard it
; waits for the RETURN/ENTER break code.  out: a4 = end of input.
getcmd:
	lea.l	keybuf.w,a4			; FA17BE
	moveq	#63,d0				; FA17C2  clear keybuf, tstbuf, numbuf
getcd0:
	clr.b	(a4)+				; FA17C4
	dbra	d0,getcd0			; FA17C6
	lea.l	keybuf.w,a4			; FA17CA
	bsr.w	kbempty				; FA17CE  kbempty
getcm0:
	bsr.w	conin				; FA17D2
	cmpi.b	#$1b,d0				; FA17D6  ESC
	bne.s	getcm1				; FA17DA
	move.b	d0,(a4)+			; FA17DC
	rts					; FA17DE
getcm1:
	cmpi.b	#8,d0				; FA17E0  backspace
	bne.s	getcm2				; FA17E4
	cmpa.l	#$23d,a4			; FA17E6
	beq.s	getcm0				; FA17EC
	bsr.w	bckspc				; FA17EE  erase character on screen
	clr.b	-(a4)				; FA17F2
	bra.s	getcm0				; FA17F4
getcm2:
	cmpi.b	#$d,d0				; FA17F6  RETURN
	beq.s	getcm6				; FA17FA
	move.b	d0,(a4)+			; FA17FC
	move.b	d0,d1				; FA17FE
	bsr.w	ascii_out			; FA1800  echo
	cmpa.l	#$25c,a4			; FA1804  keybuf + 31
	ble.s	getcm0				; FA180A
	lea.l	fullbuf.l,a5			; FA180C
	bsr.w	dspmsg				; FA1812
getcm4:
	moveq	#0,d0				; FA1816
	rts					; FA1818
getcm6:
	cmpa.l	#$23d,a4			; FA181A
	beq.s	getcm4				; FA1820
	tst.b	d1				; FA1822  from RS232: no break code to wait for
	beq.s	getcm7				; FA1824
	cmpi.b	#$9c,brkcod.w			; FA1826  RETURN break code
	beq.s	getcm7				; FA182C
	cmpi.b	#$f2,brkcod.w			; FA182E  ENTER break code
	bne.s	getcm6				; FA1834
getcm7:
	rts					; FA1836

; getadd: parse a hex address from (a2)+.  The first character is
; skipped if it is not a hex digit.
; out: a0 = address, d0 = delimiter, d7 = 0 / Z set if ok, -1 if none.
getadd:
	clr.l	d0				; FA1838
	clr.l	d1				; FA183A
	clr.l	d2				; FA183C
	move.b	(a2)+,d0			; FA183E
	bsr.w	hexchr				; FA1840
	beq.s	getad2				; FA1844
getad1:
	move.b	(a2)+,d0			; FA1846
	beq.s	gadd1				; FA1848
	bsr.w	hexchr				; FA184A
	bne.s	gadd1				; FA184E
getad2:
	lsl.l	#4,d1				; FA1850
	or.l	d0,d1				; FA1852
	addq.w	#1,d2				; FA1854
	bra.s	getad1				; FA1856
gadd1:
	tst.l	d2				; FA1858
	beq.s	gadder				; FA185A
	movea.l	d1,a0				; FA185C
	moveq	#0,d7				; FA185E
	rts					; FA1860
gadder:
	moveq	#-1,d7				; FA1862
	rts					; FA1864

; getnum: parse hex data from (a2)+.
; out: d1 = value, d3 = digit count (>2 = word), d7 = 0 ok / -1 none.
getnum:
	clr.l	d3				; FA1866
	clr.l	d1				; FA1868
gtnum1:
	move.b	(a2)+,d0			; FA186A
	bsr.w	hexchr				; FA186C
	bne.s	gtnum2				; FA1870
	lsl.l	#4,d1				; FA1872
	or.b	d0,d1				; FA1874
	addq.w	#1,d3				; FA1876
	bra.s	gtnum1				; FA1878
gtnum2:
	tst.b	d3				; FA187A
	bne.s	gtnum3				; FA187C
	moveq	#-1,d7				; FA187E
	rts					; FA1880
gtnum3:
	moveq	#0,d7				; FA1882
	rts					; FA1884

; hexchr: d0 = ASCII '0'-'9'/'A'-'F' -> nibble, d7 = 0; else d7 = -1.
; The two ANDI.B #$0F are encoded with $FF0F immediates (source wrote
; #$ffffff0f), hence the dc.w lines.
hexchr:
	cmpi.b	#$30,d0				; FA1886
	blt.s	hexch1				; FA188A
	cmpi.b	#$39,d0				; FA188C
	bgt.s	hexch2				; FA1890
	dc.w	$0200,$ff0f			; FA1892  andi.b #$f, d0  [hi byte $ff] andi.b #$0F,d0 (immediate word $FF0F)
	moveq	#0,d7				; FA1896
	rts					; FA1898
hexch2:
	cmpi.b	#$41,d0				; FA189A
	blt.s	hexch1				; FA189E
	cmpi.b	#$46,d0				; FA18A0
	bgt.s	hexch1				; FA18A4
	dc.w	$0200,$ff0f			; FA18A6  andi.b #$f, d0  [hi byte $ff] andi.b #$0F,d0 (immediate word $FF0F)
	addi.b	#1,d0				; FA18AA  'A'-'F' -> 10-15
	ori.b	#8,d0				; FA18AE
	moveq	#0,d7				; FA18B2
	rts					; FA18B4
hexch1:
	moveq	#-1,d7				; FA18B6
	rts					; FA18B8

	.data			; $FABA1E-$FABD56
cmdhdr:
	dc.b	9,'Write/Read Memory Utility',$d,$a,9,'Type ? for help, hit ESC key to exit.',$d,$a,9,'Altering system memory ($8-$400), or system stack ($1ff00-20000)',$d,$a ; FABA1E
	dc.b	9,'may cause a crash or unusual behavior.',$d,$a,9,'Byte access of a word-size register will cause a bus error.',$d,$a,0
prompt:
	dc.b	$d,$a,'>',0			; FABB0D
badcom0:
	dc.b	'Not a valid command: W,R,RW,?,<esc>',$d,$a,0 ; FABB11
badcom1:
	dc.b	'Invalid address given.',$d,$a,0 ; FABB37
badcom2:
	dc.b	'No ',$22,'=',$22,' in write command',$d,$a,0 ; FABB50
badcom3:
	dc.b	'Invalid data in write command',$d,$a,0 ; FABB6A
chelpm:
	dc.b	'Commands are: W-write memory, R-read byte, RW-read word.',$d,$a,'Syntax:',$d,$a,'W (address)<,address>=(data).',$d,$a,'  Second address is optional.',$d,$a ; FABB8A
	dc.b	'R (address)<,address>',$d,$a,'RW (address)',$d,$a,'Address can be 1-6 hexadecimal digits',$d,$a,'Data can be 1-4 hexadecimal digits',$d,$a
	dc.b	$d,$a,'Examples:',$d,$a,'  W 200=3 writes 3 into location 200',$d,$a,'  W7000,7FFF=0 writes 0 into 7000-7FFF',$d,$a,'  W500=377 writes 0377 into 500 (word)',$d
	dc.b	$a,'  RW FF8200  reads a word from FF8200',$d,$a,'  R2000 3000 reads locations 2000 through 3000',$d,$a,0

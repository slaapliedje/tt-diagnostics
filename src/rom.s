;----------------------------------------------------------------------------
; rom.s : O: OS ROM checksum/CRC, version and country
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; O: OS ROM checksum/CRC test.  Falcon equivalent: ROM.S romtst (TT
; version works on 4 byte-wide ROMs u601-u604 instead of 2).
;  1. Print 'Version m.n ' from $E00002 and the country name from
;     $E0001C bits 1-4.  (PAL/NTSC strings exist but are not printed.)
;  2. Size: compare longs at $E00000 and $E40000 (see romtst: the loop
;     count is wrongly the country table offset).  Equal -> 256K TOS
;     (romchk256), else 512K TOS (romchk512).
;  3. Per chip k = 0..3 (u601..u604, byte lane = address mod 4):
;     checksum = 16-bit sum of all its bytes (display only);
;     CRC = CRC-16/XMODEM (poly $1021, init 0, no reflection, no final
;     XOR, table crctab) over all but its last two bytes.
;  4. Stored CRC of chip k = its last two bytes (high, low), i.e. bytes
;     at $E3FFF8+k / $E3FFFC+k (256K) or $E7FFF8+k / $E7FFFC+k (512K).
;     Mismatch -> 'CRC mismatch in u60n <stored CRC>', erflg1 bit 1, Fail.

	.include	"hdr.s"

	.globl	chksum,csmsg,d_dsp,dspvers,romcs,romtst
	.extern	ascii_out,crlf,dspasc,dspmsg,dsppf,dspspc
	.extern	dsptab,dsptst,dspwrd,escp,escq,falmsg
	.extern	pasmsg

	.text			; $FA1EF0-$FA22EC

; romtst: O - OS ROM checksum/CRC test (menu entry)
; out: erflg1 ($4A7) bit 1 set on a CRC mismatch; Pass/Fail displayed
; Falcon ROM.S romtst.  Only reads the OS ROM at $E00000-$E7FFFF (byte
; and long reads); the ROM must not bus-error anywhere in the range
; used (256K: $E00000-$E3FFFF, 512K: $E00000-$E7FFFF).
romtst:
	lea.l	tcsmsg.l,a5			; FA1EF0
	bsr.w	dsptst				; FA1EF6  dsptst: title
	clr.b	erflg0.w			; FA1EFA  clear erflg0
	clr.b	erflg1.w			; FA1EFE  clear erflg1
	bsr.w	dspvers				; FA1F02  version and country; returns d0 = country*4

; Size check: compare $E00000.. with $E40000.. (longs).  BUG: d0 is
; still the country-table offset from dspvers (country*4), so only
; country*4+1 longs are compared (1 long for USA).  Equal -> 256K ROM
; mirrored at $E40000; different -> 512K ROM (TT TOS 3.0x).
	movea.l	#$e00000,a0			; FA1F06  OS ROM base
	movea.l	a0,a1				; FA1F0C
	move.l	#$40000,d5			; FA1F0E  256K
	adda.l	d5,a1				; FA1F14
romcmp:
	cmpm.l	(a0)+,(a1)+			; FA1F16  compare ROM with its 256K mirror
	bne.w	isrom512			; FA1F18
	dbra	d0,romcmp			; FA1F1C  d0 = country*4 (bug: should be a fixed count)
	bsr.s	romchk256			; FA1F20  same: 256K ROM
	bra.w	romend				; FA1F22
isrom512:
	bsr.w	romchk512			; FA1F26  different: 512K ROM
	bra.w	romend				; FA1F2A

; romchk256: checksums and CRCs for a 256K TOS (4 x 64K chips)
; Per chip: checksum over $10000 bytes, CRC over $FFFE bytes, stored CRC
; in the chip's last 2 bytes ($E3FFF8+k = high, $E3FFFC+k = low).
; out: erflg1 = d6 (bit 1 set on any mismatch)
romchk256:
	movea.l	#$e00000,a0			; FA1F2E
	move.l	#$10000,d5			; FA1F34  64K bytes per chip
	bsr.w	chksum				; FA1F3A  checksums -> d1..d4
	movem.l	d1-d4,-(sp)			; FA1F3E
	lea.l	csmsg.l,a5			; FA1F42  column header u601..u604
	bsr.w	dspmsg				; FA1F48
	lea.l	romcs.l,a5			; FA1F4C  'Calculated ROM checksums'
	bsr.w	dspmsg				; FA1F52
	movem.l	(sp)+,d1-d4			; FA1F56
	bsr.w	d_dsp				; FA1F5A  print d1..d4
	lea.l	$e00000.l,a0			; FA1F5E  u601 lane (address mod 4 = 0)
	move.l	#$fffe,d2			; FA1F64  CRC over all but the last 2 bytes
	bsr.w	getcrc				; FA1F6A
	move.w	d0,-(sp)			; FA1F6E
	adda.l	#1,a0				; FA1F70  u602 lane
	bsr.w	getcrc				; FA1F76
	move.w	d0,-(sp)			; FA1F7A
	adda.l	#1,a0				; FA1F7C  u603 lane
	bsr.w	getcrc				; FA1F82
	move.w	d0,-(sp)			; FA1F86
	adda.l	#1,a0				; FA1F88  u604 lane
	bsr.w	getcrc				; FA1F8E
	move.w	d0,-(sp)			; FA1F92
	lea.l	romcrc.l,a5			; FA1F94  'Calculated ROM CRCs'
	bsr.w	dspmsg				; FA1F9A
	move.w	(sp)+,d4			; FA1F9E
	move.w	(sp)+,d3			; FA1FA0
	move.w	(sp)+,d2			; FA1FA2
	move.w	(sp)+,d1			; FA1FA4
	bsr.w	d_dsp				; FA1FA6
	movem.w	d1-d4,-(sp)			; FA1FAA  keep calculated CRCs on the stack

; Stored CRCs: d1..d4 = (byte $E3FFF8+k << 8) | byte $E3FFFC+k for
; chips k = 0..3.  Compared with the calculated CRCs saved on the stack;
; on a mismatch the STORED value is printed (reverse video).
	lea.l	$e00000.l,a0			; FA1FAE
	adda.l	#$3fff8,a0			; FA1FB4  last 8 bytes of the 256K ROM
	move.b	(a0),d1				; FA1FBA  u601 stored CRC high
	lsl.w	#8,d1				; FA1FBC
	move.b	4(a0),d1			; FA1FBE  u601 stored CRC low
	move.b	1(a0),d2			; FA1FC2  u602 high
	lsl.w	#8,d2				; FA1FC6
	move.b	5(a0),d2			; FA1FC8  u602 low
	move.b	2(a0),d3			; FA1FCC  u603 high
	lsl.w	#8,d3				; FA1FD0
	move.b	6(a0),d3			; FA1FD2  u603 low
	move.b	3(a0),d4			; FA1FD6  u604 high
	lsl.w	#8,d4				; FA1FDA
	move.b	7(a0),d4			; FA1FDC  u604 low
	bsr.w	escp				; FA1FE0  escp: reverse video for errors
	clr.l	d6				; FA1FE4
	cmp.w	(sp),d1				; FA1FE6  u601 CRC ok?
	beq.s	trom1				; FA1FE8
	bset	#1,d6				; FA1FEA  flag CRC error
	lea.l	crcerr.l,a5			; FA1FEE
	bsr.w	dspmsg				; FA1FF4
	lea.l	crcer1.l,a5			; FA1FF8
	bsr.w	dspmsg				; FA1FFE
	bsr.w	dspwrd				; FA2002  dspwrd: stored CRC
	bsr.w	crlf				; FA2006
trom1:
	cmp.w	2(sp),d2			; FA200A  u602 CRC ok?
	beq.s	trom2				; FA200E
	bset	#1,d6				; FA2010
	lea.l	crcerr.l,a5			; FA2014
	bsr.w	dspmsg				; FA201A
	lea.l	crcer2.l,a5			; FA201E
	bsr.w	dspmsg				; FA2024
	move.w	d2,d1				; FA2028
	bsr.w	dspwrd				; FA202A
	bsr.w	crlf				; FA202E
trom2:
	cmp.w	4(sp),d3			; FA2032  u603 CRC ok?
	beq.s	trom3				; FA2036
	bset	#1,d6				; FA2038
	lea.l	crcerr.l,a5			; FA203C
	bsr.w	dspmsg				; FA2042
	lea.l	crcer3.l,a5			; FA2046
	bsr.w	dspmsg				; FA204C
	move.w	d3,d1				; FA2050
	bsr.w	dspwrd				; FA2052
	bsr.w	crlf				; FA2056
trom3:
	cmp.w	6(sp),d4			; FA205A  u604 CRC ok?
	beq.s	trom4				; FA205E
	bset	#1,d6				; FA2060
	lea.l	crcerr.l,a5			; FA2064
	bsr.w	dspmsg				; FA206A
	lea.l	crcer4.l,a5			; FA206E
	bsr.w	dspmsg				; FA2074
	move.w	d4,d1				; FA2078
	bsr.w	dspwrd				; FA207A
	bsr.w	crlf				; FA207E
trom4:
	bsr.w	escq				; FA2082  escq: reverse video off
	movem.w	(sp)+,d1-d4			; FA2086
	move.b	d6,erflg1.w			; FA208A  erflg1
	rts					; FA208E

; romchk512: checksums and CRCs for a 512K TOS (4 x 128K chips)
; As romchk256 with $20000 bytes per chip, CRC over $1FFFE bytes, stored
; CRC at $E7FFF8+k (high) / $E7FFFC+k (low).
romchk512:
	movea.l	#$e00000,a0			; FA2090
	move.l	#$20000,d5			; FA2096  128K bytes per chip
	bsr.w	chksum				; FA209C
	movem.l	d1-d4,-(sp)			; FA20A0
	lea.l	csmsg.l,a5			; FA20A4
	bsr.w	dspmsg				; FA20AA
	lea.l	romcs.l,a5			; FA20AE
	bsr.w	dspmsg				; FA20B4
	movem.l	(sp)+,d1-d4			; FA20B8
	bsr.w	d_dsp				; FA20BC
	lea.l	$e00000.l,a0			; FA20C0
	move.l	#$1fffe,d2			; FA20C6  CRC over all but the last 2 bytes
	bsr.w	getcrc				; FA20CC
	move.w	d0,-(sp)			; FA20D0
	adda.l	#1,a0				; FA20D2
	bsr.w	getcrc				; FA20D8
	move.w	d0,-(sp)			; FA20DC
	adda.l	#1,a0				; FA20DE
	bsr.w	getcrc				; FA20E4
	move.w	d0,-(sp)			; FA20E8
	adda.l	#1,a0				; FA20EA
	bsr.w	getcrc				; FA20F0
	move.w	d0,-(sp)			; FA20F4
	lea.l	romcrc.l,a5			; FA20F6
	bsr.w	dspmsg				; FA20FC
	move.w	(sp)+,d4			; FA2100
	move.w	(sp)+,d3			; FA2102
	move.w	(sp)+,d2			; FA2104
	move.w	(sp)+,d1			; FA2106
	bsr.w	d_dsp				; FA2108
	movem.w	d1-d4,-(sp)			; FA210C
	lea.l	$e00000.l,a0			; FA2110
	adda.l	#$7fff8,a0			; FA2116  last 8 bytes of the 512K ROM
	move.b	(a0),d1				; FA211C
	lsl.w	#8,d1				; FA211E
	move.b	4(a0),d1			; FA2120
	move.b	1(a0),d2			; FA2124
	lsl.w	#8,d2				; FA2128
	move.b	5(a0),d2			; FA212A
	move.b	2(a0),d3			; FA212E
	lsl.w	#8,d3				; FA2132
	move.b	6(a0),d3			; FA2134
	move.b	3(a0),d4			; FA2138
	lsl.w	#8,d4				; FA213C
	move.b	7(a0),d4			; FA213E
	bsr.w	escp				; FA2142
	clr.l	d6				; FA2146
	cmp.w	(sp),d1				; FA2148  u601 CRC ok?
	beq.s	trom5				; FA214A
	bset	#1,d6				; FA214C
	lea.l	crcerr.l,a5			; FA2150
	bsr.w	dspmsg				; FA2156
	lea.l	crcer1.l,a5			; FA215A
	bsr.w	dspmsg				; FA2160
	bsr.w	dspwrd				; FA2164
	bsr.w	crlf				; FA2168
trom5:
	cmp.w	2(sp),d2			; FA216C  u602 CRC ok?
	beq.s	trom6				; FA2170
	bset	#1,d6				; FA2172
	lea.l	crcerr.l,a5			; FA2176
	bsr.w	dspmsg				; FA217C
	lea.l	crcer2.l,a5			; FA2180
	bsr.w	dspmsg				; FA2186
	move.w	d2,d1				; FA218A
	bsr.w	dspwrd				; FA218C
	bsr.w	crlf				; FA2190
trom6:
	cmp.w	4(sp),d3			; FA2194  u603 CRC ok?
	beq.s	trom7				; FA2198
	bset	#1,d6				; FA219A
	lea.l	crcerr.l,a5			; FA219E
	bsr.w	dspmsg				; FA21A4
	lea.l	crcer3.l,a5			; FA21A8
	bsr.w	dspmsg				; FA21AE
	move.w	d3,d1				; FA21B2
	bsr.w	dspwrd				; FA21B4
	bsr.w	crlf				; FA21B8
trom7:
	cmp.w	6(sp),d4			; FA21BC  u604 CRC ok?
	beq.s	trom8				; FA21C0
	bset	#1,d6				; FA21C2
	lea.l	crcerr.l,a5			; FA21C6
	bsr.w	dspmsg				; FA21CC
	lea.l	crcer4.l,a5			; FA21D0
	bsr.w	dspmsg				; FA21D6
	move.w	d4,d1				; FA21DA
	bsr.w	dspwrd				; FA21DC
	bsr.w	crlf				; FA21E0
trom8:
	bsr.w	escq				; FA21E4
	movem.w	(sp)+,d1-d4			; FA21E8
	move.b	d6,erflg1.w			; FA21EC  erflg1
	rts					; FA21F0

; romend: Pass unless erflg1 is non-zero; Fail sets a red screen.
romend:
	tst.b	erflg1.w			; FA21F2  any CRC error?
	bne.s	romfal				; FA21F6
	lea.l	pasmsg.l,a5			; FA21F8
	bra.s	rend				; FA21FE
romfal:
	lea.l	falmsg.l,a5			; FA2200
	move.w	#$500,palette.w			; FA2206  red background
rend:
	bsr.w	dsppf				; FA220C  dsppf: Pass/Fail
	rts					; FA2210

; dspvers: print 'Version m.n ' and the country name
; Version: low nibbles of the two bytes of $E00002 ($0306 -> '3.6'; the
; middle digit is dropped).  Country: $E0001C & $1E (bits 1-4 = country
; code), *2 = offset into langtb.  out: d0 = that offset (used by romtst).
dspvers:
	lea.l	vermsg.l,a5			; FA2212
	bsr.w	dspmsg				; FA2218
	move.w	$e00002.l,d1			; FA221C  TOS version word, major in high byte
	lsr.w	#8,d1				; FA2222
	bsr.w	dspasc				; FA2224  print low nibble as hex digit
	move.w	#$2e,d1				; FA2228
	bsr.w	ascii_out			; FA222C  ascii_out '.'
	move.w	$e00002.l,d1			; FA2230
	bsr.w	dspasc				; FA2236  print low nibble of minor
	bsr.w	dspspc				; FA223A
	bsr.w	dspspc				; FA223E
	clr.l	d0				; FA2242
	move.w	$e0001c.l,d0			; FA2244  OS configuration word
	andi.w	#$1e,d0				; FA224A  bits 1-4: country code * 2
	lsl.w	#1,d0				; FA224E  long-word table offset
	lea.l	langtb.l,a0			; FA2250
	movea.l	(a0,d0.w),a5			; FA2256
	bsr.w	dspmsg				; FA225A
	rts					; FA225E

; d_dsp: print d1,d2,d3,d4 as hex words separated by tabs, CR/LF
d_dsp:
	movem.w	d1-d4,-(sp)			; FA2260
	bsr.w	dspwrd				; FA2264
	bsr.w	dsptab				; FA2268  tab
	move.w	d2,d1				; FA226C
	bsr.w	dspwrd				; FA226E
	bsr.w	dsptab				; FA2272
	move.w	d3,d1				; FA2276
	bsr.w	dspwrd				; FA2278
	bsr.w	dsptab				; FA227C
	move.w	d4,d1				; FA2280
	bsr.w	dspwrd				; FA2282
	bsr.w	crlf				; FA2286  crlf
	movem.w	(sp)+,d1-d4			; FA228A
	rts					; FA228E

; Unreachable 'rts' ($4E75) between d_dsp and chksum, decoded as
; data ('Nu').
	dc.b	'Nu'				; FA2290

; chksum: byte checksums of the four ROM chips
; in : a0 = ROM start, d5 = bytes per chip
; out: d1..d4 = 16-bit sums of bytes at a0+4n+0 .. a0+4n+3
chksum:
	clr.l	d0				; FA2292
	move.l	d0,d1				; FA2294
	move.l	d1,d2				; FA2296
	move.l	d2,d3				; FA2298
	move.l	d3,d4				; FA229A
chksm1:
	move.b	(a0)+,d0			; FA229C  lane 0 (u601)
	add.w	d0,d1				; FA229E
	move.b	(a0)+,d0			; FA22A0  lane 1 (u602)
	add.w	d0,d2				; FA22A2
	move.b	(a0)+,d0			; FA22A4  lane 2 (u603)
	add.w	d0,d3				; FA22A6
	move.b	(a0)+,d0			; FA22A8  lane 3 (u604)
	add.w	d0,d4				; FA22AA
	subi.l	#1,d5				; FA22AC
	bne.s	chksm1				; FA22B2
	rts					; FA22B4

; getcrc: CRC-16/XMODEM of one ROM chip (every 4th byte)
; in : a0 = first byte of the chip's lane, d2 = byte count
; out: d0 = CRC (poly $1021, init 0, MSB first, table driven)
;   crc = (crc << 8) ^ crctab[(crc >> 8) ^ byte]
getcrc:
	movem.l	d2/a0,-(sp)			; FA22B6
	clr.w	d0				; FA22BA
	clr.w	d1				; FA22BC
	clr.w	d3				; FA22BE
	lea.l	crctab.l,a2			; FA22C0
crclp:
	move.w	d0,d1				; FA22C6  d1 = crc
	lsl.w	#8,d0				; FA22C8  crc << 8
	lsr.w	#8,d1				; FA22CA  crc >> 8
	move.b	(a0),d3				; FA22CC  ROM byte
	adda.l	#4,a0				; FA22CE  next byte of the same chip
	eor.b	d3,d1				; FA22D4  index = (crc >> 8) ^ byte
	lsl.w	#1,d1				; FA22D6
	move.w	(a2,d1.w),d4			; FA22D8  crctab[index]
	eor.w	d4,d0				; FA22DC  crc = (crc << 8) ^ crctab[index]
	sub.l	#1,d2				; FA22DE
	bne.s	crclp				; FA22E4
	movem.l	(sp)+,d2/a0			; FA22E6
	rts					; FA22EA

	.data			; $FABDCC-$FAC189
crctab:
	dc.w	$0000,$1021,$2042,$3063,$4084,$50a5,$60c6,$70e7 ; FABDCC
	dc.w	$8108,$9129,$a14a,$b16b,$c18c,$d1ad,$e1ce,$f1ef
	dc.w	$1231,$0210,$3273,$2252,$52b5,$4294,$72f7,$62d6
	dc.w	$9339,$8318,$b37b,$a35a,$d3bd,$c39c,$f3ff,$e3de
	dc.w	$2462,$3443,$0420,$1401,$64e6,$74c7,$44a4,$5485
	dc.w	$a56a,$b54b,$8528,$9509,$e5ee,$f5cf,$c5ac,$d58d
	dc.w	$3653,$2672,$1611,$0630,$76d7,$66f6,$5695,$46b4
	dc.w	$b75b,$a77a,$9719,$8738,$f7df,$e7fe,$d79d,$c7bc
	dc.w	$48c4,$58e5,$6886,$78a7,$0840,$1861,$2802,$3823
	dc.w	$c9cc,$d9ed,$e98e,$f9af,$8948,$9969,$a90a,$b92b
	dc.w	$5af5,$4ad4,$7ab7,$6a96,$1a71,$0a50,$3a33,$2a12
	dc.w	$dbfd,$cbdc,$fbbf,$eb9e,$9b79,$8b58,$bb3b,$ab1a
	dc.w	$6ca6,$7c87,$4ce4,$5cc5,$2c22,$3c03,$0c60,$1c41
	dc.w	$edae,$fd8f,$cdec,$ddcd,$ad2a,$bd0b,$8d68,$9d49
	dc.w	$7e97,$6eb6,$5ed5,$4ef4,$3e13,$2e32,$1e51,$0e70
	dc.w	$ff9f,$efbe,$dfdd,$cffc,$bf1b,$af3a,$9f59,$8f78
	dc.w	$9188,$81a9,$b1ca,$a1eb,$d10c,$c12d,$f14e,$e16f
	dc.w	$1080,$00a1,$30c2,$20e3,$5004,$4025,$7046,$6067
	dc.w	$83b9,$9398,$a3fb,$b3da,$c33d,$d31c,$e37f,$f35e
	dc.w	$02b1,$1290,$22f3,$32d2,$4235,$5214,$6277,$7256
	dc.w	$b5ea,$a5cb,$95a8,$8589,$f56e,$e54f,$d52c,$c50d
	dc.w	$34e2,$24c3,$14a0,$0481,$7466,$6447,$5424,$4405
	dc.w	$a7db,$b7fa,$8799,$97b8,$e75f,$f77e,$c71d,$d73c
	dc.w	$26d3,$36f2,$0691,$16b0,$6657,$7676,$4615,$5634
	dc.w	$d94c,$c96d,$f90e,$e92f,$99c8,$89e9,$b98a,$a9ab
	dc.w	$5844,$4865,$7806,$6827,$18c0,$08e1,$3882,$28a3
	dc.w	$cb7d,$db5c,$eb3f,$fb1e,$8bf9,$9bd8,$abbb,$bb9a
	dc.w	$4a75,$5a54,$6a37,$7a16,$0af1,$1ad0,$2ab3,$3a92
	dc.w	$fd2e,$ed0f,$dd6c,$cd4d,$bdaa,$ad8b,$9de8,$8dc9
	dc.w	$7c26,$6c07,$5c64,$4c45,$3ca2,$2c83,$1ce0,$0cc1
	dc.w	$ef1f,$ff3e,$cf5d,$df7c,$af9b,$bfba,$8fd9,$9ff8
	dc.w	$6e17,$7e36,$4e55,$5e74,$2e93,$3eb2,$0ed1,$1ef0
langtb:
	dc.l	usamsg				; FABFCC
	dc.l	germsg
	dc.l	framsg
	dc.l	ukmsg
	dc.l	spnmsg
	dc.l	itlmsg
	dc.l	swdmsg
	dc.l	swfmsg
	dc.l	swgmsg
	dc.l	trkmsg
	dc.l	finmsg
	dc.l	normsg
	dc.l	denmsg
	dc.l	arbmsg
	dc.l	holmsg
	dc.l	unasgn
tcsmsg:
	dc.b	'ROM checksum/crc test',$d,$a,0	; FAC00C
vermsg:
	dc.b	'Version ',0			; FAC024
csmsg:
	dc.b	$d,$a,'ROM                     ',9,'u601',9,'u602',9,'u603',9,'u604',$d ; FAC02D
	dc.b	$a,0
romcs:
	dc.b	'Calculated ROM checksums',9,0	; FAC05E
romcrc:
	dc.b	'Calculated ROM CRCs     ',9,0	; FAC078
crcerr:
	dc.b	'CRC  mismatch  in   u60',0	; FAC092
crcer1:
	dc.b	'1',9,0				; FAC0AA
crcer2:
	dc.b	'2',9,9,'     ',0		; FAC0AD
crcer3:
	dc.b	'3',9,9,9,9,'    ',0		; FAC0B6
crcer4:
	dc.b	'4',9,9,9,9,9,9,'   ',0		; FAC0C0
palmsg:
	dc.b	'PAL',$d,$a,0			; FAC0CB
ntscms:
	dc.b	'NTSC',$d,$a,0			; FAC0D1
usamsg:
	dc.b	'USA ',0			; FAC0D8
germsg:
	dc.b	'German ',0			; FAC0DD
framsg:
	dc.b	'French ',0			; FAC0E5
ukmsg:
	dc.b	'UK ',0				; FAC0ED
spnmsg:
	dc.b	'Spanish ',0			; FAC0F1
itlmsg:
	dc.b	'Italian ',0			; FAC0FA
swdmsg:
	dc.b	'Swedish ',0			; FAC103
swfmsg:
	dc.b	'Swiss French ',0		; FAC10C
swgmsg:
	dc.b	'Swiss German ',0		; FAC11A
trkmsg:
	dc.b	'Turkish ',0			; FAC128
finmsg:
	dc.b	'Finnish ',0			; FAC131
normsg:
	dc.b	'Norwegian ',0			; FAC13A
denmsg:
	dc.b	'Danish ',0			; FAC145
arbmsg:
	dc.b	'Arabic ',0			; FAC14D
holmsg:
	dc.b	'Dutch ',0			; FAC155
unasgn:
	dc.b	'Unassigned country code ',0	; FAC15C
future:
	dc.b	'New version number ',0		; FAC175

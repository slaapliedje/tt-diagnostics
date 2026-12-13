;----------------------------------------------------------------------------
; hardware.s : TT030 hardware equates for the TT Field Service Diagnostic
;
; Names follow the Falcon diagnostic's HARDWARE.S (Atari, 1992), which was
; itself taken from the TT cartridge source, wherever the address is the
; same.  TT-only registers carry TT names.
;
; Each symbol's VALUE is exactly what the ROM encodes.  The original source
; mixes 24-bit forms ($ff8xxx, used with absolute long) and 32-bit forms
; ($ffff8xxx, used with absolute short): the TT decodes both to the same I/O
; register, but the instruction bytes differ, so both forms are kept where
; the ROM uses both.  tools/ttgen.py reads this file to name operands.
;----------------------------------------------------------------------------

;---- memory controller / video (32-bit forms, used as abs short) ---------
mconfig	equ	$ffff8000	; memory configuration
v_bas_h	equ	$ffff8201	; video base high
v_bas_m	equ	$ffff8203	; video base mid
vadcnth	equ	$ffff8205	; video address counter high
v_bas_lw equ	$ffff820c	; word access covering v_bas_l ($ffff820d)
palette	equ	$ffff8240	; ST-compatible colour palette (16 words)
v_shf_mod equ	$ffff8260	; ST shift mode
tt_shmod equ	$ffff8262	; TT shift mode (resolution, bank, hyper mono)

;---- video (24-bit forms, used as abs long / immediate) -------------------
v_base24 equ	$ff8200		; video controller base
synmod24 equ	$ff820a		; sync mode
tt_pal	equ	$ff8400		; TT palette, 256 x 12-bit

;---- floppy / ACSI DMA ----------------------------------------------------
dskctl	equ	$ffff8604	; FDC / ACSI register access
dmactl	equ	$ffff8606	; DMA mode (w) / status (r)
dmahigh	equ	$ffff8609	; DMA address high
dmamid	equ	$ffff860b	; DMA address mid
dmalow	equ	$ffff860d	; DMA address low
fdcdens	equ	$ffff860e	; TT: floppy density select (HD)

;---- SCSI DMA (TT) --------------------------------------------------------
sdmap0	equ	$ffff8701	; SCSI DMA pointer, bits 31-24
sdmap1	equ	$ffff8703	;                   bits 23-16
sdmap2	equ	$ffff8705	;                   bits 15-8
sdmap3	equ	$ffff8707	;                   bits 7-0
sdmab0	equ	$ffff8709	; SCSI DMA byte count, bits 31-24
sdmab1	equ	$ffff870b
sdmab2	equ	$ffff870d
sdmab3	equ	$ffff870f
sdmactl	equ	$ffff8714	; SCSI DMA control: b1 enable, b0 direction

;---- NCR 5380 SCSI controller (24-bit, word registers) --------------------
scsidat	equ	$ff8780		; current data / output data
scsiicr	equ	$ff8782		; initiator command
scsimod	equ	$ff8784		; mode
scsitcr	equ	$ff8786		; target command
scsiids	equ	$ff8788		; id select (w) / bus status (r)
scsidma	equ	$ff878a		; start DMA send (w) / bus & status (r)
scsitrx	equ	$ff878c		; start DMA target receive
scsiirx	equ	$ff878e		; start DMA initiator receive / reset parity

;---- PSG (YM2149) ---------------------------------------------------------
psgsel	equ	$ffff8800	; register select (w), read data (r)
psgwr	equ	$ffff8802	; write data

;---- DMA sound / microwire -----------------------------------------------
sndctrl	equ	$ffff8900	; DMA sound control
mwdata	equ	$ffff8922	; microwire data
mwmask	equ	$ffff8924	; microwire mask

;---- RTC (MC146818) -------------------------------------------------------
rtcadd	equ	$ff8961		; address register
rtcdat	equ	$ff8963		; data register

;---- SCC (Z85C30) and its DMA (TT) ----------------------------------------
sccdmab	equ	$ff8c00		; SCC DMA base
sccdmap	equ	$ff8c01		; DMA pointer (4 bytes @ odd)
sccdmar	equ	$ff8c10		; DMA data residue (2 words)
sccdmac	equ	$ff8c15		; DMA control: b7 bus error, b6 count 0,
				;   b1 enable, b0 direction
sccbase	equ	$ff8c81		; port A control
sccbctl	equ	$ff8c85		; port B control
sccac	equ	0		; offsets from sccbase: A control
sccad	equ	2		;   A data
sccbc	equ	4		;   B control
sccbd	equ	6		;   B data

;---- SCU: system control unit (TT) ----------------------------------------
sim	equ	$ff8e01		; system interrupt mask
sis	equ	$ff8e03		; system interrupt state
sint1	equ	$ff8e05		; generate interrupt 1 (b0)
svmei	equ	$ff8e07		; VME interrupter: b0 = VME int 3
scugp1	equ	$ff8e09		; general purpose 1
svmeim	equ	$ff8e0d		; VME interrupt mask, b1-b7 = IRQ1-7
svmes	equ	$ff8e0f		; VME interrupt state
svmeimw	equ	$ffff8e0d	; svmeim, 32-bit form (abs short)

;---- MFP 68901 (ST MFP) ---------------------------------------------------
mfp	equ	$fffffa01	; base address (+1: odd bytes)
mfpddr	equ	$fffffa05	; data direction
mfpiera	equ	$fffffa07	; interrupt enable A
mfpipra	equ	$fffffa0b	; interrupt pending A
mfpisra	equ	$fffffa0f	; in-service A
mfpisrb	equ	$fffffa11	; in-service B
mfpimra	equ	$fffffa13	; mask A
mfpimrb	equ	$fffffa15	; mask B
mfptacr	equ	$fffffa19	; timer A control
mfptbcr	equ	$fffffa1b	; timer B control
mfptadr	equ	$fffffa1f	; timer A data
mfptbdr	equ	$fffffa21	; timer B data
mfprsr	equ	$fffffa2b	; USART receiver status
mfptsr	equ	$fffffa2d	; USART transmitter status
mfpudr	equ	$fffffa2f	; USART data

; register offsets from mfp (and mfp2)
gpip	equ	0
aer	equ	2
ddr	equ	4
iera	equ	6
ierb	equ	8
ipra	equ	10
iprb	equ	12
isra	equ	14
isrb	equ	16
imra	equ	18
imrb	equ	20
vr	equ	22
tacr	equ	24
tbcr	equ	26
tcdcr	equ	28
tadr	equ	30
tbdr	equ	32
tcdr	equ	34
tddr	equ	36
scr	equ	38
ucr	equ	40
rsr	equ	42
tsr	equ	44
udr	equ	46

;---- MFP 68901 #2 (TT) ----------------------------------------------------
mfp2	equ	$fffffa81	; base address
mfp2isra equ	$fffffa8f	; in-service A

;---- ACIAs ----------------------------------------------------------------
keyboard equ	$fffffc00	; keyboard ACIA control/status
keydata	equ	$fffffc02	; keyboard ACIA data
midi	equ	$fffffc04	; MIDI ACIA control/status
comstat	equ	0
iodata	equ	2

;---- VME bus windows (TT) -------------------------------------------------
; $FE000000-$FEFEFFFF  VME A24:D16
; $FEFF0000-$FEFFFFFF  VME A16:D16
vmea24	equ	$fe000000
vmea16	equ	$feff0000


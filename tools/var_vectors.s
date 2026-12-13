;---- 68030 exception vectors ----------------------------------------------
busvec	equ	$8		; bus error
addrvec	equ	$c		; address error
illvec	equ	$10		; illegal instruction
zdivvec	equ	$14		; zero divide
chkvec	equ	$18		; CHK/CHK2
trapvvec equ	$1c		; TRAPcc/TRAPV
privvec	equ	$20		; privilege violation
tracevec equ	$24		; trace
lineavec equ	$28		; line 1010 emulator
linefvec equ	$2c		; line 1111 emulator (also FPU absent)
fmtvec	equ	$38		; format error
spurvec	equ	$60		; spurious interrupt
auto1vec equ	$64		; autovector level 1
hblvec	equ	$68		; level 2: HBL
auto3vec equ	$6c		; level 3: VME interrupter (via SCU)
vblvec	equ	$70		; level 4: VBL
auto5vec equ	$74		; level 5: SCC
auto6vec equ	$78		; level 6: MFPs
nmivec	equ	$7c		; level 7: NMI / VME SYSFAIL
trap0vec equ	$80		; TRAP #0

;---- MFP vectors (vector base $100, 16 channels) --------------------------
mfpv_cent equ	$100		;  0 centronics busy
mfpv_dcd equ	$104		;  1 RS232 DCD
mfpv_cts equ	$108		;  2 RS232 CTS
mfpv_blt equ	$10c		;  3 blitter done
mfpv_tmd equ	$110		;  4 timer D (baud rate)
mfpv_tmc equ	$114		;  5 timer C (200 Hz)
mfpv_acia equ	$118		;  6 keyboard / MIDI ACIA
mfpv_fdc equ	$11c		;  7 FDC / ACSI
mfpv_tmb equ	$120		;  8 timer B (HBL counter)
mfpv_txe equ	$124		;  9 USART transmit error
mfpv_txb equ	$128		; 10 USART transmit buffer empty
mfpv_rxe equ	$12c		; 11 USART receive error
mfpv_rxf equ	$130		; 12 USART receive buffer full
mfpv_tma equ	$134		; 13 timer A
mfpv_ri	equ	$138		; 14 RS232 RI
mfpv_mono equ	$13c		; 15 monochrome detect

;---- TT MFP #2 vectors (vector base $140) ---------------------------------
mfp2v_tma equ	$174		; 13 timer A
mfp2v_rtc equ	$178		; 14 RTC


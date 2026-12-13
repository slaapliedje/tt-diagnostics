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

;---- diagnostic variables in low RAM --------------------------------------
errorpc	equ	$200		; l  PC of the last bus/address error
topram	equ	$204		; l  end of ST RAM: $200000/$400000/$A00000
topramhi equ	$205		; b  bits 23-16 of top of ST RAM (byte 1 of $204)
ttramtop equ	$208		; l  end of TT RAM ($01000000 = none)
intflg	equ	$20c		; bw interrupt flag; cleared/decremented by ISRs
timout	equ	$20e		; bw time-out flag (b); ROM tick counter (w)
line0x	equ	$210		; w  column after the last dsppos message
savx	equ	$212		; w  dsppos: saved cursor column
savy	equ	$214		; w  dsppos: saved cursor row
togo	equ	$216		; l  cycles still to run (0 = endless)
cycle	equ	$21a		; l  test cycles performed (Fail at cycle)
cycle_lo equ	$21d		; b  low byte of cycle (cycle+3), fillbuf
templ	equ	$21e		; l  temp long (RAM test: saved video base)
tstbufl	equ	$222		; l  -> first test (last entry) in tstbuf
tstptr	equ	$226		; l  -> current test in tstbuf
tst_tbl	equ	$22a		; l  -> Q/Z letter sequence
tst_msg	equ	$22e		; l  -> Q/Z completion message
rsrate	equ	$232		; w  MFP USART timer D data (2 = 9600)
sav_x	equ	$234		; w  keyboard test: key log column
sav_y	equ	$236		; w  keyboard test: key log row
vmeramf	equ	$238		; b  $5E: A24 $7F0000 write did not bus-error (VME RAM)
jstat1	equ	$23a		; b  mouse/joystick y change (joy, keybd)
jstat0	equ	$23b		; b  mouse/joystick x change (joy, keybd)
initflg	equ	$23c		; b  $EA when called from the power-up sequence
keybuf	equ	$23d		; b  32-char command line (menu and wr)
tstbuf	equ	$25d		; b  16 test letters, reversed
numbuf	equ	$26d		; b  number input buffer (hflop menu)
tst_len	equ	$27d		; b  number of tests in tst_tbl
driva	equ	$27e		; b  floppy A status: b7 present b6 HD b1 DS b0
drivb	equ	$27f		; b  floppy B status: b7 present b1 DS b0 SS
cur_drv	equ	$280		; b  sides of drive in floppy exerciser
kbrev	equ	$281		; b  keyboard revision, negative = unknown
timestat equ	$282		; b  IKBD time-of-day packet (6 bytes)
wrflg	equ	$288		; b  $FF while the E utility is active
alltst	equ	$289		; b  index into tst_tbl
timflg	equ	$28a		; b  timer flag / mouse display hold count
index1	equ	$28b		; b  general-purpose counter
rcvbyt	equ	$28c		; b  USART received byte
xmtbyt	equ	$28d		; b  RS232 transmit byte
rsistat	equ	$28e		; b  USART receiver status
rsostat	equ	$28f		; b  USART transmitter status
brkcod	equ	$290		; b  last key break code
autotst	equ	$291		; b  non-zero => more than one test
init294	equ	$294		; l  set to $8000 at init, never read
init298	equ	$298		; b  set to 4 at init, never read
consol	equ	$299		; b  b0 kfail b1 rsinp b3 qz b4 mlttst b5 mltpas b6 savscr b7 autoky
usrom	equ	$29a		; b  non-zero = US keyboard layout
hcount	equ	$29c		; w  T4: DE line count, +2 per timer B interrupt
lcount	equ	$29e		; b  VBL flag/line counter; VBL handler clears it
collin	equ	$2a0		; b  colour test: coltb0 index (color, excep)
desel	equ	$2a1		; b  bit7: floppy VBL routine must deselect
tempb	equ	$2a2		; b  temp byte (mouse arrows lit)
rndbyt	equ	$2a3		; b  random byte (timer A) for this pass
scrtop	equ	$2a4		; w  first line of the scroll region
v_bas_ad equ	$2a6		; l  screen base address
v_planes equ	$2aa		; w  number of bit planes
v_vt_rez equ	$2ac		; w  vertical resolution
v_hz_rez equ	$2ae		; w  horizontal resolution
v_lin_wr equ	$2b0		; w  bytes per scan line
v_cel_ht equ	$2b2		; w  font height (8 or 16)
v_cel_wr equ	$2b4		; w  bytes per text row (1280)
v_cel_mx equ	$2b6		; w  last text column (39 or 79)
v_cel_my equ	$2b8		; w  last text row (24)
v_fnt_ad equ	$2ba		; l  font data address
v_fnt_wr equ	$2be		; w  font form width in bytes (128)
v_fnt_dc equ	$2c0		; w  bytes between glyphs (1)
v_fnt_st equ	$2c2		; w  first glyph code (0)
v_fnt_nd equ	$2c4		; w  last glyph code (127)
v_col_fg equ	$2c6		; w  foreground colour bits
v_col_bg equ	$2c8		; w  background colour bits
v_cur_cx equ	$2ca		; w  cursor column
v_cur_cy equ	$2cc		; w  cursor row
v_cur_ad equ	$2ce		; l  screen address of the cursor cell
v_stat_0 equ	$2d2		; b  cursor flags: b0 flash b1 on b2 visible b3 wrap b4 inverse
v_cur_tim equ	$2d3		; b  cursor blink timer (set only)
disab_cnt equ	$2d4		; w  cursor hide depth
sav_cxy	equ	$2d6		; l  saved cursor x,y (escjs/escks)
kbufrec	equ	$466		; l  keyboard I/O record (immediate only)
kibufhead equ	$46c		; w  keyboard input ring head ($466 record)
kibuftail equ	$46e		; w  keyboard input ring tail
brkptrh	equ	$484		; l  break-code queue write pointer
brkptrt	equ	$488		; l  break-code queue read pointer
vkbderr	equ	$494		; l  keyboard ACIA error vector (= aciaexit)
vmiderr	equ	$498		; l  MIDI ACIA error vector (never set)
kstate	equ	$49c		; b  IKBD packet state
kindex	equ	$49d		; b  IKBD packet bytes still expected
kbshift	equ	$49e		; b  shift state, bit 7 = shift
rmb	equ	$49f		; b  mouse button change flags
erflg0	equ	$4a6		; b  test error flags (many modules; Falcon name)
erflg1	equ	$4a7		; b  error flag 1; SCC: B internal loopback, D port
erflg2	equ	$4a8		; b  error flag 2; SCC: 1 = no plug on port A
erflg3	equ	$4a9		; b  error flag 3; SCC: 1 = no plug on port B
erflg4	equ	$4aa		; b  SCC A async external loopback errors
erflg5	equ	$4ab		; b  SCC B async external loopback errors
erflg6	equ	$4ac		; b  SCC A modem control errors
erflg7	equ	$4ad		; b  SCC B modem control errors
erflg8	equ	$4ae		; b  SCC A interrupt test errors
erflg9	equ	$4af		; b  SCC B interrupt test errors
erflg10	equ	$4b0		; b  SCC DMA output errors
erflg11	equ	$4b1		; b  SCC DMA input errors
rxstat	equ	$4b2		; b  SCC RR1 error bits seen by the Rx handler
exiflg	equ	$4b3		; b  SCC ext/status interrupt seen
special	equ	$4b4		; b  SCC byte read by the special-Rx handler
txiflg	equ	$4b5		; b  SCC Tx interrupt seen
rxiflg	equ	$4b6		; b  SCC Rx interrupt seen
colsav	equ	$4ba		; w  16 saved ST palette words (color, hires)
resmod	equ	$4da		; b  hires: saved ST shift mode (bits 1-0)
cacrsav	equ	$4dc		; l  CACR saved by RAM and colour tests
ierbsav	equ	$4e0		; b  colour test: saved MFP IERB
ierasav	equ	$4e1		; b  colour test: saved MFP IERA
colors	equ	$4e2		; w  colour test: screen number (cleared only)
colbank	equ	$4e4		; w  colour test: TT palette bank 0-15
v_bas_sv equ	$4e8		; l  colour test: saved video base
v_bas_svh equ	$4e9		; b    high byte
v_bas_svm equ	$4ea		; b    mid byte
v_bas_svl equ	$4eb		; b    low byte (read from $FFFF820C)
shfmodsv equ	$4ec		; b  colour test: saved ST shift mode
addr1	equ	$4ee		; l  E utility: start address
addr2	equ	$4f2		; l  E utility: end address
blkcnt	equ	$4f6		; w  blink VBL countdown (ram, vme)
blkstat	equ	$4f8		; w  blink state (ram, vme)
scrsta	equ	$518		; l  T4: start of current 2-line window
scrend	equ	$51c		; l  T4: end of screen - 2 lines
dsect	equ	$520		; w  DMA test: sector count
ddbuf	equ	$522		; l  DMA test: buffer address
ddbuf_h	equ	$523		; b  ddbuf bits 23-16
ddbuf_m	equ	$524		; b  ddbuf bits 15-8
ddbuf_l	equ	$525		; b  ddbuf bits 7-0
dcmd	equ	$526		; b  DMA test: command $10 write / $08 read
dmamem	equ	$527		; b  DMA test: dmatbl index (x4)
vblsav	equ	$530		; l  colour test: saved VBL vector
tmbsav	equ	$534		; l  colour test: saved timer B vector
volume	equ	$54c		; w  audio: volume/attenuation table index
cursnd	equ	$54e		; w  audio: bass descriptor index 0/1
filchr	equ	$6ae		; b  RTC test: fill byte for target cell
target	equ	$6af		; b  RTC test: NVRAM cell under test
rtcbint	equ	$6b0		; bw RTC test: reg B interrupt enable bit
bckgnd	equ	$6b6		; b  RTC test: background fill byte
tim_al	equ	$6b7		; b  RTC test: timer A ticks (0-192)
tim_ah	equ	$6b8		; b  RTC test: seconds (1.005 s)
rtcbuf	equ	$6b9		; l  RTC test: 57-byte save area
fdat	equ	$702		; w  format fill data ($E5E5)
fint	equ	$704		; w  format interleave (unused)
fsid	equ	$706		; w  floppy side 0/1
ftrk	equ	$708		; w  floppy track
ftrk_lo	equ	$709		; b  low byte of ftrk
fsct	equ	$70a		; w  first sector
fsct_lo	equ	$70b		; b  low byte of fsct
fcnt	equ	$70c		; w  sector count (9 DD, 18 HD)
fdev	equ	$70e		; w  drive 0 = A, 1 = B
fbuf	equ	$710		; l  DMA buffer ($2000 wbuf/$4000 rbuf)
hrderr	equ	$714		; w  retry flag: error already on track
a_timer	equ	$716		; w  speed test timer A tick count
spmax	equ	$72c		; w  speed test max (BCD ms)
spmin	equ	$72e		; w  speed test min (BCD ms)
badtrack equ	$730		; b  160 bytes: $FF = bad track (side1 +80)
rd_err	equ	$7d0		; w  hard read errors
wrt_err	equ	$7d2		; w  hard write errors
fmt_err	equ	$7d4		; w  format errors
sidtst	equ	$7d6		; b  ne: probing drive, no error messages
retrycnt equ	$7da		; w  retry counter (set, never used)
cdev	equ	$7dc		; w  device # (parm)
ctrack	equ	$7de		; w  track number (parm)
ctrack_lo equ	$7df		; b  low byte of ctrack
csect	equ	$7e0		; w  sector number (parm)
cside	equ	$7e2		; w  side number (parm)
cside_lo equ	$7e3		; b  low byte of cside
ccount	equ	$7e4		; w  sector count (parm)
cdma	equ	$7e6		; l  DMA address (parm)
cdma_hi	equ	$7e7		; b  cdma bits 23-16
cdma_mid equ	$7e8		; b  cdma bits 15-8
cdma_low equ	$7e9		; b  cdma bits 7-0
edma	equ	$7ea		; l  ending DMA address (computed)
spt	equ	$7ee		; w  sectors per track (flopfmt)
interlv	equ	$7f0		; w  interleave factor (flopfmt)
virgin	equ	$7f2		; w  fill data for sectors (flopfmt)
virgin_lo equ	$7f3		; b  low byte of virgin
tmpdma	equ	$7f4		; l  temp for hardware DMA image (dma too)
def_error equ	$7f8		; w  default error number
curr_err equ	$7fa		; w  current error number
dsb0	equ	$820		; l  drive A DSB: +0 dcurtrack, +2 dseekrt
dsb1	equ	$824		; l  drive B DSB: +0 dcurtrack, +2 dseekrt
scsibuf	equ	$828		; l  SCSI test write/read buffer
scsibuf1 equ	$82c		; l  SCSI test compare buffer
oldvecs	equ	$830		; l  8 saved vectors $C0..$CE (Atari VAR.S name)
oldpsw	equ	$850		; w  SR saved by the Xycom test
oldVIM	equ	$852		; b  saved SCU VME interrupt mask (svmeim)
nPassNo	equ	$854		; l  Xycom pass number (cleared, never counted)
icnt0	equ	$858		; l  Xycom ints: ch B Tx empty (vector $C0)
icnt1	equ	$85c		; l  Xycom ints: ch B ext/status ($C2)
icnt2	equ	$860		; l  Xycom ints: ch B Rx char ($C4)
icnt3	equ	$864		; l  Xycom ints: ch B special Rx ($C6)
icnt4	equ	$868		; l  Xycom ints: ch A Tx empty ($C8)
icnt5	equ	$86c		; l  Xycom ints: ch A ext/status ($CA)
icnt6	equ	$870		; l  Xycom ints: ch A Rx char ($CC), expect $2000
icnt7	equ	$874		; l  Xycom ints: ch A special Rx ($CE)
txbuf	equ	$878		; l  SCC transmit buffer, $200 bytes
rxbuf	equ	$a88		; l  SCC receive buffer, $200 bytes
txptr	equ	$c88		; l  SCC interrupt Tx pointer
rxptr	equ	$c8c		; l  SCC interrupt Rx pointer
savbuf	equ	$2000		; l  scratch save area (timer, hflop, audio regs)
rbuf	equ	$4000		; l  floppy read buffer

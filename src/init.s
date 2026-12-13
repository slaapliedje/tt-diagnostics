;----------------------------------------------------------------------------
; init.s : power-up: low RAM test, vectors, RAM sizing, VME RAM, FPU, bus error
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; Power-up sequence, entered from TOS at $FA0004 when the cartridge magic
; $FA52235F is found at $FA0000.  TT TOS (STARTUP.S) checks the cartridge
; right after its own RESET instruction and BEFORE it clears CACR/VBR/TC,
; so the CPU state is the hardware-reset state (caches, MMU, TT0/TT1 off).
;
; Order of events:
;   1. SR=$2700, ACSI/FDC DMA reset ($FF8606 := $190,$90), RESET, VBR=0,
;      word $0001 to $FFFF8000 (mconfig).
;   2. Low RAM test without RAM: data lines at $8 (all 0/1, walking 1,
;      walking 0), disturbance $8-$7FF vs $800-$3FFFF, address-in-data and
;      complement $8-$7FF.  Failures I1/I2/I3 go to "fatal": message and
;      bit patterns out of the MFP USART at 9600 bps, red screen, retest.
;   3. Clear $8-$FFF, long write to $8FFFFC (bus error tolerated), word
;      $0002 to $FFFF8000.
;   4. Copy vector images from $FAB8F0: $8-$2C, $60-$7C, $100-$13C.
;   5. Find 1 KB of good RAM for the stack ($1FC00-$20000, down to $1F000)
;      with the R test's tstblk; failure = fatal4 (normal RAM error report).
;   6. Init MFP, enable mono-detect interrupt (vector $13C restarts the
;      diagnostic), init video and RS232, print "Hello World".
;   7. ST RAM sizing: long write/read at the last long of each MB, $0FFFFC
;      .. $9FFFFC.  Bus error at $2FFFFC or $4FFFFC = 2 or 4 MB, no bus
;      error up to $9FFFFC = 10 MB.  Mismatch = I5, other bus error = I8.
;   8. Write $FFD000E0 (TT-RAM refresh rate; expected to bus-error).
;   9. TT RAM sizing at $01000000 in 1 MB steps (word write/read), up to
;      $02000000 (Rev 1.5) or $41000000 (Rev 1.6, routine in bch2016).
;  10. "Looking for VME RAM": one word write to $FE7F0000 (VME A24 $7F0000).
;  11. "Looking for FPU": FNOP with line-F vector redirected.  No FPU = EF,
;      red screen, continue.
;  12. PSG silence and port setup, LMC1992 volume/tone via microwire, start
;      a 100 Hz tone on PSG channel A.
;  13. "Checking Bus error handling": word write to address 0 must bus-error
;      (I7 otherwise, red screen, continue).
;  14. SR=$2400, SCU masks, short delay, timing test (T), keyboard/MIDI ACIA
;      init, then the main menu.
; Error codes: I1 data line, I2 disturbance, I3 address check, I5 RAM
; sizing, I7 bus error not detected, I8 bus error sizing memory, EF no FPU.
; (I4 and I6 exist only in the Falcon source.)

	.include	"hdr.s"

	.globl	be_tst,disint,disint2,enabint,enabint2,initint
	.globl	initmfp2,lbmove,rsinit,setbps,setout,start
	.globl	wait
	.extern	aciaexit,audiotst,bchsize,chkstk,clearsc,colortst
	.extern	crlf,dmatst,dspmsg,esc_init,excep11,excep2
	.extern	floptst,hires,ikbdptr,joytst,keytst,midikey
	.extern	midiptr,miditst,nxtsound1,ramtst,romtst,rs232tst
	.extern	scctst,screen0,scsitst,timtst,tstblk,vectb1
	.extern	vectb2,vectb3,voltone

	.text			; $FA0000-$FA0828

; cartmagic: $FA52235F = TOS "diagnostic cartridge" magic.  TT TOS
; (STARTUP.S reseth) compares it right after its RESET instruction, loads
; a6 with its own return address and jumps to $FA0004.  That happens
; before TOS writes CACR/VBR/TC, so the CPU is in hardware-reset state.
; The diagnostic never uses a6 (no return to TOS).
cartmagic:
	dc.w	$fa52,$235f			; FA0000

; diagentry: cold entry from TOS (see above).
diagentry:
	bra.w	start				; FA0004

; tosentry: entry for running the cart from TOS (Super(0L), GEMDOS $20).
; It falls straight into the first jmptab entry, i.e. the O (ROM) test.
; How this entry is meant to be used is not known.
tosentry:
	clr.l	-(sp)				; FA0008  Super(0L): GEMDOS $20
	move.w	#$20,-(sp)			; FA000A
	trap	#1				; FA000E
	addq.w	#6,sp				; FA0010

; jmptab: 14 BRA.W entries, one per test (O C K M S A T D P* I F J R H).
; Not referenced from inside the ROM.  *P points at $FA401C, inside the
; joy module, not at the menu's P entry $FA3F9A.
jmptab:
	bra.w	romtst				; FA0012
	bra.w	colortst			; FA0016
	bra.w	keytst				; FA001A
	bra.w	miditst				; FA001E
	bra.w	rs232tst			; FA0022
	bra.w	audiotst			; FA0026
	bra.w	timtst				; FA002A
	bra.w	dmatst				; FA002E
	bra.w	joytst				; FA0032
	bra.w	scsitst				; FA0036
	bra.w	floptst				; FA003A
	bra.w	scctst				; FA003E
	bra.w	ramtst				; FA0042
	bra.w	hires				; FA0046

; start: power-up initialisation (Falcon INIT.S "start", INIT.TT).
; in : nothing usable; RAM is not trusted until tstdat has run.
; Also re-entered from the mono-detect interrupt (excep monomon).
; The RAM tests below use no stack: subroutine returns go through a0/a1/
; a2 ("lea ret,a0 / bra x / jmp (a0)").
start:
	move.w	#$2700,sr			; FA004A  supervisor, all interrupts masked
	lea.l	dmactl.w,a0			; FA004E
	move.w	#$190,(a0)			; FA0052  DMA mode: toggle bit 8 to reset the ACSI/FDC DMA
	move.w	#$90,(a0)			; FA0056  ...and leave it in the read state
	reset					; FA005A  RESET: pulse the peripheral reset line
	clr.l	d0				; FA005C
	movec	d0,vbr				; FA005E  VBR = 0 (already 0 after reset)
	move.w	#1,mconfig.w			; FA0062  word $0001 to $FFFF8000 (TOS writes $0005/$000A)

; tstdat: test the data lines at location $8 (no stack, no RAM).
; Each failure goes to fatal0..2 with d0 = written, d1 = read, a0 = addr.
; d6 = data for the first all-0/all-1 write (always 0: see fdsp).
tstdat:
	moveq	#0,d6				; FA0068
tstd6:
	move.w	d6,d0				; FA006A
	movea.l	#8,a0				; FA006C
tstd0:
	move.w	d0,(a0)				; FA0072  write pattern at $8
	nop					; FA0074  let the bus settle
	move.w	(a0),d1				; FA0076
	cmp.w	d0,d1				; FA0078
	bne.w	fatal0				; FA007A  I1 RAM/data line error
	tst.w	d0				; FA007E
	beq.s	tstdl				; FA0080
	moveq	#-1,d0				; FA0082  now all ones
	bra.s	tstd0				; FA0084
tstdl:
	moveq	#1,d0				; FA0086  walking 1 across the word
	movea.l	#8,a0				; FA0088
datlin1:
	move.w	d0,(a0)				; FA008E
	nop					; FA0090
	move.w	(a0),d1				; FA0092
	cmp.w	d0,d1				; FA0094
	bne.w	fatal0				; FA0096  I1
	lsl.w	#1,d0				; FA009A
	cmpi.w	#0,d0				; FA009C
	bne.s	datlin1				; FA00A0
	move.w	#$fffe,d0			; FA00A2  walking 0 across the word
datlin0:
	move.w	d0,(a0)				; FA00A6
	nop					; FA00A8
	move.w	(a0),d1				; FA00AA
	cmp.w	d0,d1				; FA00AC
	bne.w	fatal0				; FA00AE  I1
	rol.w	#1,d0				; FA00B2
	cmpi.w	#$fffe,d0			; FA00B4
	bne.s	datlin0				; FA00B8

; Disturbance test: $8-$7FF := 0, $800-$3FFFF := $FFFFFFFF, then
; $8-$7FF must still read 0 (I2).  Then address-in-data and its
; complement over $8-$7FF (I3).
	movea.l	#$40000,a3			; FA00BA  top of disturbance area = 256 KB
	movea.l	#8,a0				; FA00C0
	movea.l	a0,sp				; FA00C6  sp used as a spare register (= $8)
	movea.l	#$800,a1			; FA00C8
fill0:
	move.l	#0,(a0)+			; FA00CE  $8-$7FF := 0
	cmpa.l	a0,a1				; FA00D4
	bgt.s	fill0				; FA00D6
fill1:
	move.l	#$ffffffff,(a1)+		; FA00D8  $800-$3FFFF := $FFFFFFFF
	cmpa.l	a1,a3				; FA00DE
	bgt.s	fill1				; FA00E0
	movea.l	sp,a0				; FA00E2
	movea.l	#$800,a1			; FA00E4
	moveq	#0,d0				; FA00EA
fill2:
	move.w	(a0),d1				; FA00EC
	bne.w	fatal1				; FA00EE  I2 RAM disturbance
	adda.l	#2,a0				; FA00F2
	cmpa.l	a0,a1				; FA00F8
	bgt.s	fill2				; FA00FA
	movea.l	sp,a0				; FA00FC
wrtlow:
	move.w	a0,(a0)+			; FA00FE  data = low word of address
	cmpa.l	a0,a1				; FA0100
	bgt.s	wrtlow				; FA0102
	movea.l	sp,a0				; FA0104
verlow:
	move.w	(a0),d1				; FA0106
	move.w	a0,d0				; FA0108
	cmp.w	d0,d1				; FA010A
	bne.w	fatal2				; FA010C  I3 RAM address check
	adda.l	#2,a0				; FA0110
	cmpa.l	a0,a1				; FA0116
	bgt.s	verlow				; FA0118
	movea.l	sp,a0				; FA011A
wrtcmp:
	move.w	a0,d0				; FA011C  data = complement of address
	eori.w	#$ffff,d0			; FA011E
	move.w	d0,(a0)+			; FA0122
	cmpa.l	a0,a1				; FA0124
	bgt.s	wrtcmp				; FA0126
	movea.l	sp,a0				; FA0128
vercmp:
	move.w	(a0),d1				; FA012A
	eori.w	#$ffff,d1			; FA012C
	move.w	a0,d0				; FA0130
	cmp.w	d0,d1				; FA0132
	bne.w	fatal2				; FA0134  I3
	adda.l	#2,a0				; FA0138
	cmpa.l	a0,a1				; FA013E
	bgt.s	vercmp				; FA0140

; Clear $8-$FFF, then two unexplained steps (Falcon has neither):
; a long write of $0000FA5E to $8FFFFC with the bus-error vector pointing
; at vecinit (a fault is tolerated, nothing is read back), and word $0002
; to $FFFF8000.  Debug markers?  Purpose unresolved.
	movea.l	#8,a0				; FA0142
	clr.l	d0				; FA0148
clrlow:
	move.l	d0,(a0)+			; FA014A  clear $8-$FFF
	cmpa.l	#$1000,a0			; FA014C
	blt.s	clrlow				; FA0152
	movea.l	a0,sp				; FA0154  sp = $1000
	move.l	#vecinit,busvec.w		; FA0156  bus error -> vecinit (fault tolerated)
	move.w	#$fa5e,d0			; FA015E
	movea.l	#$8ffffc,a0			; FA0162
	move.l	d0,(a0)				; FA0168  long $0000FA5E to $8FFFFC, not read back
	move.w	#2,mconfig.w			; FA016A  word $0002 to $FFFF8000
	bra.s	vecinit				; FA0170
	nop					; FA0172  dead padding
	nop					; FA0174

; vecinit: install the exception vectors (Falcon vectb1/2/3 copy loop).
;   $FAB8F0 -> $008-$02C  (vectors 2-11: bus error .. line F)
;   $FAB918 -> $060-$07C  (spurious, autovectors 1-7)
;   $FAB938 -> $100-$13C  (MFP #1 channels 0-15, VR base $40)
; Vectors 12-23 ($30-$5C), TRAPs, MFP #2 ($140-$17C) and SCC ($180+)
; stay 0 (low RAM was cleared).  sp = $200, error stack a6 = $800.
vecinit:
	movea.l	#vectb1,a0			; FA0176
	movea.l	#8,a1				; FA017C
	moveq	#9,d0				; FA0182
vect1:
	move.l	(a0)+,(a1)+			; FA0184
	dbra	d0,vect1			; FA0186
	movea.l	#$60,a1				; FA018A
	movea.l	#vectb2,a0			; FA0190
	moveq	#7,d0				; FA0196
vect2:
	move.l	(a0)+,(a1)+			; FA0198
	dbra	d0,vect2			; FA019A
	movea.l	#vectb3,a0			; FA019E
	movea.l	#$100,a1			; FA01A4
	moveq	#15,d0				; FA01AA
vect3:
	move.l	(a0)+,(a1)+			; FA01AC
	dbra	d0,vect3			; FA01AE
	movea.l	#$200,sp			; FA01B2  temporary stack below the variables
	movea.l	#$800,a6			; FA01B8  error-record stack for tstblk
	movea.l	#$1fc00,a0			; FA01BE
	movea.l	#$20000,a1			; FA01C4

; tststack: find 1 KB of good RAM for the stack.  Tests $1FC00-$20000
; with tstblk (R test, $FA1B8A), stepping down 1 KB to $1F000.  tstblk
; pushes error records at (a6)+, so a6 still $800 means no error.
tststack:
	bsr.w	tstblk				; FA01CA  tstblk: patterns over (a0)..(a1)
	move.w	a6,d0				; FA01CE
	andi.w	#$3ff,d0			; FA01D0  a6 moved off $800 -> errors logged
	beq.s	setstack			; FA01D4
	suba.w	#$400,a0			; FA01D6
	suba.w	#$400,a1			; FA01DA
	cmpa.l	#$1f000,a0			; FA01DE
	blt.w	fatal4				; FA01E4  no good RAM between $1F000-$20000
	bra.s	tststack			; FA01E8

; setstack: sp = top of the good block (normally $20000).
; Initialise MFP #1, enable its mono-detect interrupt, video, console.
setstack:
	movea.l	a1,sp				; FA01EA
	bsr.w	initmfp				; FA01EC  MFP #1 interrupts off, VR = $48
	moveq	#15,d0				; FA01F0
	bsr.w	enabint				; FA01F2  enable MFP ch 15 (mono detect): restart on change
	move.l	#$8000,init294.w		; FA01F6  write-only variable (meaning unknown)
	move.b	#4,init298.w			; FA01FE  write-only variable (meaning unknown)
	move.w	#2,rsrate.w			; FA0204  rsrate = 2: 9600 bps
	bsr.w	setdsp				; FA020A  video + MFP USART
	bsr.w	esc_init			; FA020E  console escape init
	bsr.w	clearsc				; FA0212  clear screen
	lea.l	hellomsg.l,a5			; FA0216  leftover debug message
	bsr.w	dspmsg				; FA021C
	bsr.w	crlf				; FA0220

; ST RAM sizing.  Probe = long write of d0 at the LAST long of each
; megabyte, $0FFFFC, $1FFFFC, ... $9FFFFC; read back after 3 NOPs.
;  - read back differs                  -> I5 "Ram sizing error" (fatal)
;  - no fault through $9FFFFC           -> 10 MB
;  - bus error at $2FFFFC or $4FFFFC    -> 2 or 4 MB
;  - bus error anywhere else            -> I8 "Bus error sizing memory"
; So the memory controller MUST bus-error above the installed ST RAM;
; wrap-around (aliasing) would size as 10 MB.  ST RAM top -> topram
; ($204).  The bus-error frame is left on the stack (harmless).
	move.w	#$fa5e,d0			; FA0224  probe pattern (high word of d0 is whatever)
	move.w	#$5a1,d1			; FA0228
	movea.l	#$ffffc,a0			; FA022C  first probe: last long of MB 1
	movea.l	#$9ffffc,a1			; FA0232  last probe: last long of MB 10
	movea.l	sp,a6				; FA0238
	move.l	#stsize_berr,busvec.w		; FA023A  bus error = end of ST RAM
stsize:
	move.l	d0,(a0)				; FA0242  probe write (long)
	nop					; FA0244
	nop					; FA0246
	nop					; FA0248
	cmp.l	(a0),d0				; FA024A  read back
	bne.s	stsize_bad			; FA024C  mismatch -> I5
	cmpa.l	a0,a1				; FA024E
	beq.s	stsized				; FA0250  10 MB without fault
	adda.l	#$100000,a0			; FA0252  next megabyte
	bra.s	stsize				; FA0258
stsize_bad:
	movea.l	#ramszer,a5			; FA025A  I5 Ram sizing error (fatal)
	bra.w	fatal				; FA0260

; stsize_berr: bus error during ST RAM sizing (frame not removed).
; The $AFFFFC case can never happen (loop ends at $9FFFFC).
stsize_berr:
	cmpa.l	#$2ffffc,a0			; FA0264  fault at 2 MB boundary -> 2 MB
	beq.s	stsize_top			; FA026A
	cmpa.l	#$4ffffc,a0			; FA026C  fault at 4 MB boundary -> 4 MB
	beq.s	stsize_top			; FA0272
	cmpa.l	#$affffc,a0			; FA0274  never reached (loop stops at $9FFFFC)
	beq.s	stsize_top			; FA027A
	movea.l	#bszerm,a5			; FA027C  I8 Bus error sizing memory (fatal)
	bra.w	fatal				; FA0282
stsize_top:
	suba.l	#$100000,a0			; FA0286  back to last good probe
stsized:
	adda.l	#4,a0				; FA028C  end address of ST RAM
	move.l	a0,topram.w			; FA0292  topram ($204) = $200000, $400000 or $A00000
	lea.l	stszmsg.l,a5			; FA0296
	bsr.w	dspmsg				; FA029C

; TT-RAM refresh: word write to $FFD000E0 (TOS STARTUP.S "refresh":
; low byte of the address = refresh rate, $E0, data don't care).  TOS
; says this write always causes a bus error; either way is accepted.
	movea.l	sp,a6				; FA02A0
	move.l	#ttrefdone,busvec.w		; FA02A2  bus error expected
	move.w	d0,$ffd000e0.l			; FA02AA  TT-RAM refresh rate $E0 (TOS: always bus-errors)
ttrefdone:
	movea.l	a6,sp				; FA02B0

; TT RAM sizing.  Probe = word write of $FA5E at the FIRST word of
; each megabyte from $01000000, read back after a NOP (1.6: 4 NOPs).
; Stops at the first mismatch or bus error (both are "end of RAM").
; Rev 1.5 stops at $02000000 (16 MB max); Rev 1.6 calls the loop in
; bch2016 ($FA82F4) which runs to $41000000 (1024 MB max).
; No alias check: TT RAM that wraps is over-sized; an empty TT RAM
; window must bus-error or read back something other than $FA5E.
; End address (=$01000000 if none) -> $208.  No message is printed.
	move.l	#ttsized,busvec.w		; FA02B2  bus error = end of TT RAM
	move.w	#$fa5e,d0			; FA02BA
	movea.l	#$1000000,a0			; FA02BE  TT RAM base
	clr.l	d7				; FA02C4
	.if	BCH2016
ttsize:
	jsr	bchsize.l			; FA02C6  1.5: probe word | 1.6: call 1 GB loop (bch2016)
	nop					; FA02CC
	nop					; FA02CE
	nop					; FA02D0
	nop					; FA02D2
	nop					; FA02D4
	nop					; FA02D6
	nop					; FA02D8
	nop					; FA02DA
	.else
ttsize:
	move.w	d0,(a0)				; FA02C6  1.5: probe word | 1.6: call 1 GB loop (bch2016)
	nop					; FA02C8  1.5: one NOP between write and read
	cmp.w	(a0),d0				; FA02CA  1.5: read back
	bne.s	ttsized				; FA02CC
	adda.l	#$100000,a0			; FA02CE
	cmpa.l	#$2000000,a0			; FA02D4
	bne.s	ttsize				; FA02DA
	.endif

; ttsized: end of TT RAM sizing (mismatch, bus error, or limit).
ttsized:
	movea.l	a6,sp				; FA02DC  drop bus-error frame / return address
	move.l	#excep2,busvec.w		; FA02DE  default bus-error handler again
	move.l	a0,ttramtop.w			; FA02E6  TT RAM end ($01000000 = no TT RAM)

; VME RAM probe: one word write of $FA5E to $FE7F0000 = VME A24
; address $7F0000 (A24:D16 window at $FE000000).  Nothing is read back.
; No bus error -> $238 := $5E (non-zero = VME RAM present, used by the
; V test); bus error (VME bus timeout) -> $238 := 0, "VME RAM not found"
; (informational, screen stays blue).
	lea.l	vmelkmsg.l,a5			; FA02EA
	bsr.w	dspmsg				; FA02F0
	movea.l	sp,a6				; FA02F4
	move.l	#novmeram,busvec.w		; FA02F6  bus error = no VME RAM
	move.w	#$fa5e,d0			; FA02FE
	movea.l	#$fe7f0000,a0			; FA0302  VME A24 address $7F0000
	move.w	d0,(a0)				; FA0308  single word write, no read back
	move.b	d0,vmeramf.w			; FA030A  VME RAM flag = $5E (found)
	bra.s	fpuck				; FA030E
novmeram:
	movea.l	a6,sp				; FA0310
	move.l	#excep2,busvec.w		; FA0312
	clr.b	d0				; FA031A
	move.b	d0,vmeramf.w			; FA031C  VME RAM flag = 0 (not found)
	lea.l	vmenfmsg.l,a5			; FA0320
	bsr.w	dspmsg				; FA0326

; fpuck: FPU detection (Falcon fpuck).  FNOP with the line-F vector
; ($2C) pointing at nofpu.  A 68030 takes the line-F trap when the
; coprocessor access (CPU space, FC=7, CpID 1) ends in a bus error, so
; an absent FPU must bus-error that cycle.  Vectors $30-$3C are 0 here:
; a protocol-violation exception instead would crash.  FPU present:
; nothing printed.
fpuck:
	lea.l	fpumsg.l,a5			; FA032A
	bsr.w	dspmsg				; FA0330
	movea.l	sp,a6				; FA0334
	move.l	#nofpu,linefvec.w		; FA0336  line-F trap = no FPU
	fnop					; FA033E  coprocessor cycle; traps if no FPU answers
	bra.s	psgint				; FA0342

; nofpu: line-F trap from FNOP.  Restore sp and vector, red screen,
; "EF FPU not found".  Unlike the Falcon, a missing FPU is an error.
nofpu:
	movea.l	#fpuerrmsg,a5			; FA0344
	movea.l	a6,sp				; FA034A
	move.l	#excep11,linefvec.w		; FA034C  default line-F handler again
	move.w	#$500,palette.w			; FA0354  red screen
	bsr.w	crlf				; FA035A
	bsr.w	dspmsg				; FA035E

; psgint: PSG initialisation (Falcon psgint): volumes 0, ports A/B
; outputs, port B = $C0, port A = $66 (floppies deselected, strobe and
; GPO high, bit 7 = 0).  Then LMC1992 settings through the microwire
; (audio voltone, which busy-waits for the microwire shift to finish)
; and a 100 Hz tone on channel A (period $4E2, volume 15) as a sign of
; life.  Fails silently; a microwire that never completes hangs here.
psgint:
	lea.l	psgsel.w,a0			; FA0362
	lea.l	psgwr.w,a1			; FA0366
	move.b	#8,(a0)				; FA036A  PSG reg 8: channel A volume 0
	move.b	#0,(a1)				; FA036E
	move.b	#9,(a0)				; FA0372  PSG reg 9: channel B volume 0
	move.b	#0,(a1)				; FA0376
	move.b	#$a,(a0)			; FA037A  PSG reg 10: channel C volume 0
	move.b	#0,(a1)				; FA037E
	move.b	#7,(a0)				; FA0382  PSG reg 7: ports A and B output
	move.b	#$c0,(a1)			; FA0386
	move.b	#$f,(a0)			; FA038A  PSG reg 15: port B (printer data) = $C0
	move.b	#$c0,(a1)			; FA038E
	move.b	#$e,(a0)			; FA0392  PSG reg 14: port A = $66
	move.b	#$66,(a1)			; FA0396  floppies deselected, strobe+GPO high, b7 = 0
	move.w	#$e8,d0				; FA039A  LMC1992 master volume 0 dB
	bsr.w	voltone				; FA039E
	move.w	#$154,d0			; FA03A2  LMC1992 left volume 0 dB
	bsr.w	voltone				; FA03A6
	move.w	#$114,d0			; FA03AA  LMC1992 right volume 0 dB
	bsr.w	voltone				; FA03AE
	move.w	#$86,d0				; FA03B2  LMC1992 treble flat
	bsr.w	voltone				; FA03B6
	move.w	#$46,d0				; FA03BA  LMC1992 bass flat
	bsr.w	voltone				; FA03BE
	move.w	#1,d0				; FA03C2  LMC1992 mix: DMA sound + PSG
	bsr.w	voltone				; FA03C6
	moveq	#0,d2				; FA03CA  PSG channel A
	moveq	#4,d7				; FA03CC  coarse period 4
	moveq	#-30,d6				; FA03CE  fine period $E2: period $4E2 = 100 Hz
	bsr.w	nxtsound1			; FA03D0  start the tone

; Bus error check (Falcon "OLD STe TEST").  busvec = be_tst, a6 =
; be_ret, d7 = 0, then word write to address 0.  On the TT $0-$7 is the
; ROM image, so the write must bus-error; be_tst sets d7 = -1 and
; resumes at be_ret.  No bus error -> I7 + red screen (not fatal).
	lea.l	bercvr.l,a5			; FA03D4
	bsr.w	dspmsg				; FA03DA
	movea.l	#be_ret,a6			; FA03DE  resume address after the bus error
	move.l	#be_tst,busvec.w		; FA03E4  bus error handler for the test
	clr.l	d7				; FA03EC  bus error flag
	move.w	d0,0.w				; FA03EE  write to ROM at 0: must bus-error
be_ret:
	nop					; FA03F2
	tst.w	d7				; FA03F4  d7 = -1 if the bus error happened
	bne.s	be_don				; FA03F6
	lea.l	betstm.l,a5			; FA03F8
	bsr.w	dspmsg				; FA03FE
	move.w	#$500,palette.w			; FA0402  red screen (I7)

; be_don: enable interrupts level 5-7 (SR=$2400), SCU masks, wait,
; run the timing test (T, $FA3826), init the ACIAs and go to the menu.
; initflg ($23C) = 0 during the timing test, $EA afterwards.
be_don:
	move.w	#$2400,sr			; FA0408  IPL mask 4: levels 5-7 enabled
	move.b	#$14,sim.l			; FA040C  SCU system mask: HSYNC (2) and VSYNC (4)
	move.b	#$40,svmeim.l			; FA0414  SCU VME mask: bit 6 = MFP (level 6)
	move.b	#2,consol.w			; FA041C  consol: RS232 input disabled
	clr.b	initflg.w			; FA0422  initflg = 0 during the timing test
	move.w	#$12c,d1			; FA0426  301 x wait
wtmsg0x:
	bsr.w	wait				; FA042A
	dbra	d1,wtmsg0x			; FA042E
	bsr.w	timtst				; FA0432  timing test (T)
	move.b	#$ea,initflg.w			; FA0436  initflg = $EA: init complete
	bsr.w	initkey				; FA043C  keyboard and MIDI ACIA init
	bra.w	screen0				; FA0440  main menu

; be_tst: bus-error handler for the address-0 write (also used by
; the timing test, $FA3B56).  Restores the default bus-error vector,
; d7 = -1, sets the frame PC to a6 and clears SSW DF/RC/RB ($CEFF) so the
; faulted cycle is not rerun, then RTE.
be_tst:
	move.l	#excep2,busvec.w		; FA0444
	moveq	#-1,d7				; FA044C  flag: bus error seen
	move.l	a6,2(sp)			; FA044E  resume at a6
	move.w	$a(sp),d0			; FA0452  SSW
	and.w	#$ceff,d0			; FA0456  clear DF, RC, RB: do not rerun the cycle
	move.w	d0,$a(sp)			; FA045A
	rte					; FA045E

; fatal4: no good 1 KB found for the stack.  Console to RS232, MFP
; USART at 9600 bps, print the RAM error records (chkstk) and restart
; the RAM tests at tstdat.
fatal4:
	move.b	#2,consol.w			; FA0460  consol: RS232 input disabled
	moveq	#2,d0				; FA0466  9600 bps
	bsr.w	setbps				; FA0468
	bsr.w	chkstk				; FA046C  print error records (ram module)
	bra.w	tstdat				; FA0470

; fatal0/1/2: data line (I1), disturbance (I2), address check (I3).
; I5 and I8 (sizing) also arrive at fatal.
fatal0:
	movea.l	#datlin,a5			; FA0474
	bra.s	fatal				; FA047A
fatal1:
	movea.l	#unique,a5			; FA047C
	bra.s	fatal				; FA0482
fatal2:
	movea.l	#addchk,a5			; FA0484

; fatal: report a RAM failure without RAM (Falcon fatal).
; in : a5 = message, d0 = data written, d1 = data read, a0 = address
; Programs MFP #1 USART: timer C/D prescale /4, TDDR = 2 (9600 bps),
; UCR = $98 (/16, 8 data, 2 stop, no parity), RX and TX enabled; waits
; 2000 DBRA loops.  Prints message, d0 and d1 in binary (if different),
; the address in hex, then red screen and retest (never returns).
fatal:
	move.l	a0,d5				; FA048A  save failing address
	lea.l	mfp.w,a4			; FA048C
	move.b	#$11,$1c(a4)			; FA0490  TCDCR: timers C/D prescale /4
	move.b	#2,$24(a4)			; FA0496  TDDR = 2: 9600 bps
	move.b	#$98,$28(a4)			; FA049C  UCR: /16, 8 data, 2 stop, no parity
	move.b	#1,$2a(a4)			; FA04A2  RSR: receiver enable
	move.b	#1,$2c(a4)			; FA04A8  TSR: transmitter enable
	move.l	#$7d0,d7			; FA04AE  let the USART settle
wtinit:
	dbra	d7,wtinit			; FA04B4
	lea.l	ptwdat.l,a0			; FA04B8
	bra.w	ptmsg				; FA04BE
ptwdat:
	cmp.w	d0,d1				; FA04C2  equal: skip the data dump
	beq.s	fdsp				; FA04C4
	lea.l	ptcr0.l,a0			; FA04C6
	bra.w	ptdat				; FA04CC
ptcr0:
	lea.l	ptrdat.l,a2			; FA04D0
	moveq	#32,d3				; FA04D6
	bra.w	pout				; FA04D8
ptrdat:
	move.w	d1,d0				; FA04DC
	lea.l	ptcr1.l,a0			; FA04DE
	bra.w	ptdat				; FA04E4
ptcr1:
	lea.l	ptadd.l,a2			; FA04E8
	moveq	#32,d3				; FA04EE
	bra.w	pout				; FA04F0
ptadd:
	move.l	d5,d1				; FA04F4
	beq.s	fdsp				; FA04F6  address 0: skip it
	swap	d2				; FA04F8
	lea.l	ptadd1.l,a1			; FA04FA
	bra.w	pbyt				; FA0500
ptadd1:
	lea.l	fdsp.l,a0			; FA0504
	bra.w	pwrd				; FA050A

; Dead code (also in the Falcon source): "print CR/LF and go fdsp".
ptadd_crlf:
	lea.l	fdsp.l,a0			; FA050E
	bra.s	ptcrlf				; FA0514

; fdsp: red screen, screen base $010000, clear $10000-$17FFF, shift
; d6 left and repeat the RAM tests.  d6 starts at 0, so the retest
; pattern stays 0 forever (same bug in the Falcon source).
fdsp:
	move.w	#$500,palette.w			; FA0516  red screen
	move.b	#1,v_bas_h.w			; FA051C  screen base $010000
	clr.b	v_bas_m.w			; FA0522
	lea.l	$10000.l,a0			; FA0526
	moveq	#0,d0				; FA052C
fdsp1:
	move.w	d0,(a0)+			; FA052E
	cmpa.l	#$18000,a0			; FA0530
	bne.s	fdsp1				; FA0536
	lsl.w	#1,d6				; FA0538  always 0: the retest pattern never changes
	bra.w	tstd6				; FA053A

; ptmsg: send NUL-terminated (a5) to MFP USART; return via jmp (a0).
; Polls TSR bit 7 (buffer empty) with no timeout: a dead USART hangs.
ptmsg:
	move.b	(a5)+,d2			; FA053E
	cmpi.b	#0,d2				; FA0540
	beq.s	ptmsg1				; FA0544
ptmsg2:
	tst.b	$2c(a4)				; FA0546  TSR bit 7: buffer empty
	bpl.s	ptmsg2				; FA054A
	move.b	d2,$2e(a4)			; FA054C  UDR
	bra.s	ptmsg				; FA0550
ptmsg1:
	jmp	(a0)				; FA0552

; ptcrlf: send CR LF to the USART; return via jmp (a0).
ptcrlf:
	tst.b	$2c(a4)				; FA0554  TSR bit 7
	bpl.s	ptcrlf				; FA0558
	move.b	#$d,$2e(a4)			; FA055A  CR
ptcrlf1:
	tst.b	$2c(a4)				; FA0560
	bpl.s	ptcrlf1				; FA0564
	move.b	#$a,$2e(a4)			; FA0566  LF
	jmp	(a0)				; FA056C

; ptdat: send d0.w as 16 binary digits; return via jmp (a0).
ptdat:
	andi.b	#$fe,ccr			; FA056E
	moveq	#15,d2				; FA0572
ptdat1:
	tst.b	$2c(a4)				; FA0574
	bpl.s	ptdat1				; FA0578
	lsl.w	#1,d0				; FA057A
	bcc.s	ptdat2				; FA057C
	move.b	#$31,$2e(a4)			; FA057E  '1'
	bra.s	ptdat3				; FA0584
ptdat2:
	move.b	#$30,$2e(a4)			; FA0586  '0'
ptdat3:
	dbra	d2,ptdat1			; FA058C
	jmp	(a0)				; FA0590

; pwrd: send d1.w as 4 hex digits; return via jmp (a0).
pwrd:
	move.w	d1,d2				; FA0592
	lsr.w	#8,d2				; FA0594
	lea.l	pwrd1.l,a1			; FA0596
	bra.s	pbyt				; FA059C
pwrd1:
	move.w	d1,d2				; FA059E
	lea.l	pwrd2.l,a1			; FA05A0
	bra.s	pbyt				; FA05A6
pwrd2:
	jmp	(a0)				; FA05A8

; pbyt: send d2.b as 2 hex digits; return via jmp (a1).
pbyt:
	move.b	d2,d3				; FA05AA
	lsr.b	#4,d3				; FA05AC
	lea.l	pbyt1.l,a2			; FA05AE
	bra.s	pasc				; FA05B4
pbyt1:
	move.b	d2,d3				; FA05B6
	lea.l	pbyt2.l,a2			; FA05B8
	bra.s	pasc				; FA05BE
pbyt2:
	jmp	(a1)				; FA05C0

; pasc: send nibble d3 as hex ASCII; return via jmp (a2).
pasc:
	andi.b	#$f,d3				; FA05C2
	cmp.b	#9,d3				; FA05C6
	bls.s	pdecml				; FA05CA
	and.w	#7,d3				; FA05CC
	subq.w	#1,d3				; FA05D0
	ori.b	#$40,d3				; FA05D2
pout:
	tst.b	$2c(a4)				; FA05D6  TSR bit 7
	bpl.s	pout				; FA05DA
	move.b	d3,$2e(a4)			; FA05DC  UDR
	jmp	(a2)				; FA05E0
pdecml:
	ori.b	#$30,d3				; FA05E2
	bra.s	pout				; FA05E6

; setout: start MFP #1 timer A as a time-out timer.
; in : d0 = TACR value (prescale/mode), d1 = TADR count
; out: timout ($20E) = 1; the timer A ISR counts it down.
setout:
	lea.l	mfp.w,a0			; FA05E8
	move.b	#0,$18(a0)			; FA05EC  TACR: stop timer A
	move.b	d1,$1e(a0)			; FA05F2  TADR
	move.b	d0,$18(a0)			; FA05F6  TACR: start
	move.b	#1,timout.w			; FA05FA  timout = 1
	rts					; FA0600

; setdsp: set up the display (Falcon setdsp).
; Sync mode := 1, screen base $010000, wait until the video address
; counter reads $010000 (start of frame), then pick the mode from
; MFP GPIP bit 7 (0 = mono monitor): ST high, else ST medium with
; colour 3 = $666.  Background colour 0 = $003.  Falls into rsinit.
; The counter wait has no timeout: dead video hangs here.
setdsp:
	move.b	#1,synmod24.l			; FA0602  $FF820A sync mode := 1
	movea.l	#v_base24,a2			; FA060A
	move.b	#1,1(a2)			; FA0610  video base high = $01
	clr.b	3(a2)				; FA0616  video base mid = $00: screen at $010000
wtvb:
	cmpi.b	#1,5(a2)			; FA061A  video counter high = $01?
	bne.s	wtvb				; FA0620
wtvb1:
	cmpi.b	#0,7(a2)			; FA0622  video counter mid = $00?
	bne.s	wtvb1				; FA0628
wtvb2:
	cmpi.b	#0,9(a2)			; FA062A  video counter low = $00? (frame start)
	bne.s	wtvb2				; FA0630
	lea.l	mfp.w,a0			; FA0632
	lea.l	palette.w,a1			; FA0636
	btst	#7,0(a0)			; FA063A  GPIP bit 7: 0 = mono monitor
	bne.s	setdsp1				; FA0640
	move.b	#2,$60(a2)			; FA0642  ST shift mode 2: high res
	move.b	#2,$60(a2)			; FA0648  (written twice)
	bra.s	setdsp2				; FA064E
setdsp1:
	move.b	#1,$60(a2)			; FA0650  ST shift mode 1: medium res
	move.b	#1,$62(a2)			; FA0656  TT shift mode high byte = 1: ST medium
	move.w	#$666,6(a1)			; FA065C  colour 3 = $666 (text)
setdsp2:
	move.w	#3,(a1)				; FA0662  colour 0 = $003 (dark blue background)

; rsinit: set the MFP USART to the rate in rsrate ($232).
rsinit:
	move.w	rsrate.w,d0			; FA0666

; setbps: program MFP #1 USART (Falcon setbps).
; in : d0 = timer D data (1,2,4..64 = 19200,9600,..300 bps)
; Timer C/D prescale /4, UCR $98, RX/TX enable, read UDR, then wait.
setbps:
	lea.l	mfp.w,a0			; FA066A
	move.b	#$11,$1c(a0)			; FA066E  TCDCR: timers C/D prescale /4
	move.b	d0,$24(a0)			; FA0674  TDDR: baud rate divisor
	move.b	#$98,$28(a0)			; FA0678  UCR: /16, 8 data, 2 stop, no parity
	move.b	#1,$2a(a0)			; FA067E  RSR: receiver enable
	move.b	#1,$2c(a0)			; FA0684  TSR: transmitter enable
	move.b	$2e(a0),d0			; FA068A  read UDR to clear it
	bsr.w	wait				; FA068E
	rts					; FA0692

; initmfp2: clear MFP #2 ($FFFFFA81) interrupt registers, AER, DDR,
; GPIP; VR = $58 (vectors $140-$17C, software end-of-interrupt).
initmfp2:
	movea.l	#mfp2,a0			; FA0694
	move.b	#$58,d0				; FA069A  VR: vectors $140-$17C, software EOI
	bra.s	intmfp				; FA069E

; initmfp: clear MFP #1 ($FFFFFA01) interrupt registers, AER, DDR,
; GPIP; VR = $48 (vectors $100-$13C, software end-of-interrupt).
initmfp:
	movea.l	#mfp,a0				; FA06A0
	move.b	#$48,d0				; FA06A6  VR: vectors $100-$13C, software EOI
intmfp:
	clr.b	$12(a0)				; FA06AA  IMRA
	clr.b	$14(a0)				; FA06AE  IMRB
	clr.b	6(a0)				; FA06B2  IERA
	clr.b	8(a0)				; FA06B6  IERB
	clr.b	$a(a0)				; FA06BA  IPRA
	clr.b	$c(a0)				; FA06BE  IPRB
	clr.b	$e(a0)				; FA06C2  ISRA
	clr.b	$10(a0)				; FA06C6  ISRB
	clr.b	2(a0)				; FA06CA  AER: all falling edge
	clr.b	4(a0)				; FA06CE  DDR: all inputs
	clr.b	0(a0)				; FA06D2  GPIP
	move.b	d0,$16(a0)			; FA06D6  VR
	rts					; FA06DA

; disint2/disint: disable MFP #2 / MFP #1 interrupt channel d0 (0-15):
; clear its IMR, IER, IPR and ISR bits with SR=$2700.
disint2:
	movem.l	d0-d1/a0-a1,-(sp)		; FA06DC
	movea.l	#mfp2,a0			; FA06E0
	bra.s	disint0				; FA06E6
disint:
	movem.l	d0-d1/a0-a1,-(sp)		; FA06E8
	movea.l	#mfp,a0				; FA06EC
disint0:
	move.w	sr,-(sp)			; FA06F2
	move.w	#$2700,sr			; FA06F4
	lea.l	$12(a0),a1			; FA06F8  IMRx
	bsr.w	bselect				; FA06FC
	bclr	d1,(a1)				; FA0700
	lea.l	6(a0),a1			; FA0702  IERx
	bsr.w	bselect				; FA0706
	bclr	d1,(a1)				; FA070A
	lea.l	$a(a0),a1			; FA070C  IPRx
	bsr.w	bselect				; FA0710
	bclr	d1,(a1)				; FA0714
	lea.l	$e(a0),a1			; FA0716  ISRx
	bsr.w	bselect				; FA071A
	bclr	d1,(a1)				; FA071E
	move.w	(sp)+,sr			; FA0720
	movem.l	(sp)+,d0-d1/a0-a1		; FA0722
	rts					; FA0726

; enabint2/enabint: enable MFP #2 / MFP #1 interrupt channel d0:
; set its IER and IMR bits with SR=$2700.
enabint2:
	movem.l	d0-d1/a0-a1,-(sp)		; FA0728
	movea.l	#mfp2,a0			; FA072C
	bra.s	enabin0				; FA0732
enabint:
	movem.l	d0-d1/a0-a1,-(sp)		; FA0734
	movea.l	#mfp,a0				; FA0738
enabin0:
	move.w	sr,-(sp)			; FA073E
	move.w	#$2700,sr			; FA0740
	lea.l	6(a0),a1			; FA0744  IERx
	bsr.w	bselect				; FA0748
	bset	d1,(a1)				; FA074C
	lea.l	$12(a0),a1			; FA074E  IMRx
	bsr.w	bselect				; FA0752
	bset	d1,(a1)				; FA0756
	move.w	(sp)+,sr			; FA0758
	movem.l	(sp)+,d0-d1/a0-a1		; FA075A
	rts					; FA075E

; initint: install a2 as the MFP #1 vector for channel d0
; ($100 + 4*d0), disabling the channel first and enabling it after.
initint:
	movem.l	d0-d2/a0-a3,-(sp)		; FA0760
	bsr.s	disint				; FA0764
	move.l	d0,d2				; FA0766
	asl.w	#2,d2				; FA0768
	addi.l	#$100,d2			; FA076A  vector = $100 + 4 * channel
	movea.l	d2,a3				; FA0770
	move.l	a2,(a3)				; FA0772
	bsr.s	enabint				; FA0774
	movem.l	(sp)+,d0-d2/a0-a3		; FA0776
	rts					; FA077A

; bselect: d0 = MFP channel 0-15, a1 -> "A" register of a pair.
; out: d1 = bit number, a1 advanced by 2 for channels 0-7 (B reg).
bselect:
	move.b	d0,d1				; FA077C
	cmp.b	#8,d0				; FA077E
	blt.s	bselect1			; FA0782
	subq.w	#8,d1				; FA0784
bselect1:
	cmp.b	#8,d0				; FA0786
	bge.s	bselect2			; FA078A
	addq.w	#2,a1				; FA078C
bselect2:
	rts					; FA078E

; initkey: keyboard software/hardware init (Falcon initkey).
; consol, kbshift, kstate, kindex := 0; copy kinit to kbufrec ($466);
; break-code queue $48C-$493; vkbderr ($494) = aciaexit.  Master-reset
; MIDI and keyboard ACIAs, keyboard ACIA control = $96 (/64, 8N1, RTS
; low, RX interrupt on), then MFP #1 channel 6 vector = midikey.
initkey:
	clr.b	consol.w			; FA0790  consol = 0
	clr.b	kbshift.w			; FA0794  kbshift = 0
	clr.b	kstate.w			; FA0798  kstate = 0
	clr.b	kindex.w			; FA079C  kindex = 0
	movea.l	#$466,a0			; FA07A0  kbufrec
	movea.l	#kinit,a1			; FA07A6
	moveq	#29,d0				; FA07AC  30 bytes
	bsr.w	lbmove				; FA07AE
	move.l	#$48c,brkptrh.w			; FA07B2  brkptrh = start of break-code queue
	move.l	#$48c,brkptrt.w			; FA07BA  brkptrt
	move.l	#aciaexit,vkbderr.w		; FA07C2  vkbderr = aciaexit
	bsr.w	midiptr				; FA07CA  a1 = MIDI ACIA
	move.b	#3,0(a1)			; FA07CE  MIDI ACIA master reset
	bsr.w	ikbdptr				; FA07D4  a1 = keyboard ACIA
	move.b	#3,0(a1)			; FA07D8  keyboard ACIA master reset
	move.b	#$96,0(a1)			; FA07DE  /64, 8N1, RTS low, RX int on
	moveq	#6,d0				; FA07E4  MFP channel 6: ACIA interrupt
	movea.l	#midikey,a2			; FA07E6  midikey
	bsr.w	initint				; FA07EC
	rts					; FA07F0

; kinit: two 15-word I/O records copied to $466 (kbufrec):
; keyboard buffer $3E6 size $40, head 0, tail 0, low $10, high $30;
; second record buffer $426 size $40 ... (Falcon kobuffer).
kinit:
	dc.w	$0000,$03e6,$0040,$0000,$0000,$0010,$0030,$0000 ; FA07F2
	dc.w	$0426,$0040,$0000,$0000,$0010,$0030,$0000

; wait: fixed software delay, 1000 x (SUBQ.L / BNE).  Not calibrated
; to CPU speed or cache state (Falcon WAIT.S checks the clock).  With
; caches off and code in cartridge ROM it is a few hundred us on a TT.
wait:
	move.l	d0,-(sp)			; FA0810
	move.l	#$3e8,d0			; FA0812  1000 loops
wait1:
	subq.l	#1,d0				; FA0818
	bne.s	wait1				; FA081A
	move.l	(sp)+,d0			; FA081C
	rts					; FA081E

; lbmove: copy d0+1 bytes from (a1)+ to (a0)+.
lbmove:
	move.b	(a1)+,(a0)+			; FA0820
	dbra	d0,lbmove			; FA0822
	rts					; FA0826

	.data			; $FAB000-$FAB130
datlin:
	dc.b	$d,$a,'I1 RAM/data line error ',0 ; FAB000
unique:
	dc.b	$d,$a,'I2 RAM disturbance   ',0	; FAB01A
addchk:
	dc.b	$d,$a,'I3 RAM address check ',0	; FAB032
ramszer:
	dc.b	$d,$a,'I5 Ram sizing error',$d,$a,0 ; FAB04A
hellomsg:
	dc.b	$d,$a,'Hello World',0		; FAB062
stszmsg:
	dc.b	$d,$a,'ST RAM size checked',0	; FAB070
vmelkmsg:
	dc.b	$d,$a,'Looking for VME RAM',0	; FAB086
vmenfmsg:
	dc.b	$d,$a,'VME RAM not found',0	; FAB09C
fpumsg:
	dc.b	$d,$a,'Looking for FPU',0	; FAB0B0
fpuerrmsg:
	dc.b	$d,$a,'EF FPU not found',0	; FAB0C2
bercvr:
	dc.b	$d,$a,'Checking Bus error handling',0 ; FAB0D5
betstm:
	dc.b	$d,$a,'I7 Bus error not detected',$d,$a,0 ; FAB0F3
bszerm:
	dc.b	$d,$a,'I8 Bus error sizing memory',$d,$a,0 ; FAB111

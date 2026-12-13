;----------------------------------------------------------------------------
; hdr.s : included by every module
;
; Build switches (pass with -D):
;   BCH2016 = 0  Atari Rev 1.5 (OCT 18 1991)
;           = 1  Black Cat Hardware 2016 Rev 1.6 (TT RAM sizing patch)
;   SINGLE  = 0  each module assembled to its own object
;           = 1  all modules assembled as one unit through ttdiag.s,
;                which includes the equates itself
;----------------------------------------------------------------------------
	.if	SINGLE=0
	.include	"hardware.s"
	.include	"var.s"
	.endif

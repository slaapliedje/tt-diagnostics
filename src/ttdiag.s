;----------------------------------------------------------------------------
; ttdiag.s : single-unit build of the whole cartridge
;
; Assemble with -DSINGLE=1 -DBCH2016=0 (Rev 1.5) or -DBCH2016=1 (Rev 1.6)
; to one object, then link text at $FA0000 and data at $FAB000.  Each
; module can also be assembled on its own with -DSINGLE=0.
;----------------------------------------------------------------------------
	.include	"hardware.s"
	.include	"var.s"

	.include	"init.s"
	.include	"menu.s"
	.include	"excep.s"
	.include	"wr.s"
	.include	"ram.s"
	.include	"rom.s"
	.include	"color.s"
	.include	"keybd.s"
	.include	"midi.s"
	.include	"serial.s"
	.include	"audio.s"
	.include	"timer.s"
	.include	"dma.s"
	.include	"joy.s"
	.include	"hires.s"
	.include	"rtc.s"
	.include	"console.s"
	.include	"scsi.s"
	.include	"hflop.s"
	.include	"scc.s"
	.include	"vme.s"
	.include	"fonts.s"
	.include	"bch2016.s"
	.end

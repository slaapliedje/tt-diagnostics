# tools/notes/dma.py - D: ACSI/floppy DMA port test
# Falcon equivalent: DMA.S (dmatst; disabled on the Falcon, live on the TT).

MODULE_DOC = {"dma": """
D: DMA port test using Atari's ACSI loop-back test jig ("Drake's test
jig").  Entered from the menu ('D') and the cartridge jump table
$FA002E.  Falcon equivalent: DMA.S dmatst (identical code, but under
'.if 0' on the Falcon, which has no ACSI).
The jig must accept a write of N sectors (data from RAM by DMA) and
return the same bytes on the following read.  Command byte sent to the
ACSI bus: ((N-1) << 6) | $10 (write) or | $08 (read); no device id.
1. One sector from $1000 (buffer filled with the low word of each
   address), read back to $1800, compare.
2. For each address in dmatbl ($1000 ... $F0000, 19 entries) below the
   top of ST RAM: 4 sectors written from it, read back 2 KB higher,
   compare.
Per transfer: completion = MFP GPIP5 low within 500 polls (D0), the DMA
address counter must equal start + N*512 (D1), DMA status bits 2-0 must
read %001 (D3).  Compare error D2.  First error ends the test (red).
"""}

NAMES = {
    0xFA3D5C: "dmatst",
    0xFA3D90: "dmafill",
    0xFA3DDC: "dmalp",
    0xFA3DFE: "dmabuf",
    0xFA3E50: "dmapas",
    0xFA3E56: "dmaend",
    0xFA3E5C: "dmafal",
    0xFA3E6A: "dmaxfer",
    0xFA3EBE: "dmawr",
    0xFA3EDE: "dmawt",
    0xFA3EE2: "xferpol",
    0xFA3F2C: "dmastat",
    0xFA3F48: "xferts",
    0xFA3F52: "dtime",
    0xFA3F64: "cmpbuf",
    0xFA3F7E: "cmbf1",
    0xFA3F88: "cmbf2",
    0xFACEA2: "dmatbl",
    0xFACEEE: "dmamsg",
    0xFACEFE: "dtimout",
    0xFACF10: "dcnter",
    0xFACF25: "ddataer",
    0xFACF3C: "dnoresp",
}

BLOCKS = {
    0xFA3D5C: """dmatst: D - ACSI DMA port test with loop-back jig (Falcon DMA.S).
out: erflg0 bit0 time-out, 1 count, 2 status, 7 data mismatch
Pass/Fail via dsppf; fail sets the palette red.""",
    0xFA3DDC: """dmalp: 4-sector write/read at each dmatbl address until the address
reaches the top of ST RAM ($204, signed compare) or the table ends.""",
    0xFA3E6A: """dmaxfer: one ACSI DMA transfer (Falcon dmaxfer).
in : ddbuf ($522) = buffer, dsect ($520) = sectors, dcmd ($526) = $10
     write / $08 read
DMA address written low, mid, high ($FF860D, $FF860B, $FF8609).
Mode-register sequences ("do not toggle bit 8 or chip gets reset"):
 read : $190, $90 (clear FIFO, select sector count), count -> $FF8604,
        $88 (ACSI, A1 low), read $FF8604, command -> $FF8604, $08
 write: $90, $190, count, $188, read $FF8604, command, $108
Wait: up to 500 polls of MFP GPIP bit 5 (FDC/ACSI interrupt, active
low); each poll is subq+beq+btst of $FFFFFA01+bne.  Then the address
counter must equal start + dsect*512 and status ($FF8606) bits 2-0
must be %001 (bit 0 = 1: no DMA error, bit 1 = 0: sector count
zero, bit 2 = 0: DRQ inactive).  Finally $88 and a read of $FF8604
clear the ACSI interrupt.""",
    0xFA3F64: """cmpbuf: compare dsect*512 bytes at ddbuf with ddbuf-$800.
Mismatch: erflg0 bit 7, 'D2 DMA data mismatch'.""",
}

COMMENTS = {
    0xFA3D62: "dsptst: 'DMA Port Test'",
    0xFA3D66: "DMA mode $80: select 1772 status register",
    0xFA3D6E: "read 1772 status: clear pending FDC IRQ",
    0xFA3D72: "PSG register 14: port A",
    0xFA3D78: "$27: drives deselected, strobe high",
    0xFA3D7E: "first table entry: $1000",
    0xFA3D86: "1 sector",
    0xFA3D90: "fill: each word = its address low word",
    0xFA3D98: "dsect = 1",
    0xFA3D9E: "dcmd = $10: write to the jig",
    0xFA3DB0: "read buffer = write buffer + 2 KB",
    0xFA3DB8: "dcmd = $08: read from the jig",
    0xFA3DCA: "compare read with written data",
    0xFA3DEC: "stop at top of ST RAM",
    0xFA3DF8: "4 sectors = 2 KB",
    0xFA3E06: "dsect = 4",
    0xFA3E48: "19 entries",
    0xFA3E5C: "red background",
    0xFA3E6E: "DMA address low",
    0xFA3E74: "DMA address mid",
    0xFA3E7A: "DMA address high",
    0xFA3E84: "(count-1) << 6 | command",
    0xFA3E94: "read or write?",
    0xFA3E9C: "mode $190: write dir, sector count reg",
    0xFA3EA0: "mode $090: read dir (toggle clears FIFO)",
    0xFA3EA6: "sector count",
    0xFA3EAC: "mode $088: ACSI, A1 low",
    0xFA3EB2: "read: reset HDC interrupt",
    0xFA3EB4: "command byte to the jig",
    0xFA3EB8: "mode $008: DMA read from ACSI",
    0xFA3EBE: "mode $090",
    0xFA3EC2: "mode $190 (toggle clears FIFO)",
    0xFA3EC8: "sector count",
    0xFA3ECE: "mode $188: write dir, ACSI, A1 low",
    0xFA3ED4: "read: reset HDC interrupt",
    0xFA3ED6: "command byte to the jig",
    0xFA3EDA: "mode $108: DMA write to ACSI",
    0xFA3EDE: "time-out: 500 polls",
    0xFA3EE8: "GPIP5 = 0: ACSI/FDC interrupt (done)",
    0xFA3EF6: "expected end = start + count * 512",
    0xFA3F02: "read DMA address low",
    0xFA3F08: "read DMA address mid",
    0xFA3F0E: "read DMA address high",
    0xFA3F14: "address counter must match",
    0xFA3F1C: "erflg0 bit 1: count error",
    0xFA3F2C: "DMA status",
    0xFA3F32: "bits 2-0 must be %001",
    0xFA3F38: "erflg0 bit 2: not responding",
    0xFA3F48: "mode $088: select ACSI",
    0xFA3F4E: "read: reset HDC interrupt",
    0xFA3F52: "erflg0 bit 0: time-out",
    0xFA3F6A: "write buffer = read buffer - 2 KB",
    0xFA3F88: "erflg0 bit 7: data mismatch",
}

VARS = {
    0x0520: ("dsect", "w", "DMA test: sector count"),
    0x0522: ("ddbuf", "l", "DMA test: buffer address"),
    0x0523: ("ddbuf_h", "b", "ddbuf bits 23-16"),
    0x0524: ("ddbuf_m", "b", "ddbuf bits 15-8"),
    0x0525: ("ddbuf_l", "b", "ddbuf bits 7-0"),
    0x0526: ("dcmd", "b", "DMA test: command $10 write / $08 read"),
    0x0527: ("dmamem", "b", "DMA test: dmatbl index (x4)"),
}

SHARED_VARS = {
    0x07F4: ("tmpdma", "l", "DMA address read back (dma, hflop)"),
    0x0204: ("topram", "l", "top of ST RAM"),
}

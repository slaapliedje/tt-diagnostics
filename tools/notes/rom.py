# tools/notes/rom.py - O: OS ROM checksum/CRC, version and country
# Falcon equivalent: ROM.S (romtst); TT version handles 4 ROM chips.

MODULE_DOC = {"rom": """
O: OS ROM checksum/CRC test.  Falcon equivalent: ROM.S romtst (TT
version works on 4 byte-wide ROMs u601-u604 instead of 2).
 1. Print 'Version m.n ' from $E00002 and the country name from
    $E0001C bits 1-4.  (PAL/NTSC strings exist but are not printed.)
 2. Size: compare longs at $E00000 and $E40000 (see romtst: the loop
    count is wrongly the country table offset).  Equal -> 256K TOS
    (romchk256), else 512K TOS (romchk512).
 3. Per chip k = 0..3 (u601..u604, byte lane = address mod 4):
    checksum = 16-bit sum of all its bytes (display only);
    CRC = CRC-16/XMODEM (poly $1021, init 0, no reflection, no final
    XOR, table crctab) over all but its last two bytes.
 4. Stored CRC of chip k = its last two bytes (high, low), i.e. bytes
    at $E3FFF8+k / $E3FFFC+k (256K) or $E7FFF8+k / $E7FFFC+k (512K).
    Mismatch -> 'CRC mismatch in u60n <stored CRC>', erflg1 bit 1, Fail.
"""}

NAMES = {
    0xFA1EF0: "romtst",
    0xFA1F16: "romcmp",
    0xFA1F26: "isrom512",
    0xFA1F2E: "romchk256",
    0xFA200A: "trom1",
    0xFA2032: "trom2",
    0xFA205A: "trom3",
    0xFA2082: "trom4",
    0xFA2090: "romchk512",
    0xFA216C: "trom5",
    0xFA2194: "trom6",
    0xFA21BC: "trom7",
    0xFA21E4: "trom8",
    0xFA21F2: "romend",
    0xFA2200: "romfal",
    0xFA220C: "rend",
    0xFA2212: "dspvers",
    0xFA2260: "d_dsp",
    0xFA2292: "chksum",
    0xFA229C: "chksm1",
    0xFA22B6: "getcrc",
    0xFA22C6: "crclp",
    # data
    0xFABDCC: "crctab",
    0xFABFCC: "langtb",
    0xFAC00C: "tcsmsg",
    0xFAC024: "vermsg",
    0xFAC02D: "csmsg",
    0xFAC05E: "romcs",
    0xFAC078: "romcrc",
    0xFAC092: "crcerr",
    0xFAC0AA: "crcer1",
    0xFAC0AD: "crcer2",
    0xFAC0B6: "crcer3",
    0xFAC0C0: "crcer4",
    0xFAC0CB: "palmsg",
    0xFAC0D1: "ntscms",
    0xFAC0D8: "usamsg",
    0xFAC0DD: "germsg",
    0xFAC0E5: "framsg",
    0xFAC0ED: "ukmsg",
    0xFAC0F1: "spnmsg",
    0xFAC0FA: "itlmsg",
    0xFAC103: "swdmsg",
    0xFAC10C: "swfmsg",
    0xFAC11A: "swgmsg",
    0xFAC128: "trkmsg",
    0xFAC131: "finmsg",
    0xFAC13A: "normsg",
    0xFAC145: "denmsg",
    0xFAC14D: "arbmsg",
    0xFAC155: "holmsg",
    0xFAC15C: "unasgn",
    0xFAC175: "future",
}

# The CRC table is 256 words (CRC-16 poly $1021); show it as words.
DATA = {
    (0xFABDCC, 0xFABFCC): "words",
}

BLOCKS = {
    0xFA1EF0: """romtst: O - OS ROM checksum/CRC test (menu entry)
out: erflg1 ($4A7) bit 1 set on a CRC mismatch; Pass/Fail displayed
Falcon ROM.S romtst.  Only reads the OS ROM at $E00000-$E7FFFF (byte
and long reads); the ROM must not bus-error anywhere in the range
used (256K: $E00000-$E3FFFF, 512K: $E00000-$E7FFFF).""",
    0xFA1F06: """Size check: compare $E00000.. with $E40000.. (longs).  BUG: d0 is
still the country-table offset from dspvers (country*4), so only
country*4+1 longs are compared (1 long for USA).  Equal -> 256K ROM
mirrored at $E40000; different -> 512K ROM (TT TOS 3.0x).""",
    0xFA1F2E: """romchk256: checksums and CRCs for a 256K TOS (4 x 64K chips)
Per chip: checksum over $10000 bytes, CRC over $FFFE bytes, stored CRC
in the chip's last 2 bytes ($E3FFF8+k = high, $E3FFFC+k = low).
out: erflg1 = d6 (bit 1 set on any mismatch)""",
    0xFA1FAE: """Stored CRCs: d1..d4 = (byte $E3FFF8+k << 8) | byte $E3FFFC+k for
chips k = 0..3.  Compared with the calculated CRCs saved on the stack;
on a mismatch the STORED value is printed (reverse video).""",
    0xFA2090: """romchk512: checksums and CRCs for a 512K TOS (4 x 128K chips)
As romchk256 with $20000 bytes per chip, CRC over $1FFFE bytes, stored
CRC at $E7FFF8+k (high) / $E7FFFC+k (low).""",
    0xFA21F2: """romend: Pass unless erflg1 is non-zero; Fail sets a red screen.""",
    0xFA2212: """dspvers: print 'Version m.n ' and the country name
Version: low nibbles of the two bytes of $E00002 ($0306 -> '3.6'; the
middle digit is dropped).  Country: $E0001C & $1E (bits 1-4 = country
code), *2 = offset into langtb.  out: d0 = that offset (used by romtst).""",
    0xFA2260: """d_dsp: print d1,d2,d3,d4 as hex words separated by tabs, CR/LF""",
    0xFA2290: """Unreachable 'rts' ($4E75) between d_dsp and chksum, decoded as
data ('Nu').""",
    0xFA2292: """chksum: byte checksums of the four ROM chips
in : a0 = ROM start, d5 = bytes per chip
out: d1..d4 = 16-bit sums of bytes at a0+4n+0 .. a0+4n+3""",
    0xFA22B6: """getcrc: CRC-16/XMODEM of one ROM chip (every 4th byte)
in : a0 = first byte of the chip's lane, d2 = byte count
out: d0 = CRC (poly $1021, init 0, MSB first, table driven)
  crc = (crc << 8) ^ crctab[(crc >> 8) ^ byte]""",
}

COMMENTS = {
    0xFA1EF6: "dsptst: title",
    0xFA1EFA: "clear erflg0",
    0xFA1EFE: "clear erflg1",
    0xFA1F02: "version and country; returns d0 = country*4",
    0xFA1F06: "OS ROM base",
    0xFA1F0E: "256K",
    0xFA1F16: "compare ROM with its 256K mirror",
    0xFA1F1C: "d0 = country*4 (bug: should be a fixed count)",
    0xFA1F20: "same: 256K ROM",
    0xFA1F26: "different: 512K ROM",
    0xFA1F34: "64K bytes per chip",
    0xFA1F3A: "checksums -> d1..d4",
    0xFA1F42: "column header u601..u604",
    0xFA1F4C: "'Calculated ROM checksums'",
    0xFA1F5A: "print d1..d4",
    0xFA1F5E: "u601 lane (address mod 4 = 0)",
    0xFA1F64: "CRC over all but the last 2 bytes",
    0xFA1F70: "u602 lane",
    0xFA1F7C: "u603 lane",
    0xFA1F88: "u604 lane",
    0xFA1F94: "'Calculated ROM CRCs'",
    0xFA1FAA: "keep calculated CRCs on the stack",
    0xFA1FB4: "last 8 bytes of the 256K ROM",
    0xFA1FBA: "u601 stored CRC high",
    0xFA1FBE: "u601 stored CRC low",
    0xFA1FC2: "u602 high",
    0xFA1FC8: "u602 low",
    0xFA1FCC: "u603 high",
    0xFA1FD2: "u603 low",
    0xFA1FD6: "u604 high",
    0xFA1FDC: "u604 low",
    0xFA1FE0: "escp: reverse video for errors",
    0xFA1FE6: "u601 CRC ok?",
    0xFA1FEA: "flag CRC error",
    0xFA2002: "dspwrd: stored CRC",
    0xFA200A: "u602 CRC ok?",
    0xFA2032: "u603 CRC ok?",
    0xFA205A: "u604 CRC ok?",
    0xFA2082: "escq: reverse video off",
    0xFA208A: "erflg1",
    0xFA2096: "128K bytes per chip",
    0xFA20C6: "CRC over all but the last 2 bytes",
    0xFA2116: "last 8 bytes of the 512K ROM",
    0xFA2148: "u601 CRC ok?",
    0xFA216C: "u602 CRC ok?",
    0xFA2194: "u603 CRC ok?",
    0xFA21BC: "u604 CRC ok?",
    0xFA21EC: "erflg1",
    0xFA21F2: "any CRC error?",
    0xFA2206: "red background",
    0xFA220C: "dsppf: Pass/Fail",
    0xFA221C: "TOS version word, major in high byte",
    0xFA2224: "print low nibble as hex digit",
    0xFA222C: "ascii_out '.'",
    0xFA2236: "print low nibble of minor",
    0xFA2244: "OS configuration word",
    0xFA224A: "bits 1-4: country code * 2",
    0xFA224E: "long-word table offset",
    0xFA2268: "tab",
    0xFA2286: "crlf",
    0xFA229C: "lane 0 (u601)",
    0xFA22A0: "lane 1 (u602)",
    0xFA22A4: "lane 2 (u603)",
    0xFA22A8: "lane 3 (u604)",
    0xFA22C6: "d1 = crc",
    0xFA22C8: "crc << 8",
    0xFA22CA: "crc >> 8",
    0xFA22CC: "ROM byte",
    0xFA22CE: "next byte of the same chip",
    0xFA22D4: "index = (crc >> 8) ^ byte",
    0xFA22D8: "crctab[index]",
    0xFA22DC: "crc = (crc << 8) ^ crctab[index]",
}

SHARED_VARS = {
    0x04A6: ("erflg0", "b", "test error flags 0"),
    0x04A7: ("erflg1", "b", "test error flags 1"),
}

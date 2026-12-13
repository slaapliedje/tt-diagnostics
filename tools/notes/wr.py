# tools/notes/wr.py - E: examine/modify memory (group A, "core")
# Falcon equivalent: WR.S (wrmem), almost line for line.

MODULE_DOC = {"wr": """
E key at the menu prompt (immediate, no RETURN): Write/Read Memory
Utility.  Prompt ">", one command line (up to 32 chars, RETURN):
  W addr[,addr2]=data   write; 1-2 hex digits = byte, 3-4 = word,
                        fills addr..addr2 (default addr2 = addr+1)
  R addr[ addr2]        read and dump bytes, 16 per line, the address
                        printed at every 256-byte boundary
  RW addr               read one word
  ?                     help, ESC = back to the menu
Any delimiter (space, comma) separates addresses.  Addresses are up to
8 hex digits (help says 1-6) and are used as full 32-bit addresses.
A key during a long R/W stops it (ESC = prompt, other = continue).
While active, wrflg ($288) = $FF: a bus or address error (excep2/3)
prints "EB Bus Error"/"EA Address Error" with access address and PC and
comes back to the prompt instead of rerunning the cycle.  The header
warns that byte access to a word-only register bus-errors.
"""}

NAMES = {
    0xFA1622: "wrmem",
    0xFA1630: "comlin",
    0xFA1648: "comln1",
    0xFA166C: "badcmd0",
    0xFA1672: "badcmd",
    0xFA167C: "badcmd1",
    0xFA1684: "badcmd2",
    0xFA168C: "badcmd3",
    0xFA1694: "comx",
    0xFA169A: "wrtlin",
    0xFA16C6: "wrtln1",
    0xFA16D0: "wrtl1",
    0xFA16DA: "wrtl2",
    0xFA16DC: "wrtl3",
    0xFA16FA: "rdlin",
    0xFA1704: "rdln1",
    0xFA1724: "rdlinb",
    0xFA1734: "rdlin0",
    0xFA1738: "rdlin1",
    0xFA173E: "rd16",
    0xFA1752: "rd16a",
    0xFA1760: "rd16b",
    0xFA1766: "rd16c",
    0xFA1786: "rdlin2",
    0xFA178E: "rdkey",
    0xFA17AC: "comhelp",
    0xFA17BE: "getcmd",
    0xFA17C4: "getcd0",
    0xFA17D2: "getcm0",
    0xFA17E0: "getcm1",
    0xFA17F6: "getcm2",
    0xFA1816: "getcm4",
    0xFA181A: "getcm6",
    0xFA1836: "getcm7",
    0xFA1838: "getadd",
    0xFA1846: "getad1",
    0xFA1850: "getad2",
    0xFA1858: "gadd1",
    0xFA1862: "gadder",
    0xFA1866: "getnum",
    0xFA186A: "gtnum1",
    0xFA187A: "gtnum2",
    0xFA1882: "gtnum3",
    0xFA1886: "hexchr",
    0xFA189A: "hexch2",
    0xFA18B6: "hexch1",
    # data
    0xFABA1E: "cmdhdr",
    0xFABB0D: "prompt",
    0xFABB11: "badcom0",
    0xFABB37: "badcom1",
    0xFABB50: "badcom2",
    0xFABB6A: "badcom3",
    0xFABB8A: "chelpm",
}

BLOCKS = {
    0xFA1622: """wrmem: E - examine/modify memory (Falcon wrmem).  Returns to the menu
on ESC.  Header text printed with dspmsg (Falcon uses dspinv).""",
    0xFA1630: """comlin: prompt and command loop; also the resume address used by
the bus/address error handler while wrflg is set.""",
    0xFA169A: """wrtlin: W addr[,addr2]=data.  Writes byte or word (by digit count)
to every location addr..addr2 inclusive.  A word write to an odd
address gives an address error (back to the prompt).  A key stops it.""",
    0xFA16FA: """rdlin: R addr[ addr2] (bytes) or RW addr (one word).  Prints 16
items per line; a key pauses (ESC = prompt).""",
    0xFA17BE: """getcmd: read a line into keybuf ($23D) (Falcon getcmd).
ESC returns at once; BS deletes; after RETURN from the keyboard it
waits for the RETURN/ENTER break code.  out: a4 = end of input.""",
    0xFA1838: """getadd: parse a hex address from (a2)+.  The first character is
skipped if it is not a hex digit.
out: a0 = address, d0 = delimiter, d7 = 0 / Z set if ok, -1 if none.""",
    0xFA1866: """getnum: parse hex data from (a2)+.
out: d1 = value, d3 = digit count (>2 = word), d7 = 0 ok / -1 none.""",
    0xFA1886: """hexchr: d0 = ASCII '0'-'9'/'A'-'F' -> nibble, d7 = 0; else d7 = -1.
The two ANDI.B #$0F are encoded with $FF0F immediates (source wrote
#$ffffff0f), hence the dc.w lines.""",
}

COMMENTS = {
    0xFA1622: "clear screen",
    0xFA163A: "read a command line",
    0xFA1642: "wrflg: bus/address errors return here",
    0xFA164E: "ESC",
    0xFA1654: "'?'",
    0xFA165C: "'W'",
    0xFA1662: "'R'",
    0xFA1694: "wrflg = 0",
    0xFA16A0: "addr1",
    0xFA16A4: "addr2 = addr1 + 1 by default",
    0xFA16B0: "'=': data follows",
    0xFA16C0: "'=' must follow the end address",
    0xFA16D0: "more than 2 digits: word",
    0xFA16D6: "byte write",
    0xFA16DA: "word write (odd address -> address error)",
    0xFA16DC: "key in the keyboard buffer?",
    0xFA16E6: "byte at the RS232 port?",
    0xFA16FC: "'RW': word read",
    0xFA1724: "more in the buffer: end address",
    0xFA1738: "16 per line",
    0xFA1740: "256-byte boundary: print the address",
    0xFA1758: "word read",
    0xFA1760: "byte read",
    0xFA176A: "past addr2?",
    0xFA1774: "key in the keyboard buffer?",
    0xFA177C: "byte at the RS232 port?",
    0xFA1796: "show the last address read",
    0xFA179E: "ESC: back to the prompt",
    0xFA17A6: "any other key: wait, then continue",
    0xFA17C2: "clear keybuf, tstbuf, numbuf",
    0xFA17CE: "kbempty",
    0xFA17D6: "ESC",
    0xFA17E0: "backspace",
    0xFA17EE: "erase character on screen",
    0xFA17F6: "RETURN",
    0xFA1800: "echo",
    0xFA1804: "keybuf + 31",
    0xFA1822: "from RS232: no break code to wait for",
    0xFA1826: "RETURN break code",
    0xFA182E: "ENTER break code",
    0xFA1892: "andi.b #$0F,d0 (immediate word $FF0F)",
    0xFA18A6: "andi.b #$0F,d0 (immediate word $FF0F)",
    0xFA18AA: "'A'-'F' -> 10-15",
}

VARS = {
    0x04EE: ("addr1", "l", "E utility: start address"),
    0x04F2: ("addr2", "l", "E utility: end address"),
}

SHARED_VARS = {}

# tools/notes/midi.py - M: MIDI ACIA loopback test
# Falcon equivalent: MIDI.S (miditst), identical apart from addresses.

MODULE_DOC = {"midi": """
M: MIDI loopback test (needs a cable from MIDI OUT to MIDI IN).
Falcon equivalent: MIDI.S miditst (same code).
 1. Copy the MIDI buffer record (minit) to $650: input ring $550
    (128 bytes), output ring $5D0 (128 bytes), status byte at $66C.
 2. MIDI ACIA ($FFFFFC04): master reset ($03), then $95 = /16 clock
    (31250 baud from 500 kHz), 8 data bits, no parity, 1 stop bit,
    RTS low, transmit interrupt off, receive interrupt on.
 3. 8 times: send bytes $00-$FF one at a time (polling TDRE) and wait
    for each to come back through the ACIA interrupt handler (excep
    $FA121A, MFP channel 6) into the $550 ring.
Errors (erflg2 $4A8 bits):
 M0 not received (bit 4)    - 10000 polls with an empty input ring
 M1 data mismatch (bit 3)   - received byte <> sent byte
 M2 framing (bit 2), M3 parity (bit 1), M4 overrun (bit 0) - from the
    status byte saved by aciastat / the interrupt handler.
On failure, if the ACIA still has IRQ (bit 7) set it is master-reset
($03) and left in reset.
"""}

NAMES = {
    0xFA2DA4: "miditst",
    0xFA2DDA: "mrepet",
    0xFA2DDC: "mxmt",
    0xFA2E08: "miderr",
    0xFA2E22: "mtst1",
    0xFA2E38: "mtst2",
    0xFA2E4A: "mtst3",
    0xFA2E62: "mdaterr",
    0xFA2E72: "midier",
    0xFA2E90: "midie1",
    0xFA2E92: "midout",
    0xFA2E9A: "midput1",
    0xFA2EAE: "midstat",
    0xFA2EC2: "midist1",
    0xFA2EC4: "midin",
    0xFA2ECA: "midin0",
    0xFA2EE4: "midin1",
    0xFA2EEE: "midto",
    0xFA2EF6: "putchr",
    0xFA2F22: "pc2",
    0xFA2F28: "pc3",
    0xFA2F2E: "getchr",
    0xFA2F5A: "gc5",
    0xFA2F60: "gc4",
    0xFA2F66: "wrapin",
    0xFA2F74: "wrapout",
    0xFA2F82: "midiptr",
    0xFA2F90: "aciastat",
    # data
    0xFAC668: "minit",
    0xFAC686: "midim",
    0xFAC695: "mover",
    0xFAC6AC: "mparity",
    0xFAC6BD: "mframe",
    0xFAC6CF: "mdmatch",
    0xFAC6E7: "mtimsg0",
    0xFAC6FE: "bpstbl",
}

BLOCKS = {
    0xFA2DA4: """miditst: M - MIDI loopback test (menu entry)
out: Pass/Fail; erflg2 ($4A8) error bits (see module header)
Falcon MIDI.S miditst.  Relies on the MFP ACIA interrupt (channel 6,
handler $FA121A set up by init) being enabled.""",
    0xFA2E08: """miderr: decode the saved ACIA status byte (record +$1C):
bit 4 FE -> M2, bit 5 OVRN -> M4, bit 6 PE -> M3 (message pointer set
but, as in the Falcon, not printed); no error bit -> M0.""",
    0xFA2E92: """midout: send d2 on the MIDI ACIA
Polls the status register ($FFFFFC04) until TDRE (bit 1), then writes
the data register ($FFFFFC06).  No timeout.""",
    0xFA2EAE: """midstat: d0 = -1 if the MIDI input ring is not empty, else 0""",
    0xFA2EC4: """midin: wait for a received byte
out: d0 = byte; erflg2 bit 4 on timeout or status error
Timeout: 10000 midstat polls (loop count; one byte at 31250 baud
takes 320 us).  Then checks status bits 4-6, takes the byte from the
ring and writes 0 to MFP timer A data ($FFFFFA1F) - inherited from
the Falcon ('reset data count for next time').""",
    0xFA2EF6: """putchr: put d1 into the output ring of record a0 (not called)""",
    0xFA2F2E: """getchr: d0 = next byte of the input ring of record a0 (head +1)""",
    0xFA2F66: """wrapin: advance an input-ring index with wrap at ibufsiz""",
    0xFA2F74: """wrapout: advance an output-ring index with wrap (not called)""",
    0xFA2F82: """midiptr: a0 = MIDI buffer record ($650), a1 = MIDI ACIA
($FFFFFC04).  Also used by init and the ACIA interrupt handler.""",
    0xFA2F90: """aciastat: d7 = ACIA status (0(a1)), copy to record +$1C""",
    0xFAC668: """minit: MIDI buffer record image (30 bytes, copied to $650):
ibufptr $550, ibufsiz $80, head 0, tail 0, low $10, high $30,
obufptr $5D0, obufsiz $80, head 0, tail 0, low $20, high $60, status 0""",
    0xFAC6FE: """bpstbl: timer-D values 1,2,4,..64 (19200..300 bps), the Falcon
SERIAL.S bpstbl.  Not referenced; belongs to the serial module.""",
}

COMMENTS = {
    0xFA2DAA: "dsptst: title",
    0xFA2DAE: "clear erflg2",
    0xFA2DB2: "MIDI buffer record",
    0xFA2DB8: "initial values",
    0xFA2DBE: "30 bytes",
    0xFA2DC0: "lbmove",
    0xFA2DC8: "ACIA master reset",
    0xFA2DCE: "RIE, 8N1, /16 (31250 baud)",
    0xFA2DD4: "index1: 8 passes",
    0xFA2DDA: "first byte $00",
    0xFA2DDC: "send d2",
    0xFA2DE0: "receive into d0",
    0xFA2DEA: "same byte back?",
    0xFA2DEE: "next byte",
    0xFA2DF2: "until $FF done",
    0xFA2E08: "saved ACIA status",
    0xFA2E0C: "FE: framing error",
    0xFA2E22: "OVRN: overrun",
    0xFA2E38: "PE: parity error",
    0xFA2E44: "set but not printed (as Falcon)",
    0xFA2E4A: "any status error?",
    0xFA2E7C: "red background",
    0xFA2E82: "ACIA IRQ still asserted?",
    0xFA2E8A: "master reset (ACIA left in reset)",
    0xFA2E9A: "read ACIA status",
    0xFA2E9E: "TDRE: transmit data register empty?",
    0xFA2EA4: "write MIDI data $FFFFFC06",
    0xFA2EBC: "head <> tail?",
    0xFA2EC6: "timeout count",
    0xFA2ED6: "status byte",
    0xFA2EDA: "FE/OVRN/PE?",
    0xFA2EE0: "take the byte",
    0xFA2EE4: "MFP timer A data = 0 (Falcon legacy)",
    0xFA2EEE: "erflg2 bit 4: not received",
    0xFA2F38: "head",
    0xFA2F3C: "= tail: empty",
    0xFA2F88: "MIDI ACIA control/status",
    0xFA2F90: "read ACIA status",
    0xFA2F94: "save in record +$1C",
}

SHARED_VARS = {
    0x028B: ("index1", "b", "general-purpose counter"),
    0x04A8: ("erflg2", "b", "test error flags 2 (joy, midi, scc)"),
}

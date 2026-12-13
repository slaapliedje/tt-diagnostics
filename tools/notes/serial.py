# tools/notes/serial.py - S: MFP USART RS232 loopback test
# Falcon equivalent: SERIAL.S (rs232tst), same code.

MODULE_DOC = {"serial": """
S: RS232 loopback test on the MFP (68901) USART and PSG port A
handshake lines.  Needs a loopback plug: TxD-RxD, DTR-RI and DCD,
RTS-CTS.  Falcon equivalent: SERIAL.S rs232tst (same code).
 1. PSG reg 7 = $C0, port A = $18 (DTR, RTS high).  Drop DTR and wait
    (wait = 1000 loops) for the RI interrupt (MFP ch 14), then DCD
    (ch 1); drop RTS and wait for CTS (ch 2).  Handlers clear intflg
    ($20C) bits 6/1/2; still set -> S9 / SA / SB.
 2. 9600 bps polled: send 'No loopback connector' with echo check.
 3. UCR $9C (odd parity), polled: $55,$AA,$00,$FF,$E5,$D1 at 300, 600,
    1200, 2400, 4800, 9600, 19200 bps (timer D 64..1).
 4. Interrupt-driven at 9600: tx-empty handler sends 1..255, rx-full
    handler stores into rcvbyt; wait until rcvbyt = $FF (S5 if not).
    Then transmitter underrun must have been seen (TSR bit 6).
 5. Receiver overrun: send $55, wait for it, send $AA without reading;
    the rx-error interrupt must report RSR bit 6 (overrun).
Error bits: erflg0 ($4A6) 0 S4 overrun, 1 S3 parity, 2 S2 framing,
3 S1 mismatch, 4 S0 not received, 5 S5 no IRQ, 6 S7, 7 S8 (never set
here); erflg1 ($4A7) 0 S9, 1 SA, 2 SB, 3 S6 transmit timeout, 4 SC
(never set), 6 no underrun, 7 no overrun interrupt (Fail, no message).
"""}

NAMES = {
    0xFA2F9A: "rs232tst",
    0xFA2FF0: "dtr1",
    0xFA301C: "dtr2",
    0xFA3044: "ctsfin",
    0xFA307E: "rsrept",
    0xFA309C: "rpt1",
    0xFA30AE: "rsint1",
    0xFA30D6: "rcvint",
    0xFA30FA: "ridone",
    0xFA310C: "ur1",
    0xFA311E: "ovr1",
    0xFA312A: "ovr2",
    0xFA3152: "ovr3",
    0xFA3170: "rserror",
    0xFA3184: "rse2",
    0xFA3190: "rse1",
    0xFA31AC: "rspass",
    0xFA31B2: "rsret",
    0xFA31C4: "xmtrcv",
    0xFA31D2: "xmtt",
    0xFA31D4: "xmt1",
    0xFA31EA: "xmt2",
    0xFA31FC: "xmt3",
    0xFA320A: "xmt4",
    0xFA3222: "xmt5",
    0xFA3224: "xmtdon",
    0xFA3226: "rstatus",
    0xFA3232: "rstat1",
    0xFA323E: "rstat2",
    0xFA324C: "rstat3",
    0xFA324E: "dsprate",
    0xFA325A: "drate1",
    0xFA326C: "drate2",
    # data
    0xFAC706: "rsermsg",
    0xFAC73A: "ratetb1",
    0xFAC742: "ratemsg",
    0xFAC75E: "bps192",
    0xFAC768: "bps96",
    0xFAC772: "bps48",
    0xFAC77C: "bps24",
    0xFAC786: "bps12",
    0xFAC790: "bps6",
    0xFAC79A: "bps3",
    0xFAC7A4: "loopm",
    0xFAC7BC: "rsmsgs",
    0xFAC7C3: "rs232m",
    0xFAC7DC: "rsbutn",
    0xFAC832: "e_rcv_to",
    0xFAC84A: "e_match",
    0xFAC863: "e_frame",
    0xFAC876: "e_parity",
    0xFAC888: "e_over",
    0xFAC8A0: "e_int_to",
    0xFAC8AF: "e_xmt_to",
    0xFAC8D1: "e_te_int",
    0xFAC8F5: "e_re_int",
    0xFAC918: "e_ri",
    0xFAC938: "e_dcd",
    0xFAC959: "e_rts",
    0xFAC97A: "e_shrt",
}

BLOCKS = {
    0xFA2F9A: """rs232tst: S - RS232 loopback test (menu entry)
out: Pass/Fail; erflg0/erflg1 error bits (see module header)
Falcon SERIAL.S rs232tst.  consol bit 1 (no terminal I/O) set during
the test and restored.  RS232 rate restored from rsrate ($232).
The bclr/bset on $FFFF8802 are read-modify-write: reading $FFFF8802
must return PSG register 14 (port A) for this to work.""",
    0xFA304A: """Polled transfer at 9600 bps of 'No loopback connector' (shown on a
terminal if one is attached).  d7 = 1000 polls per wait: one 11-bit
character at 9600 bps (1.15 ms) must arrive within 1000 RSR polls.""",
    0xFA3066: """UCR $9C: /16 clock, 8 data bits, 2 stop bits, parity on, odd.
Timer D 64, 32 .. 1 = 300 .. 19200 bps, timeout 32000 polls per
character (a 12-bit character at 300 bps takes 40 ms).""",
    0xFA30AC: """Interrupt test: enable MFP channels 9-12 (tx error, tx empty, rx
error, rx full), 9600 bps (UCR $98 again: no parity).  The handlers
in excep send xmtbyt+1 on each tx-empty and store each received byte
in rcvbyt.  Wait for rcvbyt = $FF: 54000 polls of rcvbyt for 256
characters (about 293 ms at 9600 bps 8N2).""",
    0xFA311E: """Receiver overrun test with only channel 11 (rx error) enabled:
send $55, wait for RSR buffer full, send $AA, wait, read UDR; the
rx-error handler copies RSR to rsistat, which must show overrun.""",
    0xFA3170: """rserror: print the message for each set bit of erflg1:erflg0
(bits 0-12, table rsermsg), restore the normal rate (rsinit), red.""",
    0xFA31C4: """xmtrcv: send string a5 (0-terminated) and check the echo
in : a5 = string, d7 = poll count for each wait, a0 = MFP
out: erflg0 bits 0-4, erflg1 bit 3
For each byte: wait TSR bit 7 (buffer empty; timeout -> erflg1 bit 3,
give up), write UDR, poll RSR bit 7 (buffer full; timeout -> erflg0
bit 4 and go on with the next byte), check RSR errors, compare UDR.""",
    0xFA3226: """rstatus: RSR bit 4 framing -> erflg0 bit 2, bit 5 parity ->
bit 1, bit 6 overrun -> bit 0""",
    0xFA324E: """dsprate: print the rate name for timer-D value d0 (1..64)""",
}

COMMENTS = {
    0xFA2F9A: "clear erflg0",
    0xFA2F9E: "clear erflg1",
    0xFA2FA8: "dsptst: title",
    0xFA2FAC: "save consol",
    0xFA2FB0: "consol bit 1: no terminal I/O",
    0xFA2FB6: "PSG write data",
    0xFA2FBA: "PSG reg 7: mixer / port direction",
    0xFA2FC0: "ports A and B output",
    0xFA2FC4: "PSG reg 14: port A",
    0xFA2FCA: "DTR (bit 4), RTS (bit 3) high",
    0xFA2FCE: "intflg bit 6: RI interrupt pending",
    0xFA2FD4: "MFP channel 14: RS232 RI",
    0xFA2FD6: "enabint",
    0xFA2FDA: "DTR low (RMW of $FFFF8802)",
    0xFA2FDE: "wait",
    0xFA2FE2: "cleared by the RI handler?",
    0xFA2FEA: "S9 RI-DTR not connected",
    0xFA2FF2: "disint",
    0xFA2FF6: "DTR high",
    0xFA2FFA: "intflg bit 1: DCD",
    0xFA3000: "MFP channel 1: RS232 DCD",
    0xFA3006: "DTR low",
    0xFA300E: "cleared by the DCD handler?",
    0xFA3016: "SA DCD-DTR not connected",
    0xFA3022: "intflg bit 2: CTS",
    0xFA3028: "MFP channel 2: RS232 CTS",
    0xFA302E: "RTS low",
    0xFA3036: "cleared by the CTS handler?",
    0xFA303E: "SB RTS-CTS not connected",
    0xFA304A: "timer D 2 = 9600 bps",
    0xFA304C: "setbps",
    0xFA3050: "1000 polls",
    0xFA3066: "UCR: odd parity on",
    0xFA306C: "$55,$AA,$00,$FF,$E5,$D1",
    0xFA3072: "32000 polls",
    0xFA3078: "timer D 64 = 300 bps",
    0xFA3082: "setbps",
    0xFA3094: "print the failing rate",
    0xFA30A0: "next rate (double speed)",
    0xFA30AC: "MFP channels 9..12",
    0xFA30BA: "9600 bps",
    0xFA30C0: "xmtbyt = 0",
    0xFA30C4: "rcvbyt = 0",
    0xFA30C8: "rsistat = 0",
    0xFA30CC: "54000 polls",
    0xFA30D0: "send first byte (UDR)",
    0xFA30D6: "all 256 bytes received?",
    0xFA30E4: "S5 RS232 IRQ",
    0xFA30EA: "tx empty interrupt off",
    0xFA30F0: "rx full interrupt off",
    0xFA30FE: "rsostat: TSR underrun seen?",
    0xFA3106: "no underrun (Fail, no message)",
    0xFA310E: "tx error interrupt off",
    0xFA311E: "TSR bit 7: buffer empty?",
    0xFA3124: "send $55",
    0xFA312A: "RSR bit 7: buffer full?",
    0xFA3132: "send $AA without reading $55",
    0xFA313C: "read UDR",
    0xFA3144: "rsistat: overrun reported?",
    0xFA314C: "no overrun interrupt (no message)",
    0xFA3154: "rx error interrupt off",
    0xFA3158: "drain UDR",
    0xFA315C: "and RSR",
    0xFA317E: "message table",
    0xFA3194: "13 error bits",
    0xFA319A: "rsinit: restore rate",
    0xFA31A4: "red background",
    0xFA31B2: "dsppf",
    0xFA31B6: "restore consol",
    0xFA31BA: "rsrate",
    0xFA31BE: "setbps",
    0xFA31C8: "RSR: clear status",
    0xFA31CC: "UDR: flush",
    0xFA31D4: "TSR bit 7: buffer empty?",
    0xFA31E2: "S6 transmit timeout",
    0xFA31F6: "write UDR",
    0xFA3202: "S0 not received; send next",
    0xFA320A: "RSR bit 7: buffer full?",
    0xFA3214: "read UDR",
    0xFA321C: "S1 data mismatch",
    0xFA3226: "framing error?",
    0xFA3232: "parity error?",
    0xFA323E: "overrun?",
}

SHARED_VARS = {
    0x020C: ("intflg", "b", "interrupt flags (RS232 RI/DCD/CTS ...)"),
    0x0232: ("rsrate", "w", "RS232 timer D value"),
    0x028B: ("index1", "b", "general-purpose counter"),
    0x028C: ("rcvbyt", "b", "RS232 receive byte"),
    0x028D: ("xmtbyt", "b", "RS232 transmit byte"),
    0x028E: ("rsistat", "b", "RS232 receiver status"),
    0x028F: ("rsostat", "b", "RS232 transmitter status"),
    0x0299: ("consol", "b", "console/test flags (Falcon DEFS.S)"),
    0x04A6: ("erflg0", "b", "test error flags 0"),
    0x04A7: ("erflg1", "b", "test error flags 1"),
}

# tools/notes/joy.py - P: printer port and joystick port test
# Falcon equivalent: JOY.S portst (TT part only; STE game ports absent).

MODULE_DOC = {"joy": """
P: printer port and joystick ports, using Atari's port test fixture.
Menu 'P' enters at portst; the cartridge jump table entry $FA0032 goes
to joytst ($FA401C) in the middle of the routine (see BLOCK there).
Falcon equivalent: JOY.S portst up to the STE game-port tests, which
the TT does not have.
Fixture wiring implied by the code: printer data D0-D7 (PSG port B,
reg 15) is latched by the fixture (latch strobed by MFP GPIP0 driven as
an output) and fed back; printer STROBE (port A bit 5) controls the
latch; port data is routed to the joystick direction and fire lines,
which the IKBD reports on command $16 (interrogate joysticks).
P0 printer data bit error (bits printed), P1 BUSY (GPIP0) line error,
J3/J4 left/right fire button, J0/J1 joystick 0/1 directions, J2 IKBD
time-out (sending to the ACIA or no joystick report).
"""}

NAMES = {
    0xFA3F9A: "portst",
    0xFA3FC4: "wrpp",
    0xFA3FEC: "wrpp0",
    0xFA4006: "tcblo",
    0xFA401C: "joytst",
    0xFA4056: "j1",
    0xFA406E: "j2",
    0xFA4080: "jlp",
    0xFA40A0: "jlp1",
    0xFA40B8: "jlp2",
    0xFA40DA: "prte1",
    0xFA40E8: "prte2",
    0xFA40F4: "pf1",
    0xFA4104: "pf2",
    0xFA4116: "pf21",
    0xFA4128: "pf3",
    0xFA413C: "pf4",
    0xFA4150: "portend",
    0xFA4164: "portfal",
    0xFA4170: "portpf",
    0xFA417A: "portpas",
    0xFA4182: "jkbdf",
    0xFA418E: "platch",
    0xFA41B8: "tcbusy",
    0xFA41D2: "joystat",
    0xFA41DC: "joywt1",
    0xFA41EC: "joywt2",
    0xFA41F8: "joystx",
    0xFACF54: "joytbl",
    0xFACF5C: "joyval",
    0xFACF64: "portmsg",
    0xFACF81: "pportf",
    0xFACF98: "cbusyf",
    0xFACFAD: "joybr",
    0xFACFCA: "joybl",
    0xFACFE6: "joydf0",
    0xFAD001: "joydf1",
    0xFAD01C: "joyto",
}

BLOCKS = {
    0xFA3F9A: """portst: P - printer port and joystick port test (Falcon JOY.S).
IPL 7 for the printer part.  Error flags: erflg0 ($4A6) bad printer
data bits, erflg1 bit0/1 BUSY stuck low/high, erflg2 bit0/1 fire
buttons, erflg3 direction bits (low nibble joy 0, high joy 1).
Printer: for each bit 1,2,4..$80: PSG reg 7 = $C0 (ports A and B
output), port A = $27 (strobe high), port B = bit, platch, then read
port B back via $FF8800: must equal the bit written.""",
    0xFA3FF0: """tcbusy test: port B = $80 then 0 through the fixture onto BUSY.
After $80 GPIP0 must read 0, after 0 it must read 1 (fixture inverts).""",
    0xFA401C: """joytst: joystick part.  IPL 4.  IKBD $15 (joystick interrogation
mode), then each fixture setting is followed by joystat ($16).
Port B $80 -> fire bit 7 of $23B must be set (else J3); $40 -> bit 7
of $23A must be set (else J4); then port B = joytbl[i] must give
(low nibble $23B) | (joytbl[i] << 4) = joyval[i] (walking 1).
NOTE: the cartridge jump table ($FA0032) enters here directly, with
a0/a1 not pointing at the PSG and error flags not cleared.""",
    0xFA40A8: """End: port B $C0, IKBD $1A (disable joysticks), 301 x wait.
BUG: Falcon clears the IKBD buffer head/tail via a0 = iorec; here a0
is still psgwr, so clr.w 6(a0)/8(a0) write words to $FF8808 and
$FF880A (PSG mirrors: select reg 0, write 0 = channel A fine tune).""",
    0xFA418E: """platch: pulse MFP GPIP0 low then high as an output (DDR bit 0),
latching port B in the fixture; GPIP0 back to input.  Then PSG reg 7 =
$40 (port A output, port B input) and port A (reg 14) = 0 (strobe
low: fixture drives the data lines back).""",
    0xFA41B8: """tcbusy: port A = $20 (strobe high), reg 7 = $C0, port B = d0,
platch.""",
    0xFA41D2: """joystat: ask the IKBD for joystick state.
$23A.w = $FFFF, 10001-iteration dbra, send $16 (ikbdput), another
10001-iteration dbra, then d0 = byte $23B, d1 = byte $23A (stored by
the keyboard ISR from the $FD joystick report).
out: Z=1 (eq) if $23A.w is still $FFFF: no report = time-out.  Only
the two dbra loops (no timer) bound the IKBD reply time.""",
}

COMMENTS = {
    0xFA3FA0: "dsptst",
    0xFA3FA4: "no interrupts during printer test",
    0xFA3FC4: "PSG reg 7: mixer/port direction",
    0xFA3FC8: "$C0: ports A and B output",
    0xFA3FCC: "PSG reg 14: port A",
    0xFA3FD0: "$27: strobe high, drives deselected",
    0xFA3FD4: "PSG reg 15: port B = printer data",
    0xFA3FD8: "output test bit",
    0xFA3FDA: "latch it in the fixture",
    0xFA3FE2: "read port B ($FF8800)",
    0xFA3FE8: "erflg0: bad printer data bit",
    0xFA3FF8: "GPIP0 = BUSY: must be 0 after $80",
    0xFA4000: "erflg1 bit 0",
    0xFA400E: "GPIP0 must be 1 after 0",
    0xFA4016: "erflg1 bit 1",
    0xFA4020: "IKBD $15: joystick interrogation mode",
    0xFA4022: "ikbdput",
    0xFA4026: "ACIA time-out -> J2",
    0xFA402A: "PSG reg 7",
    0xFA402E: "ports A and B output",
    0xFA4032: "port A",
    0xFA4036: "strobe high: latch disabled",
    0xFA403A: "port B",
    0xFA403E: "$80: fire button joystick 1",
    0xFA4042: "joystat: IKBD $16",
    0xFA404A: "bit 7 of $23B = fire",
    0xFA4050: "erflg2 bit 0: J3 left button",
    0xFA4056: "$40: other fire button",
    0xFA4062: "bit 7 of $23A = fire",
    0xFA4068: "erflg2 bit 1: J4 right button",
    0xFA4084: "out port B, through fixture to joystick",
    0xFA408E: "direction bits of $23B",
    0xFA4096: "expected walking-1 value",
    0xFA409C: "erflg3: bit number = value read",
    0xFA40A8: "$C0: fixture multiplexer off",
    0xFA40AC: "IKBD $1A: disable joysticks",
    0xFA40B4: "301 x wait",
    0xFA40C0: "BUG: a0 = psgwr: word to $FF8808",
    0xFA40C4: "BUG: word to $FF880A",
    0xFA40CE: "'P0 Printer port error '",
    0xFA40DA: "'0' good bit",
    0xFA40E4: "'1' bad bit",
    0xFA40E8: "ascii_out",
    0xFA40FA: "'P1 Busy line error'",
    0xFA410C: "'J3 Left button line error'",
    0xFA411E: "'J4 Right button line error'",
    0xFA4132: "'J0 Joystick Port 0 error'",
    0xFA4146: "'J1 Joystick Port 1 error'",
    0xFA4164: "red background",
    0xFA4182: "'J2 Joystick time-out'",
    0xFA418E: "DDR bit 0: GPIP0 output",
    0xFA4194: "GPIP0 low",
    0xFA419A: "GPIP0 high: latch edge",
    0xFA41A0: "GPIP0 back to input (BUSY)",
    0xFA41A6: "PSG reg 7",
    0xFA41AA: "$40: port A output, port B input",
    0xFA41AE: "port A",
    0xFA41B2: "= 0: strobe low, fixture drives port B",
    0xFA41B8: "port A",
    0xFA41BC: "$20: strobe high",
    0xFA41C0: "PSG reg 7",
    0xFA41C4: "ports A and B output",
    0xFA41C8: "port B",
    0xFA41D2: "10001-iteration dbra",
    0xFA41D6: "mark: no joystick report yet",
    0xFA41E0: "IKBD $16: interrogate joysticks",
    0xFA41E8: "10001-iteration dbra for the reply",
    0xFA41F0: "joystick byte at $23B",
    0xFA41F4: "joystick byte at $23A",
    0xFA41F8: "eq: no report = time-out",
}

VARS = {}

SHARED_VARS = {
    0x023A: ("joybuf", "w", "IKBD joystick report bytes ($23A, $23B)"),
    0x04A7: ("erflg1", "b", "error flags"),
    0x04A8: ("erflg2", "b", "error flags"),
    0x04A9: ("erflg3", "b", "error flags"),
}

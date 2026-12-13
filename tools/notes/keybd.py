# tools/notes/keybd.py - K: keyboard test
# Falcon equivalent: KEYBD.S (keytst, keyres, keyfull, dspkey, chkmouse).

MODULE_DOC = {"keybd": """
K: keyboard test.  Falcon equivalent: KEYBD.S keytst (older form:
no KeyStruck 'all keys hit' tracking, no RTC pass flags).
 1. keyres: enable the MFP ACIA interrupt, send IKBD reset ($80,$01),
    wait for the self-test reply (counted timeout $F000 constat polls).
    K1 'Keyboard not responding'  - no byte before the timeout
    K2 'Keyboard status error'    - reply & $F0 <> $F0
    K0 'Stuck key: <key>'         - a break code $80-$EF arrived
    OK: kbrev ($281) = (reply & $0F) + 1, consol bit 0 cleared.
 2. In multiple-test mode (consol & $38) only step 1 runs: Pass/Fail.
 3. Otherwise interactive: draw the keyboard in reverse video, MOUSE
    block (L R buttons and 4 arrows); each make code redraws its key in
    normal video, clicks the PSG and logs the key name below; mouse
    packets light the buttons/arrows.  Shift+Esc returns (consol bit 7
    set), without a Pass/Fail line.
"""}

NAMES = {
    0xFA294E: "keytst",
    0xFA2976: "krfail",
    0xFA297C: "krdsp",
    0xFA2982: "keyfull",
    0xFA29A4: "kbegin",
    0xFA29BC: "kbtype",
    0xFA29D2: "kbdsp",
    0xFA2A0A: "keydsp",
    0xFA2A36: "kbrk1",
    0xFA2A4A: "kdsp1",
    0xFA2A70: "kvid",
    0xFA2A98: "kdsp2",
    0xFA2AAA: "kdsp3",
    0xFA2ABC: "kdsp4",
    0xFA2AC8: "kdsp5",
    0xFA2AEC: "chkmouse",
    0xFA2B08: "rmous0",
    0xFA2B20: "rmous1",
    0xFA2B44: "rmxp",
    0xFA2B4E: "rmous2",
    0xFA2B72: "rmyp",
    0xFA2B7C: "rmous3",
    0xFA2B8C: "nomouse",
    0xFA2BB2: "nmous1",
    0xFA2BC0: "nmous2",
    0xFA2BCE: "nmous3",
    0xFA2BDC: "nmous4",
    0xFA2BE0: "chkmousx",
    0xFA2BE2: "mov_rb",
    0xFA2BF4: "mov_lb",
    0xFA2C06: "mov_lf",
    0xFA2C1A: "mov_rt",
    0xFA2C2E: "mov_dn",
    0xFA2C42: "mov_up",
    0xFA2C56: "dspkey",
    0xFA2C94: "dspkey5",
    0xFA2CA2: "dspkey4",
    0xFA2CA6: "dspkey1",
    0xFA2CAA: "dspkey2",
    0xFA2CB2: "dspkey3",
    0xFA2CBA: "keyres",
    0xFA2CE4: "keycomp",
    0xFA2D00: "badstat",
    0xFA2D06: "kbfail",
    0xFA2D12: "kbfal0",
    0xFA2D1C: "gotstat",
    0xFA2D4E: "stuck",
    0xFA2D76: "click",
    0xFA2D84: "click1",
    0xFA2D96: "wtclic",
    # data
    0xFAC1A6: "clicktb",
    0xFAC1B4: "keypos",
    0xFAC29A: "keychr",
    0xFAC466: "kescape",
    0xFAC468: "k1",
    0xFAC46A: "k2",
    0xFAC46C: "k3",
    0xFAC46E: "k4",
    0xFAC470: "k5",
    0xFAC472: "k6",
    0xFAC474: "k7",
    0xFAC476: "k8",
    0xFAC478: "k9",
    0xFAC47A: "k0",
    0xFAC47C: "kminus",
    0xFAC47E: "kplus",
    0xFAC480: "kequal",
    0xFAC482: "bacsp",
    0xFAC485: "tabk",
    0xFAC488: "kq",
    0xFAC48A: "kw",
    0xFAC48C: "ke",
    0xFAC48E: "kr",
    0xFAC490: "kt",
    0xFAC492: "ky",
    0xFAC494: "ku",
    0xFAC496: "ki",
    0xFAC498: "ko",
    0xFAC49A: "kp",
    0xFAC49C: "lbrack",
    0xFAC49E: "rbrack",
    0xFAC4A0: "retk",
    0xFAC4AA: "cntl",
    0xFAC4AE: "ka",
    0xFAC4B0: "ks",
    0xFAC4B2: "kd",
    0xFAC4B4: "kf",
    0xFAC4B6: "kg",
    0xFAC4B8: "kh",
    0xFAC4BA: "kj",
    0xFAC4BC: "kk",
    0xFAC4BE: "kl",
    0xFAC4C0: "semi",
    0xFAC4C2: "rapos",
    0xFAC4C4: "lapos",
    0xFAC4C6: "lshf",
    0xFAC4CB: "bslash",
    0xFAC4CD: "kz",
    0xFAC4CF: "kx",
    0xFAC4D1: "kc",
    0xFAC4D3: "kv",
    0xFAC4D5: "kb",
    0xFAC4D7: "kn",
    0xFAC4D9: "km",
    0xFAC4DB: "kcomma",
    0xFAC4DD: "kperiod",
    0xFAC4DF: "fslash",
    0xFAC4E1: "rshf",
    0xFAC4E4: "kalt",
    0xFAC4E7: "spcbar",
    0xFAC4F9: "caploc",
    0xFAC4FC: "kf1",
    0xFAC4FF: "kf2",
    0xFAC502: "kf3",
    0xFAC505: "kf4",
    0xFAC508: "kf5",
    0xFAC50B: "kf6",
    0xFAC50E: "kf7",
    0xFAC511: "kf8",
    0xFAC514: "kf9",
    0xFAC517: "kf10",
    0xFAC51B: "khome",
    0xFAC51D: "upar",
    0xFAC51F: "lar",
    0xFAC521: "rar",
    0xFAC523: "dnar",
    0xFAC525: "kinsert",
    0xFAC527: "kdel",
    0xFAC529: "kiso",
    0xFAC52B: "kundo",
    0xFAC52E: "khelp",
    0xFAC531: "lparen",
    0xFAC533: "rparen",
    0xFAC535: "asterisk",
    0xFAC537: "kzero",
    0xFAC53B: "kenter",
    0xFAC543: "numsgn",
    0xFAC545: "keytstm",
    0xFAC553: "mousmsg",
    0xFAC559: "sret",
    0xFAC55C: "senter",
    0xFAC562: "sspace",
    0xFAC568: "kstuck",
    0xFAC579: "kbto",
    0xFAC598: "kbresm",
    0xFAC5B5: "ukkey",
    0xFAC60F: "uskey",
    0xFAC650: "escmsg",
}

BLOCKS = {
    0xFA294E: """keytst: K - keyboard test (menu entry)
out: Pass/Fail after keyres in multi-test mode; interactive otherwise
Falcon KEYBD.S keytst.""",
    0xFA2982: """keyfull: interactive keyboard display
Clear screen, key log starts at (0,16).  Keyboard type from the TOS
configuration byte $E0001D: non-zero (not USA) clears usrom ($29A).
TT bug: usrom is never set to $FF here (Falcon does), so the U.S.
layout is shown only if $29A was already non-zero.""",
    0xFA2A0A: """keydsp: main loop.  New make code -> kdsp1.  Otherwise check the
mouse, then the break-code ring $48C-$493 (head $484, tail $488) that
the ACIA interrupt handler fills; a break plays a tone (audio SFA363A)
and should redraw the key in reverse video.  NOTE: SFA363A returns
with d2 = 0, so dspkey draws nothing: released keys stay highlighted.""",
    0xFA2A4A: """kdsp1: get the key (conin: d0 ASCII, d1 scan code), click.
Shift+Esc (kbshift $49E bit 7): set consol bit 7 and return.
Else redraw the key in normal video and append its name to the log
(RETURN, ENTER and SPACE use short names).""",
    0xFA2AEC: """chkmouse: show mouse activity
rmb ($49F) bit 0 right / bit 1 left button: normal video while down.
jstat0 ($23B, x) / jstat1 ($23A, y) non-zero: light the arrow for the
sign of the movement, remember it in tempb ($2A2), 5-pass hold count
in timflg ($28A).  nomouse: when the count expires, dim them again.""",
    0xFA2BE2: """mov_rb .. mov_up: draw the mouse button / arrow legends of the
MOUSE block (columns 58-62, rows 6-12).""",
    0xFA2C56: """dspkey: draw the legend of key d2 (scan code $01-$72) at its keypos
position.  Non-US layout: $2B shows '#' and $60 (ISO key) shows '\\'.""",
    0xFA2CBA: """keyres: IKBD reset and self-test check
out: d0 = 0 pass, -1 fail (red background)
Enables MFP channel 6 (ACIA), sends $80,$01 through ikbdput (polls
the keyboard ACIA TDRE at $FFFFFC00 bit 1, writes $FFFFFC02), clears
brkcod ($290) and the input ring, sets kstate ($49C) bit 3 so the
interrupt handler buffers the completion code.  Timeout: $F000 calls
of constat (loop count, depends on CPU/ROM speed).
Stuck key: break code < $F0 (signed compare, so $80-$EF) in brkcod;
break codes of $70-$72 equal completion codes and are not detected.
K1/K2 also set consol bit 0 and disable the ACIA interrupt.""",
    0xFA2D76: """click: key click on the PSG.  Writes clicktb register/value pairs
via $FFFF8800/$FFFF8802, waits $C00 loops, then sndoff (volume of
channels A-C = 0).""",
    0xFAC1A6: """clicktb: PSG register,value pairs: tone A period $3B, noise 0,
mixer $FE (tone A only, ports A/B output), A volume = envelope,
envelope shape 3, envelope period $0180.""",
    0xFAC1B4: """keypos: column,row of each scan code $00-$72 (0,0 = no key).
Identical to the Falcon KEYBD.S table.""",
    0xFAC29A: """keychr: legend string pointer for each scan code $00-$72""",
}

COMMENTS = {
    0xFA2954: "dsptst: title",
    0xFA2958: "IKBD reset test",
    0xFA2960: "consol",
    0xFA2964: "multiple-test bits",
    0xFA297C: "dsppf",
    0xFA2982: "clearsc",
    0xFA2986: "sav_x: key log column",
    0xFA298C: "sav_y: key log row",
    0xFA2992: "scrtop",
    0xFA2998: "TOS config low byte: 0 = USA NTSC",
    0xFA29A0: "usrom = 0: European",
    0xFA29A4: "v_stat_0 bit 4 off: normal video",
    0xFA29CA: "reverse video",
    0xFA29D0: "scan codes 1..$72",
    0xFA29E4: "gotoxy(58,4)",
    0xFA2A0A: "constat: make code waiting?",
    0xFA2A12: "mouse activity",
    0xFA2A16: "break ring tail",
    0xFA2A1A: "head: empty?",
    0xFA2A20: "break code",
    0xFA2A26: "end of ring $48C-$493?",
    0xFA2A3A: "audio: break tone (clobbers d2)",
    0xFA2A44: "dspkey (d2 = 0 here)",
    0xFA2A4A: "conin: d0 ASCII, d1 scan code",
    0xFA2A4E: "click",
    0xFA2A52: "Esc?",
    0xFA2A58: "kbshift bit 7 (shift)",
    0xFA2A68: "consol bit 7 (autoky)",
    0xFA2A86: "Return",
    0xFA2A98: "Enter",
    0xFA2AAA: "Space",
    0xFA2AD0: "gotoxy log position",
    0xFA2AEC: "rmb: mouse buttons changed?",
    0xFA2AFA: "right button down?",
    0xFA2B12: "left button down?",
    0xFA2B24: "jstat0: mouse x moved?",
    0xFA2B30: "negative = left",
    0xFA2B52: "jstat1: mouse y moved?",
    0xFA2B5E: "negative = up",
    0xFA2B84: "timflg: hold arrows for 5 passes",
    0xFA2B8C: "tempb: arrows lit?",
    0xFA2BE6: "gotoxy(61,6)",
    0xFA2BEE: "ascii_out 'R'",
    0xFA2BF8: "gotoxy(59,6)",
    0xFA2C00: "ascii_out 'L'",
    0xFA2C58: "beyond $72: no key",
    0xFA2C64: "word index",
    0xFA2C6C: "column<<8 | row",
    0xFA2C7C: "gotoxy",
    0xFA2C82: "usrom",
    0xFA2C88: "UK '#' key",
    0xFA2C8E: "ISO key",
    0xFA2C94: "long index",
    0xFA2CBA: "MFP channel 6: ACIA",
    0xFA2CBC: "enabint",
    0xFA2CC0: "IKBD reset command $80",
    0xFA2CC2: "ikbdput",
    0xFA2CC6: "$01",
    0xFA2CCC: "brkcod",
    0xFA2CD0: "kibufhead",
    0xFA2CD4: "kibuftail",
    0xFA2CD8: "kstate bit 3: buffer the completion code",
    0xFA2CDE: "timeout count",
    0xFA2CE4: "constat",
    0xFA2CF4: "K1 Keyboard not responding",
    0xFA2D00: "K2 Keyboard status error",
    0xFA2D06: "consol bit 0: keyboard failed",
    0xFA2D0E: "disint: ACIA interrupt off",
    0xFA2D12: "red background",
    0xFA2D1C: "conin",
    0xFA2D20: "kbrev",
    0xFA2D28: "completion code $Fx?",
    0xFA2D2E: "brkcod: break code seen? (signed)",
    0xFA2D3E: "revision = code + 1",
    0xFA2D44: "consol bit 0 clear",
    0xFA2D4E: "K0 Stuck key:",
    0xFA2D76: "PSG register select",
    0xFA2D7A: "PSG write data",
    0xFA2D84: "select register",
    0xFA2D86: "write value",
    0xFA2D96: "wait",
    0xFA2D9E: "sndoff",
}

VARS = {
    0x0234: ("sav_x", "w", "keyboard test: key log column"),
    0x0236: ("sav_y", "w", "keyboard test: key log row"),
    0x029A: ("usrom", "b", "non-zero = US keyboard layout"),
}

SHARED_VARS = {
    0x023A: ("jstat1", "b", "mouse/joystick y change (joy, keybd)"),
    0x023B: ("jstat0", "b", "mouse/joystick x change (joy, keybd)"),
    0x0281: ("kbrev", "b", "IKBD revision (completion code + 1)"),
    0x028A: ("timflg", "b", "timer flag / mouse display hold count"),
    0x0290: ("brkcod", "b", "last key break code"),
    0x0299: ("consol", "b", "console/test flags (Falcon DEFS.S)"),
    0x02A2: ("tempb", "b", "temp byte (mouse arrows lit)"),
    0x02A4: ("scrtop", "w", "first line of the scroll region"),
    0x02D2: ("v_stat_0", "b", "console state, bit 4 = reverse video"),
    0x046C: ("kibufhead", "w", "keyboard input ring head ($466 record)"),
    0x046E: ("kibuftail", "w", "keyboard input ring tail"),
    0x0484: ("brkptrh", "l", "break-code ring head"),
    0x0488: ("brkptrt", "l", "break-code ring tail"),
    0x049C: ("kstate", "b", "IKBD packet state"),
    0x049E: ("kbshift", "b", "shift state, bit 7 = shift"),
    0x049F: ("rmb", "b", "mouse button change flags"),
}

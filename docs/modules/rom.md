# O: OS ROM checksum/CRC test (`rom`, $FA1EF0-$FA22EC, data $FABDCC-$FAC189)

## 1. Purpose and sequence

Menu key **O**. Entry `romtst` ($FA1EF0). This is the Falcon `ROM.S` `romtst`, extended from 2 to 4 ROM chips (u601-u604).

1. `dspvers` ($FA2212) prints `Version m.n ` and the country name.
2. Size decision ($FA1F06): compare longs at $E00000.. with $E40000... Equal means a 256K TOS mirrored at $E40000 (`romchk256` $FA1F2E). Different means a 512K TOS (`romchk512` $FA2090).
3. Print the 4 checksums and the 4 calculated CRCs, then compare each CRC with the one stored in the chip.
4. `romend` ($FA21F2): Pass, or Fail with a red background.

## 2. Hardware access table

| address | width | R/W | expected | purpose |
|---|---|---|---|---|
| $E00002 | W | R | TOS version, e.g. $0306 | `dspvers` prints the low nibble of each byte: "3.6" ($FA221C-$FA2236) |
| $E0001C | W | R | OS configuration word | (word & $1E) is the country code x2; x2 again indexes `langtb` ($FA2244) |
| $E00000.. / $E40000.. | L | R | — | size compare, (country x 4)+1 longs ($FA1F16; see section 7) |
| $E00000-$E3FFFF or $E7FFFF | B | R | — | checksum and CRC, every byte |
| $E3FFF8-$E3FFFF (256K) or $E7FFF8-$E7FFFF (512K) | B | R | stored CRCs | compared with the calculated CRCs |
| $FFFF8240 | W | W | $500 on failure | red background |

There is no bus-error handler. The whole range of the selected size must read without a bus error. TT TOS 3.0x is 512 KB, so $E00000-$E7FFFF.

## 3. Chip layout and algorithm (exact)

The ROM is 32 bits wide. Chip k (k = 0..3 = u601..u604) holds the bytes at addresses ≡ k (mod 4). Let N = bytes per chip: $10000 (256K) or $20000 (512K). For chip k, b_k[i] = ROM[$E00000 + 4i + k].

- **Checksum** (`chksum` $FA2292, shown but not checked): sum of b_k[0..N-1], modulo 65536.
- **CRC** (`getcrc` $FA22B6): CRC-16/XMODEM over b_k[0..N-3]: polynomial $1021, initial value 0, no reflection, no final XOR. The table `crctab` ($FABDCC, 256 words) is the standard table for poly $1021 (verified). Each step is `crc = ((crc << 8) ^ crctab[((crc >> 8) ^ byte) & $FF]) & $FFFF`.
- **Stored CRC**: (b_k[N-2] << 8) | b_k[N-1]. For a 512K ROM that is byte $E7FFF8+k (high) and byte $E7FFFC+k (low).
- **Pass**: all four calculated CRCs equal the stored ones.

Reference, to produce or check an image:

```python
def tt_rom_crcs(rom):            # rom = bytes of the TOS image (256K or 512K)
    n = len(rom) // 4
    out = []
    for k in range(4):
        lane = rom[k::4]
        crc = 0
        for b in lane[:n-2]:
            crc ^= b << 8
            for _ in range(8):
                crc = ((crc << 1) ^ 0x1021) & 0xFFFF if crc & 0x8000 else (crc << 1) & 0xFFFF
        out.append((sum(lane) & 0xFFFF, crc, lane[n-2] << 8 | lane[n-1]))
    return out                   # (checksum, calculated CRC, stored CRC) per chip
```

## 4. Bus errors / 5. Interrupts / 6. Timing

The test expects no bus errors, installs no interrupts and has no timeouts.

## 7. Messages and errors

- `CRC  mismatch  in   u60n` is followed by the **stored** CRC, in reverse video. It sets `erflg1` ($4A7) bit 1.
- There is no error code. The menu shows Pass or `Fail at cycle:` (red).
- `palmsg`/`ntscms` (PAL/NTSC) and `future` ('New version number') are present but never printed.

## 8. Differences from Falcon ROM.S and bugs

- 4 chips and 2 sizes, with the 256K/512K decision ($FA1F06).
- **Bug**: the size-compare loop count in d0 is the country-table offset left by `dspvers`, so it compares (country x 4)+1 longs. For USA only $E00000 vs $E40000 is compared. A real 512K TOS differs there; a 256K TOS mirrored at $E40000 is equal.
- Version digits: prints `3.6`, while the Falcon printed `3.06`. PAL/NTSC is not shown.
- An unreachable `rts` sits at $FA2290 (decoded as data `'Nu'`).

## 9. Unresolved

- Which physical socket holds which byte lane: the code names the lanes u601..u604 for address mod 4 = 0..3. Board silkscreen not checked.

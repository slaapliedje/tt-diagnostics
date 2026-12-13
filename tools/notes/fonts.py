MODULE_DOC = {"fonts": """
System fonts, data only, linked last (as FONTS.S in the Falcon tree).
  font8x8   $FAE19A  128 characters x 8 bytes, used in ST low/medium
  font8x16  $FAE59A  128 characters x 16 bytes, used in ST high
Selected through the table at $FA49C6 in console.s.
"""}
NAMES = {
    0xFAE19A: "font8x8",
    0xFAE59A: "font8x16",
}
DATA = {
    (0xFAE19A, 0xFAE59A): "hex8",     # one character per line
    (0xFAE59A, 0xFAED9A): "hex16",
}

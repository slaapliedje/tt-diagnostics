/* ttdiag.ld : vlink script for the TT diagnostic cartridge.
   Text from $FA0000, data from $FAB000 (the gap is zero-filled), as in the
   original aln link. */
SECTIONS {
  .text 0xfa0000 : { *(.text) *(CODE) }
  .data 0xfab000 : { *(.data) *(DATA) }
}

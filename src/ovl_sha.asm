; ovl_sha.asm - SHA-256 of a short message (the password hashes), an overlay (see docs/overlay.md)
;
; Entry: sha256_one (message in sh_in, length in sh_n; digest in sh_out). The variables live at $FA00 (not part of the program).

        .enc "none"
OVL_BASE = $F000            ; not in the overlay window: it stays in memory (SHA_BASE in ovl.asm)
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp sha256_one          ; OVL_BASE+4: the entry point

        .include "sha256.asm"

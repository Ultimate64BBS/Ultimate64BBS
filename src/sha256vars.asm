; sha256vars.asm - the variables of sha256.asm (RAM at $FA00, not part of the program file).
; The core includes this; the code is the overlay SHA.OVL (ovl_sha.asm), which includes sha256.asm.

        .virtual $FA00          ; variables, not part of the program (below the PFile service table at $FC00; the SHA code is at $F000-$F919)
sh_w    .fill 256               ; the message schedule, 64 words
sh_v    .fill 32                ; a..h, the working variables
sh_hh   .fill 32                ; the hash state H0..H7
sh_in   .fill 64                ; the message block
sh_out  .fill 32                ; the digest
sh_t1   .fill 4
sh_t2   .fill 4
sh_x    .fill 4
sh_y    .fill 4
sh_r    .fill 4
sh_acc  .fill 4
sh_i    .fill 1
sh_n    .fill 1
        .endvirtual

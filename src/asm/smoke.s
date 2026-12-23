    # Source for the six hand-encoded instructions in src/program.hex.
    li ra, 5
    sw ra, 0(zero)
    lw sp, 0(zero)
    lui gp, 0x12345
    auipc tp, 1
loop: j loop

    .org 0x3fc
    nop

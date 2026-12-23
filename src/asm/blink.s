    lui s0, 0x10000
    li s1, 1000
    li s2, 1
blink:
    sw s2, 12(s0)
    lw t0, 16(s0)
wait:
    lw t1, 16(s0)
    sub t1, t1, t0
    bltu t1, s1, wait
    xori s2, s2, 1
    j blink
    .org 0x3fc
    nop

# Gamma 2.2, 16 steps. The index selects a byte in one of four packed entries.
brightness:
    mv t1, a0
    li t0, 4
    bltu t1, t0, gamma0
    li t0, 8
    bltu t1, t0, gamma1
    li t0, 12
    bltu t1, t0, gamma2
    li a0, 0xffdbba9c
    j gamma_select
gamma0:
    li a0, 0x07030100
    j gamma_select
gamma1:
    li a0, 0x3022170e
    j gamma_select
gamma2:
    li a0, 0x81695340
gamma_select:
    andi t0, t1, 3
    slli t0, t0, 3
    srl a0, a0, t0
    andi a0, a0, 255
    ret

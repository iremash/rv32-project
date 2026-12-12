    li a3, 0
    li t0, 0x100
    csrrw zero, mtvec, t0
    li t0, 0x880
    csrrw zero, mie, t0
    li t0, 8
    csrrs t1, mstatus, t0
    bnez t1, fail
    li s0, 0
run:
    addi s0, s0, 1
    j run
fail:
    ecall

    .org 0x100
handler:
    csrrs a0, mcause, zero
    csrrs a1, mepc, zero
    csrrs a2, mstatus, zero
    addi a3, a3, 1
    mret
    .org 0x3fc
    nop

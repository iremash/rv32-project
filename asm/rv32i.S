    .option norvc
    .option norelax
    .text

    # x31 carries the current test number. Data memory word 0 is the result.
    .macro check id, instruction, lhs, rhs, expected
    addi x31, x0, \id
    \instruction x10, \lhs, \rhs
    addi x11, x0, \expected
    bne x10, x11, fail
    .endm

    .macro branch_test id, instruction, yes_lhs, yes_rhs, no_lhs, no_rhs
    addi x31, x0, \id
    \instruction \yes_lhs, \yes_rhs, 1f
    jal x0, fail
1:  \instruction \no_lhs, \no_rhs, fail
    .endm

    addi x1, x0, 5
    addi x2, x0, 3
    addi x3, x0, -8
    addi x4, x0, 1
    addi x5, x0, -1

    check  2, add,  x1, x2, 8
    check  3, sub,  x2, x1, -2
    check  4, sll,  x1, x2, 40
    check  5, slt,  x3, x1, 1
    check  6, sltu, x3, x1, 0
    check  7, xor,  x1, x2, 6
    check  8, srl,  x1, x4, 2
    check  9, sra,  x3, x4, -4
    check 10, or,   x1, x2, 7
    check 11, and,  x1, x2, 1

    check 12, addi,  x1, -6, -1
    check 13, slti,  x3, -7, 1
    check 14, sltiu, x1, -1, 1
    check 15, xori,  x1, -1, -6
    check 16, ori,   x1, 2, 7
    check 17, andi,  x1, 3, 1
    check 18, slli,  x1, 3, 40
    check 19, srli,  x3, 31, 1
    check 20, srai,  x3, 2, -2

    # Seed a word with bytes 05, 7f, ff, 80 in ascending address order.
    addi x31, x0, 21
    lui x12, 0x80ff8
    addi x12, x12, -251
    sw x12, 4(x0)
    lw x10, 4(x0)
    bne x10, x12, fail
    addi x31, x0, 22
    lw x10, 4(x0)
    bne x10, x12, fail
    addi x31, x0, 23
    lb x10, 6(x0)
    bne x10, x5, fail
    addi x31, x0, 24
    lbu x10, 6(x0)
    addi x11, x0, 255
    bne x10, x11, fail
    addi x31, x0, 25
    lh x10, 6(x0)
    lui x11, 0xffff8
    addi x11, x11, 255
    bne x10, x11, fail
    addi x31, x0, 26
    lhu x10, 6(x0)
    lui x11, 0x8
    addi x11, x11, 255
    bne x10, x11, fail
    addi x31, x0, 27
    sb x3, 5(x0)
    lbu x10, 5(x0)
    addi x11, x0, 248
    bne x10, x11, fail
    addi x31, x0, 28
    sh x3, 6(x0)
    lh x10, 6(x0)
    bne x10, x3, fail
    lbu x10, 5(x0)
    bne x10, x11, fail

    branch_test 29, beq,  x1, x1, x1, x2
    branch_test 30, bne,  x1, x2, x1, x1
    branch_test 31, blt,  x3, x1, x1, x3
    branch_test 32, bge,  x1, x1, x3, x1
    branch_test 33, bltu, x1, x3, x3, x1
    branch_test 34, bgeu, x3, x1, x1, x3

    addi x31, x0, 35
    auipc x11, 0
    jal x10, 1f
    jal x0, fail
1:  addi x11, x11, 8
    bne x10, x11, fail

    addi x31, x0, 36
    auipc x12, 0
    addi x11, x12, 12
    jalr x10, 17(x12)
    jal x0, fail
    bne x10, x11, fail

    addi x31, x0, 37
    lui x10, 0x80000
    slli x11, x4, 31
    bne x10, x11, fail
    addi x31, x0, 38
    auipc x11, 0
    auipc x10, 1
    lui x12, 1
    addi x12, x12, 4
    add x11, x11, x12
    bne x10, x11, fail

    addi x31, x0, 39
    sw x1, 8(x0)
    fence rw, rw
    lw x10, 8(x0)
    bne x10, x1, fail

    addi x31, x0, 1
fail:
    sw x31, 0(x0)
    jal x0, 0

    # Separate entry instructions for tests 40 and 41 after the result store.
    .org 0x3f8
    ecall
    ebreak

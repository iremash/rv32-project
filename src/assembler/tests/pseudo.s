start: nop
    mv a7, t6
    li a0, -2048
    li a1, 0xffffffff
    beqz a0, end
    li t0, 0x12345800
    bnez t0, start
    li t1, 0x7fffffff
    li t2, 0x80000000
    j end
    .word start
end: ret
    .word end
    .word 0xdeadbeef

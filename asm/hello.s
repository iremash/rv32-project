    lui s0, 0x10000
    # Send the least significant byte first.
    li a0, 0x6c6c6548
    jal ra, print
    li a0, 0x000a0d6f
    jal ra, print
idle:
    j idle
print:
    lw t0, 4(s0)
    andi t0, t0, 1
    bnez t0, print
    sb a0, 0(s0)
    srli a0, a0, 8
    bnez a0, print
    ret
    .org 0x3fc
    nop

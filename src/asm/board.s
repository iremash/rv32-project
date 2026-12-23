    lui s0, 0x10000
    li s1, 1
    li s2, 64
    li s3, 500

heartbeat:
    sw s1, 12(s0)
    sw s2, 20(s0)
    li a0, 79               # O
    jal ra, send
    li a0, 75               # K
    jal ra, send
    li a0, 13
    jal ra, send
    li a0, 10
    jal ra, send

    lw t0, 16(s0)
wait_half_second:
    lw t1, 16(s0)
    sub t1, t1, t0
    bltu t1, s3, wait_half_second
    xori s1, s1, 1
    xori s2, s2, 128
    j heartbeat

send:
    lw t2, 4(s0)
    andi t2, t2, 1
    bnez t2, send
    sb a0, 0(s0)
    ret

    .org 0x3fc
    nop

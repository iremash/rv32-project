    lui s0, 0x10000
    li s1, 4000
    li s2, 0
step:
    mv a0, s2
    jal ra, brightness
    sw a0, 20(s0)
    li t0, 255
    beq a0, t0, done
    lw t0, 16(s0)
wait:
    lw t1, 16(s0)
    sub t1, t1, t0
    bltu t1, s1, wait
    addi s2, s2, 1
    j step
done:
    j done

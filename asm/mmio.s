    lui s0, 0x10000
    li t0, 42
    sw t0, 0(zero)
    li t0, 1
    sb t0, 12(s0)            # LED 0 on
    li t0, 64
    sb t0, 20(s0)            # 25% PWM
    li t0, 1
    sw t0, 28(s0)            # Buzzer on

    li a0, 79               # O
    jal ra, send
    li a0, 75               # K
    jal ra, send
    li a0, 10
    jal ra, send

    lw t0, 16(s0)
wait_ms:
    lw t1, 16(s0)
    sub t1, t1, t0
    beqz t1, wait_ms
    li t0, 192
    sw t0, 20(s0)            # 75% PWM
    sw zero, 12(s0)
    sw zero, 28(s0)

    lw t0, 0(zero)
    li t1, 42
    bne t0, t1, fail
    lw t0, 32(s0)            # Unmapped register
    bnez t0, fail
    sh t1, 13(s0)            # Misaligned store must not touch LEDs
    lbu t0, 12(s0)
    bnez t0, fail

    li t2, 17               # "ALARM 07:30\nSTOP\n"
    li t3, 4                # Store received bytes in RAM
receive:
    lw t0, 4(s0)
    andi t0, t0, 2
    beqz t0, receive
    lbu t1, 8(s0)
    sb t1, 0(t3)
    addi t3, t3, 1
    addi t2, t2, -1
    bnez t2, receive
    lw t0, 4(s0)
    andi t0, t0, 2
    bnez t0, fail

wait_pressed:
    lw t0, 24(s0)
    li t1, 1
    bne t0, t1, wait_pressed
wait_released:
    lw t0, 24(s0)
    bnez t0, wait_released
    ebreak
fail:
    ecall

send:
    lw t0, 4(s0)
    andi t0, t0, 1
    bnez t0, send
    sb a0, 0(s0)
    ret

    .org 0x3fc
    nop

# Persistent registers
# s0 MMIO, s1 time base (ms), s2 minute of day, s3 armed minute (-1 if disarmed)
# s4 state (0 idle, 1 sunrise, 2 signal), s5 phase timestamp, s6 gamma index
# s7 line length, s8 previous button state
# RAM 0..15 UART line, 16 DC Q8, 20 sum, 24 samples, 28 background,
# 32 cooldown, 36 loud latch, 40 nightly peak, 44 nightly clap count.
    lui s0, 0x10000
    lw s1, 16(s0)
    li s2, 0
    li s3, -1
    li s4, 0
    li s7, 0
    li s8, 0
    li t0, 16
init_audio:
    sw zero, 0(t0)
    addi t0, t0, 4
    li t1, 48
    bltu t0, t1, init_audio

loop:
    lw s9, 16(s0)
    sub t1, s9, s1
    li t2, 60000
    bltu t1, t2, poll_uart
    add s1, s1, t2
    addi s2, s2, 1
    li t0, 1440
    bltu s2, t0, minute
    li s2, 0
minute:
    jal ra, log_minute
    beq s3, s2, begin_sunrise

poll_uart:
    lw t0, 4(s0)
    andi t0, t0, 2
    beqz t0, poll_audio
    lbu t0, 8(s0)
    li t1, 13
    beq t0, t1, end_line
    li t1, 10
    beq t0, t1, end_line
    li t1, 11
    bltu t1, s7, poll_audio
    beq t1, s7, overlong
    sb t0, 0(s7)
overlong:
    addi s7, s7, 1
    j poll_audio
end_line:
    beqz s7, poll_audio
    jal ra, command
    li s7, 0
    li t0, 1
    beq a0, t0, wake
    li t0, 2
    beq a0, t0, begin_sunrise

poll_audio:
    li t0, 2
    bne s4, t0, measure_audio
    sub t0, s9, s5
    andi t0, t0, 1023
    li t1, 640
    bgeu t0, t1, measure_audio
    # The buzzer rings for 512 ms. Skip those samples and 128 ms of settling.
    lw t0, 32(s0)
    beqz t0, poll_buttons
    lw t0, 36(s0)
    sw zero, 20(zero)
    sw zero, 24(zero)
    j poll_buttons
measure_audio:
    jal ra, audio
    li t0, 2
    bne s4, t0, poll_buttons
    bnez a0, wake
poll_buttons:
    lw t0, 24(s0)
    xor t1, t0, s8
    and t1, t1, t0
    mv s8, t0
    beqz s4, loop
    bnez t1, wake
    sub t1, s9, s5
    li t2, 2
    beq s4, t2, signal_timer
    li t2, 4000
    bltu t1, t2, loop
    add s5, s5, t2
    addi s6, s6, 1
    mv a0, s6
    jal ra, brightness
    sw a0, 20(s0)
    li t0, 15
    bltu s6, t0, loop
    li s4, 2
    li t0, 1
    sw t0, 28(s0)
    mv s5, s9
    j loop
signal_timer:
    li t0, 120000
    bgeu t1, t0, no_reaction
    srli t1, t1, 9
    andi t1, t1, 1
    xori t1, t1, 1
    sw t1, 28(s0)
    j loop
no_reaction:
    jal ra, clear_outputs
    li a0, 0x45524f4e        # NORE
    jal ra, print
    li a0, 0x20544341        # ACT followed by space
    jal ra, print
    jal ra, print_time
    jal ra, newline
    j loop

begin_sunrise:
    bnez s4, loop
    li s3, -1                # One alarm per ALARM command
    li s4, 1
    li s6, 0
    sw zero, 20(s0)
    mv s5, s9
    j loop
wake:
    beqz s4, loop
    jal ra, clear_outputs
    li a0, 0x454b4f57        # WOKE
    jal ra, print
    li a0, 0x0050555f        # _UP
    jal ra, print
    jal ra, newline
    j loop
clear_outputs:
    sw zero, 20(s0)
    sw zero, 28(s0)
    li s4, 0
    ret

# a0 = 1 STOP, 2 ALARM due now, 0 otherwise.
command:
    li a0, 0
    li t0, 4
    bne s7, t0, parse_time
    lw t0, 0(zero)
    li t1, 0x504f5453
    bne t0, t1, command_done
    li s3, -1
    li a0, 1
    ret
parse_time:
    lw t0, 0(zero)
    li t1, 0x454d4954        # TIME
    beq t0, t1, set_clock
    li t1, 0x52414c41        # ALAR
    bne t0, t1, command_done
    li t0, 11
    bne s7, t0, command_done
    lhu t0, 4(zero)
    li t1, 0x204d            # M and space
    bne t0, t1, command_done
    li a1, 6
    j digits
set_clock:
    li t0, 10
    bne s7, t0, command_done
    lbu t0, 4(zero)
    li t1, 32
    bne t0, t1, command_done
    li a1, 5
digits:
    lbu t0, 2(a1)
    li t1, 58
    bne t0, t1, command_done
    lbu t0, 0(a1)
    lbu t1, 1(a1)
    lbu t2, 3(a1)
    lbu t3, 4(a1)
    addi t0, t0, -48
    addi t1, t1, -48
    addi t2, t2, -48
    addi t3, t3, -48
    li t4, 10
    bgeu t0, t4, command_done
    bgeu t1, t4, command_done
    bgeu t2, t4, command_done
    bgeu t3, t4, command_done
    slli t5, t0, 3
    slli t0, t0, 1
    add t0, t0, t5
    add t0, t0, t1
    li t4, 24
    bgeu t0, t4, command_done
    slli t5, t2, 3
    slli t2, t2, 1
    add t2, t2, t5
    add t2, t2, t3
    li t4, 60
    bgeu t2, t4, command_done
    slli t1, t0, 6
    slli t0, t0, 2
    sub t1, t1, t0
    add t1, t1, t2
    li t0, 5
    beq a1, t0, apply_clock
    mv s3, t1
    bne s3, s2, command_done
    li a0, 2
    ret
apply_clock:
    mv s2, t1
    lw s1, 16(s0)
    bne s3, s2, command_done
    li a0, 2
command_done:
    ret

# PDM detector. Use the mean of 512 rectified, DC-corrected samples.
audio:
    li a0, 0
    lw t0, 32(s0)
    beqz t0, audio_done
    lw t0, 36(s0)
    lw t1, 16(zero)
    slli t2, t0, 8
    sub t2, t2, t1
    srai t2, t2, 8
    add t1, t1, t2
    sw t1, 16(zero)
    srai t1, t1, 8
    sub t0, t0, t1
    bge t0, zero, amplitude
    sub t0, zero, t0
amplitude:
    lw t1, 20(zero)
    add t1, t1, t0
    sw t1, 20(zero)
    lw t0, 24(zero)
    addi t0, t0, 1
    sw t0, 24(zero)
    li t2, 512
    bltu t0, t2, audio_done
    sw zero, 20(zero)
    sw zero, 24(zero)
    srli t1, t1, 9
    lw t0, 40(zero)
    bgeu t0, t1, background
    sw t1, 40(zero)
background:
    lw t0, 28(zero)
    sub t2, t1, t0
    srai t3, t2, 4
    add t3, t0, t3
    sw t3, 28(zero)
    lw t4, 32(zero)
    beqz t4, hysteresis
    addi t4, t4, -1
    sw t4, 32(zero)
hysteresis:
    srli t3, t0, 3
    addi t3, t3, 32
    bge t2, t3, threshold
    sw zero, 36(zero)
    ret
threshold:
    lw t5, 36(zero)
    or t5, t5, t4
    bnez t5, audio_done
    srli t3, t0, 2
    addi t3, t3, 64
    blt t2, t3, audio_done
    li t0, 1
    sw t0, 36(zero)
    li t0, 40
    sw t0, 32(zero)
    lw t0, 44(zero)
    addi t0, t0, 1
    sw t0, 44(zero)
    mv a4, ra
    li a0, 0x50414c43        # CLAP
    jal ra, print
    jal ra, newline
    mv ra, a4
    li a0, 1
audio_done:
    ret

log_minute:
    mv a3, ra
    li a0, 0x204e
    jal ra, print
    jal ra, print_time
    li a0, 0x61657020        # " pea"
    jal ra, print
    li a0, 0x3d6b            # "k="
    jal ra, print
    lw a1, 40(zero)
    jal ra, print_number
    li a0, 0x746e6320        # " cnt"
    jal ra, print
    li a0, 61
    jal ra, print
    lw a1, 44(zero)
    jal ra, print_number
    jal ra, newline
    sw zero, 40(zero)
    sw zero, 44(zero)
    jalr zero, a3, 0

print_time:
    mv a6, ra
    mv a1, s2
    li t1, 60
    li t2, 0
hours:
    bltu a1, t1, hours_done
    sub a1, a1, t1
    addi t2, t2, 1
    j hours
hours_done:
    mv t3, a1
    mv a1, t2
    jal ra, two_digits
    li a0, 58
    jal ra, print
    mv a1, t3
    jal ra, two_digits
    jalr zero, a6, 0

print_number:
    mv a7, ra
    li a2, 100000
    jal ra, print_digit
    li a2, 10000
    jal ra, print_digit
    li a2, 1000
    jal ra, print_digit
    li a2, 100
    jal ra, print_digit
    mv ra, a7
two_digits:
    mv a7, ra
    li a2, 10
    jal ra, print_digit
    addi a0, a1, 48
    mv ra, a7
    j print

print_digit:
    li a0, 48
digit_loop:
    bltu a1, a2, print
    sub a1, a1, a2
    addi a0, a0, 1
    j digit_loop
newline:
    li a0, 0x0a0d
print:
    lw t0, 4(s0)
    andi t0, t0, 1
    bnez t0, print
    sb a0, 0(s0)
    srli a0, a0, 8
    bnez a0, print
    ret

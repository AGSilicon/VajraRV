.section .text.start
.global _start
_start:
    li s0, 0x10000000
    li s1, 0x18000
    li a0, -17
    li a1, 5
    div t0, a0, a1
    li t1, -3
    bne t0, t1, fail
    rem t0, a0, a1
    li t1, -2
    bne t0, t1, fail
    div t0, a0, zero
    li t1, -1
    bne t0, t1, fail
    remu t0, a0, zero
    bne t0, a0, fail
    li t2, 0x80000000
    div t0, t2, t1
    bne t0, t2, fail
    mulhsu t0, t2, t1
    bne t0, t2, fail
    mulhu t0, t1, t1
    li t3, -2
    bne t0, t3, fail
    sw zero, 0(s1)
    sb a0, 1(s1)
    sh a0, 2(s1)
    lh t0, 2(s1)
    bne t0, a0, fail
    lbu t0, 1(s1)
    li t1, 239
    bne t0, t1, fail
    lw t0, 0(s1)
    sw t0, 8(s0)
    lw t1, 8(s0)
    li t2, 0xffefef00
    bne t1, t2, fail
    la t0, handler
    csrw mtvec, t0
    li s2, 0
    ecall
    li t0, 1
    bne s2, t0, fail
    j pass
fail:
    sw zero, 4(s0)
pass:
    sw t0, 4(s0)
    j fail
.balign 4
handler:
    csrr t0, mcause
    li t1, 11
    bne t0, t1, fail
    csrr t0, mepc
    addi t0, t0, 4
    csrw mepc, t0
    li s2, 1
    mret

/* SPDX-License-Identifier: GPL-2.0-only
 *
 * DFRoot v4.7 one-shot init-domain helper for CET-AL00.
 * It enables only the three trace events consumed by Sesame's Timer route.
 * The resulting .data section must be exactly 0x1d0 bytes.
 */
    .arch armv8-a

    .equ SIGCHLD,       17
    .equ O_WRONLY,      1
    .equ O_CREAT,       0100
    .equ O_EXCL,        0200
    .equ O_CLOEXEC,     02000000
    .equ SYS_openat,    56
    .equ SYS_write,     64
    .equ SYS_exit,      93
    .equ SYS_gettid,    178
    .equ SYS_clone,     220

    .macro movl reg, value
        movz \reg, ((\value) & 0xffff)
        movk \reg, (((\value) >> 16) & 0xffff), lsl #16
    .endm

    .data
    .global trace_bridge_data
trace_bridge_data:

mutex_file:
    .asciz "/dev/df"
trace_set_event:
    .asciz "/sys/kernel/tracing/set_event"
event_cache_alloc:
    .ascii "kmem:kmem_cache_alloc\n"
event_cache_alloc_end:

    /* exp.c overwrites this 64-byte slot with the unused KO target path. */
    .org trace_bridge_data + 0x47
ko_target:
    .skip 64, 0

    /* Preserve the installed v4.7 libcxx_ko_target_off symbol location. */
    .org trace_bridge_data + 0x88
    .int ko_target - trace_bridge_data

    /* Preserve the installed v4.7 libcxx_start symbol location. */
    .org trace_bridge_data + 0x90
trace_bridge_start:
    stp     x0, x1, [sp, #-16]!
    stp     x2, x3, [sp, #-16]!
    stp     x4, x5, [sp, #-16]!
    stp     x6, x7, [sp, #-16]!
    stp     x8, x9, [sp, #-16]!
    stp     x28, x29, [sp, #-16]!
    str     x30, [sp, #-16]!

    /* Only init's main thread may launch the bridge. */
    mov     x8, SYS_gettid
    svc     0
    cmp     w0, 1
    bne     return_to_init

    /* One-shot mutex. */
    mov     x0, -100
    adr     x1, mutex_file
    movl    x2, (O_CREAT|O_EXCL|O_CLOEXEC)
    mov     x3, xzr
    mov     x8, SYS_openat
    svc     0
    tbnz    w0, 31, return_to_init

    /* Fork a worker and return init to the displaced instruction quickly. */
    mov     x0, SIGCHLD
    mov     x1, xzr
    mov     x2, xzr
    mov     x3, xzr
    mov     x4, xzr
    mov     x8, SYS_clone
    svc     0
    cbnz    w0, return_to_init

    mov     x0, -100
    adr     x1, trace_set_event
    movl    x2, (O_WRONLY|O_CLOEXEC)
    mov     x8, SYS_openat
    svc     0
    mov     x9, x0
    tbnz    w9, 31, worker_exit

    mov     x0, x9
    adr     x1, event_cache_alloc
    mov     x2, event_cache_alloc_end - event_cache_alloc
    mov     x8, SYS_write
    svc     0

    mov     x0, x9
    adr     x1, event_page_free
    mov     x2, event_page_free_end - event_page_free
    mov     x8, SYS_write
    svc     0

    mov     x0, x9
    adr     x1, event_page_alloc
    mov     x2, event_page_alloc_end - event_page_alloc
    mov     x8, SYS_write
    svc     0

worker_exit:
    mov     x0, 0
    mov     x8, SYS_exit
    svc     0

return_to_init:
    ldr     x30, [sp], 16
    ldp     x28, x29, [sp], 16
    ldp     x8, x9, [sp], 16
    ldp     x6, x7, [sp], 16
    ldp     x4, x5, [sp], 16
    ldp     x2, x3, [sp], 16
    ldp     x0, x1, [sp], 16
    b       first_inst_copy

event_page_free:
    .ascii "kmem:mm_page_free\n"
event_page_free_end:
event_page_alloc:
    .ascii "kmem:mm_page_alloc\n"
event_page_alloc_end:

    /* DFRoot patch_hook() writes the displaced instruction and branch here. */
    .org trace_bridge_data + 0x1c8
first_inst_copy:
    .word 0xa9be7bfd
jump_back:
    .word 0x14000001

    .org trace_bridge_data + 0x1d0
trace_bridge_end:

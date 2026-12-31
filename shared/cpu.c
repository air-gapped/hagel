// Runs before all else, also before Blood's own start, which already needs these instructions: says what is missing
// instead of dying with SIGILL. Plain x86-64 only, and no libc.
#include <cpuid.h>

enum { WRITE = 1, EXIT_GROUP = 231, SAVES_WIDE_REGISTERS = 6 };

#define PLAIN __attribute__((target("arch=x86-64"), used))

PLAIN static long system_call(long number, long a, long b, long c) {
    long r;
    __asm__ volatile("syscall" : "=a"(r) : "a"(number), "D"(a), "S"(b), "d"(c) : "rcx", "r11", "memory");
    return r;
}

PLAIN static void require_cpu(void) {
    unsigned a, b = 0, c = 0, d, low = 0, high, more = 0;
    int is_enough = __get_cpuid(1, &a, &b, &c, &d) && (c & bit_FMA) && (c & bit_F16C) && (c & bit_OSXSAVE);
    if (is_enough) {
        __asm__ volatile("xgetbv" : "=a"(low), "=d"(high) : "c"(0));
        is_enough = (low & SAVES_WIDE_REGISTERS) == SAVES_WIDE_REGISTERS;
    }
    is_enough = is_enough && __get_cpuid_count(7, 0, &a, &b, &c, &d) && (b & bit_AVX2) && (b & bit_BMI) && (b & bit_BMI2);
    is_enough = is_enough && __get_cpuid(0x80000001, &a, &b, &more, &d) && (more & bit_LZCNT);
    if (is_enough) return;
    static const char message[] = "{\"level\":\"error\",\"msg\":\"this CPU lacks AVX2, FMA or BMI2, which hagel needs (x86-64-v3); run it on another machine\"}\n";
    system_call(WRITE, 1, (long)message, sizeof message - 1);
    system_call(EXIT_GROUP, 1, 0, 0);
}

// The first of the start functions; musl does not run .preinit_array.
__attribute__((section(".init_array.00000"), used)) static void (*first)(void) = require_cpu;

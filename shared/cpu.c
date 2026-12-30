// Runs before all else, also before Blood's own start, which already needs these instructions: says what is missing
// instead of dying with SIGILL. Plain x86-64 only, and no libc.
#include <cpuid.h>

#define PLAIN __attribute__((target("arch=x86-64"), used))

PLAIN static long call(long n, long a, long b, long c) {
    long r;
    __asm__ volatile("syscall" : "=a"(r) : "a"(n), "D"(a), "S"(b), "d"(c) : "rcx", "r11", "memory");
    return r;
}

PLAIN static void check(void) {
    unsigned a, b = 0, c = 0, d, low = 0, high, more = 0;
    int ok = __get_cpuid(1, &a, &b, &c, &d) && (c & bit_FMA) && (c & bit_F16C) && (c & bit_OSXSAVE);
    if (ok) {
        __asm__ volatile("xgetbv" : "=a"(low), "=d"(high) : "c"(0));
        ok = (low & 6) == 6; // the system saves the wide registers too
    }
    ok = ok && __get_cpuid_count(7, 0, &a, &b, &c, &d) && (b & bit_AVX2) && (b & bit_BMI) && (b & bit_BMI2);
    ok = ok && __get_cpuid(0x80000001, &a, &b, &more, &d) && (more & bit_LZCNT);
    if (ok) return;
    static const char say[] = "{\"level\":\"error\",\"msg\":\"this CPU lacks AVX2, FMA or BMI2, which hagel needs (x86-64-v3); run it on another machine\"}\n";
    call(1, 1, (long)say, sizeof say - 1);
    call(231, 1, 0, 0);
}

// The first of the start functions; musl does not run .preinit_array.
__attribute__((section(".init_array.00000"), used)) static void (*first)(void) = check;

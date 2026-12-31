// Runs before all else, also before Blood's own start, which already needs these instructions: says what is missing
// instead of dying with SIGILL. Plain x86-64 only, and no libc.
#include <cpuid.h>

enum { WRITE = 1, EXIT_GROUP = 231, SAVES_WIDE_REGISTERS = 6 };

#define PLAIN __attribute__((target("arch=x86-64"), used))

PLAIN static long system_call(long number, long first, long second, long third) {
    long result;
    __asm__ volatile("syscall" : "=a"(result) : "a"(number), "D"(first), "S"(second), "d"(third) : "rcx", "r11", "memory");
    return result;
}

PLAIN static void require_cpu(void) {
    unsigned eax, ebx = 0, ecx = 0, edx, saved_registers = 0, unused, extended_ecx = 0;
    int is_enough = __get_cpuid(1, &eax, &ebx, &ecx, &edx) && (ecx & bit_FMA) && (ecx & bit_F16C) && (ecx & bit_OSXSAVE);
    if (is_enough) {
        __asm__ volatile("xgetbv" : "=a"(saved_registers), "=d"(unused) : "c"(0));
        is_enough = (saved_registers & SAVES_WIDE_REGISTERS) == SAVES_WIDE_REGISTERS;
    }
    is_enough = is_enough && __get_cpuid_count(7, 0, &eax, &ebx, &ecx, &edx) && (ebx & bit_AVX2) && (ebx & bit_BMI) && (ebx & bit_BMI2);
    is_enough = is_enough && __get_cpuid(0x80000001, &eax, &ebx, &extended_ecx, &edx) && (extended_ecx & bit_LZCNT);
    if (is_enough) return;
    static const char message[] = "{\"level\":\"error\",\"msg\":\"this CPU lacks one of AVX2, FMA, F16C, BMI1, BMI2 and LZCNT, which hagel needs (x86-64-v3); run it on another machine\"}\n";
    system_call(WRITE, 1, (long)message, sizeof message - 1);
    system_call(EXIT_GROUP, 1, 0, 0);
}

// The first of the start functions; musl does not run .preinit_array.
__attribute__((section(".init_array.00000"), used)) static void (*first)(void) = require_cpu;

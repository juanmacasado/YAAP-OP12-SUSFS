// SPDX-License-Identifier: GPL-3.0-or-later
// Minimal SUSFS 2.x client: only the call this module needs.
//   susfsctl hide 0|1   hide root mounts from the mount lists of non-su processes
// Exit status: 0 done, 1 usage, 2 the kernel has no SUSFS, 3 SUSFS refused it.
// No libc: a static arm64 binary of a few KB.
typedef unsigned long ul;

#define KSU_MAGIC 0xDEADBEEFUL
#define SUSFS_MAGIC 0xFAFAFAFAUL
#define CMD_HIDE_SUS_MNTS 0x55561UL
#define NO_ANSWER 0x7fffffff // stays in err when nobody handles the call

static long sys(long n, ul a, ul b, ul c, ul d) {
    register long x8 asm("x8") = n;
    register ul x0 asm("x0") = a, x1 asm("x1") = b, x2 asm("x2") = c, x3 asm("x3") = d;
    asm volatile("svc 0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory", "cc");
    return (long)x0;
}
// KernelSU takes this reboot(2) by its magic number. Without KernelSU the
// kernel rejects the magic with EINVAL; it can never reboot the phone.
static void call(ul cmd, void *info) { sys(142, KSU_MAGIC, SUSFS_MAGIC, cmd, (ul)info); }
static int result(int err) { return err == 0 ? 0 : err == NO_ANSWER ? 2 : 3; }
static int eq(const char *a, const char *b) {
    while (*a && *a == *b) a++, b++;
    return *a == *b;
}

static struct { _Bool enabled; int err; } hide;

__attribute__((used)) int run(ul *sp) {
    long argc = (long)sp[0];
    char **argv = (char **)(sp + 1);
    if (argc != 3) return 1;
    if (eq(argv[1], "hide") && (eq(argv[2], "0") || eq(argv[2], "1"))) {
        hide.enabled = argv[2][0] == '1';
        hide.err = NO_ANSWER;
        call(CMD_HIDE_SUS_MNTS, &hide);
        return result(hide.err);
    }
    return 1;
}
__attribute__((naked, noreturn)) void _start(void) {
    asm("mov x0, sp\n bl run\n mov x8, #93\n svc 0");
}

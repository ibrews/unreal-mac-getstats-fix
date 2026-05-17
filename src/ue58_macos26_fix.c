/*
 * ue58_macos26_fix.c
 *
 * Runtime workaround for the Unreal Engine 5.8 (and 5.6/5.7)
 * FMacPlatformMemory::GetStats() stack overflow crash on macOS 26
 * (Tahoe). Identical observable behavior to the upstream fix in
 * EpicGames/UnrealEngine commit c514b9e6fb (Jira UE-379473), but
 * applied via DYLD_INSERT_LIBRARIES at launch — no source rebuild
 * required.
 *
 * THE BUG
 *   UE passes sizeof(struct) (a byte count, ~76) as the count
 *   argument to host_statistics64() and task_info(). The Mach API
 *   expects the count in units of integer_t (4 bytes), not bytes.
 *   Older macOS kernels were lenient and only wrote sizeof(struct)
 *   worth of data. macOS 26's kernel writes closer to the
 *   caller-claimed capacity, overrunning the caller's stack buffer
 *   and tripping the stack canary on return. SIGABRT, every launch.
 *
 * THE FIX
 *   Interpose both syscalls. If the caller's count looks like a
 *   byte count (> the relevant *_COUNT macro), divide by
 *   sizeof(integer_t) to convert it back to an int count before
 *   forwarding to the real kernel call. Correct callers (count
 *   already <= *_COUNT) pass through unchanged.
 *
 * REQUIREMENTS
 *   - Target binary is NOT hardened-runtime-signed with library
 *     validation enforced. UE 5.8's UnrealEditor is ad-hoc signed,
 *     so this is satisfied.
 *   - SIP disabled OR target is a third-party (non-Apple) binary.
 *
 * See README for build and usage.
 */

#include <mach/mach.h>
#include <mach/host_info.h>
#include <mach/task_info.h>
#include <mach/mach_host.h>

struct dyld_interpose {
    const void *replacement;
    const void *replacee;
};

static kern_return_t fix_host_statistics64(host_t host, host_flavor_t flavor,
                                            host_info64_t info,
                                            mach_msg_type_number_t *count) {
    if (flavor == HOST_VM_INFO64 && count && *count > HOST_VM_INFO64_COUNT) {
        *count = *count / sizeof(integer_t);
    }
    return host_statistics64(host, flavor, info, count);
}

static kern_return_t fix_task_info(task_name_t task, task_flavor_t flavor,
                                    task_info_t info,
                                    mach_msg_type_number_t *count) {
    if (flavor == TASK_VM_INFO && count && *count > TASK_VM_INFO_COUNT) {
        *count = *count / sizeof(integer_t);
    }
    return task_info(task, flavor, info, count);
}

__attribute__((used, section("__DATA,__interpose")))
static const struct dyld_interpose ue58_interposers[] = {
    { (const void *)&fix_host_statistics64, (const void *)&host_statistics64 },
    { (const void *)&fix_task_info,         (const void *)&task_info         },
};

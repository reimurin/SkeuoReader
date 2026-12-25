/*
 * ios6_compat.c - C compatibility shim for running modern Rust std + pure-Rust
 * TLS/crypto on iOS 6.0-6.1.6 (ARMv7 Cortex-A9).
 */

#include <errno.h>
#include <mach/mach_time.h>
#include <stdint.h>
#include <stdlib.h>
#include <sys/time.h>
#include <time.h>

#ifndef CLOCK_REALTIME
#define CLOCK_REALTIME 0
#endif
#ifndef CLOCK_MONOTONIC
#define CLOCK_MONOTONIC 6
#endif

int clock_gettime(int clk_id, struct timespec *tp) {
    if (!tp) {
        errno = EINVAL;
        return -1;
    }
    if (clk_id == CLOCK_MONOTONIC) {
        static mach_timebase_info_data_t info = {0, 0};
        if (info.denom == 0) {
            mach_timebase_info(&info);
        }
        uint64_t ticks = mach_absolute_time();
        uint64_t nanos = (ticks * info.numer) / info.denom;
        tp->tv_sec = (time_t)(nanos / 1000000000ULL);
        tp->tv_nsec = (long)(nanos % 1000000000ULL);
        return 0;
    }
    struct timeval tv;
    if (gettimeofday(&tv, NULL) != 0) {
        return -1;
    }
    tp->tv_sec = tv.tv_sec;
    tp->tv_nsec = (long)tv.tv_usec * 1000L;
    return 0;
}

int getentropy(void *buf, size_t buflen) {
    if (!buf || buflen > 256) {
        errno = EIO;
        return -1;
    }
    arc4random_buf(buf, buflen);
    return 0;
}

int CCRandomGenerateBytes(void *bytes, size_t count) {
    if (!bytes) {
        return -4300;
    }
    arc4random_buf(bytes, count);
    return 0;
}

#include <fcntl.h>
#include <limits.h>
#include <sys/stat.h>
#include <stdio.h>

#ifndef AT_FDCWD
#define AT_FDCWD -2
#endif
#ifndef AT_SYMLINK_NOFOLLOW
#define AT_SYMLINK_NOFOLLOW 0x0020
#endif

int fstatat(int dirfd, const char *path, struct stat *buf, int flag) {
    if (!path || !buf) {
        errno = EINVAL;
        return -1;
    }
    char full[PATH_MAX];
    const char *target = path;
    if (path[0] != '/' && dirfd != AT_FDCWD) {
        char base[PATH_MAX];
        if (fcntl(dirfd, F_GETPATH, base) != 0) {
            return -1;
        }
        int n = snprintf(full, sizeof(full), "%s/%s", base, path);
        if (n <= 0 || n >= (int)sizeof(full)) {
            errno = ENAMETOOLONG;
            return -1;
        }
        target = full;
    }
    if (flag & AT_SYMLINK_NOFOLLOW) {
        return lstat(target, buf);
    }
    return stat(target, buf);
}

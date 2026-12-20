/* Preloaded into three programs of the picture session (previews/session.sh), never installed.
 *
 *   sway   announces xdg_wm_base 5; Hyprland's nested backend binds 6. wlroots has 6, so
 *          ask it for that.
 *   the shell, with PREVIEW_CLOCK=<unix time>: the bar's clock stands still, so every
 *          picture shows the same time. Only the wall clock: timers use the monotonic one.
 *   PREVIEW_HOLD=<file>: the wall clock stops once that file exists. btop no longer uses
 *          it (session.sh): with its clock stopped it hung at the first theme switch.
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdint.h>
#include <stdlib.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

void *wlr_xdg_shell_create(void *display, uint32_t version) {
    void *(*real)(void *, uint32_t) = dlsym(RTLD_NEXT, "wlr_xdg_shell_create");
    return real(display, version < 6 ? 6 : version);
}

static int real_gettime(clockid_t id, struct timespec *ts) {
    static int (*real)(clockid_t, struct timespec *);
    if (!real) real = dlsym(RTLD_NEXT, "clock_gettime");
    return real(id, ts);
}

/* 1 and the stopped time in *ts when the wall clock stands still, else 0. */
static int stopped(struct timespec *ts) {
    static struct timespec held;
    const char *clock = getenv("PREVIEW_CLOCK"), *hold = getenv("PREVIEW_HOLD");
    if (!held.tv_sec) {
        if (clock) held.tv_sec = (time_t)atoll(clock);
        else if (hold && access(hold, F_OK) == 0) real_gettime(CLOCK_REALTIME, &held);
        else return 0;
    }
    *ts = held;
    return 1;
}

int clock_gettime(clockid_t id, struct timespec *ts) {
    if ((id == CLOCK_REALTIME || id == CLOCK_REALTIME_COARSE) && stopped(ts)) return 0;
    return real_gettime(id, ts);
}

int gettimeofday(struct timeval *restrict tv, void *restrict tz) {
    struct timespec ts;
    (void)tz;
    clock_gettime(CLOCK_REALTIME, &ts);
    tv->tv_sec = ts.tv_sec;
    tv->tv_usec = ts.tv_nsec / 1000;
    return 0;
}

time_t time(time_t *t) {
    struct timespec ts;
    clock_gettime(CLOCK_REALTIME, &ts);
    if (t) *t = ts.tv_sec;
    return ts.tv_sec;
}

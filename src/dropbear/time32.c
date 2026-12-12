/* Time calls for kernel 2.6.35: the toolchain's libc uses 64-bit time syscalls the camera kernel lacks.
   Linked with -Wl,--wrap=... so every call in dropbear and in libc lands here and uses the old syscalls. */
#include <sys/syscall.h>
#include <sys/select.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

struct tv32 { long s, us; };
struct ts32 { long s, ns; };
/* ARM EABI numbers, fixed by the kernel ABI */
#define NR_GETTIMEOFDAY 78
#define NR_NEWSELECT 142
#define NR_NANOSLEEP 162
#define NR_CLOCK_GETTIME 263

int __wrap_select(int n, fd_set *r, fd_set *w, fd_set *e, struct timeval *tv) {
  struct tv32 t, *p = 0;
  if (tv) { t.s = tv->tv_sec; t.us = tv->tv_usec; p = &t; }
  int ret = syscall(NR_NEWSELECT, n, r, w, e, p);
  if (tv) { tv->tv_sec = t.s; tv->tv_usec = t.us; }
  return ret;
}
int __wrap_clock_gettime(clockid_t c, struct timespec *ts) {
  struct ts32 t; int ret = syscall(NR_CLOCK_GETTIME, c, &t);
  if (ret == 0) { ts->tv_sec = t.s; ts->tv_nsec = t.ns; }
  return ret;
}
int __wrap_gettimeofday(struct timeval *tv, void *tz) {
  struct tv32 t; int ret = syscall(NR_GETTIMEOFDAY, &t, tz);
  if (ret == 0 && tv) { tv->tv_sec = t.s; tv->tv_usec = t.us; }
  return ret;
}
time_t __wrap_time(time_t *out) {
  struct tv32 t; syscall(NR_GETTIMEOFDAY, &t, 0);
  if (out) *out = t.s;
  return t.s;
}
int __wrap_nanosleep(const struct timespec *req, struct timespec *rem) {
  struct ts32 a = { req->tv_sec, req->tv_nsec }, b = { 0, 0 };
  int ret = syscall(NR_NANOSLEEP, &a, &b);
  if (rem) { rem->tv_sec = b.s; rem->tv_nsec = b.ns; }
  return ret;
}

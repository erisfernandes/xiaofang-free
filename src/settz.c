/* Sets the kernel time zone offset (sys_tz). The camera chip applies it to the date and time drawn on the video,
   and busybox has no tool for it. start.sh keeps the clock in local time and sets this to 0.
   Usage: settz <minutes east of UTC> */
#include <stdio.h>
#include <stdlib.h>
#include <sys/syscall.h>
#include <unistd.h>

struct tz_old { int minuteswest, dsttime; };

int main(int argc, char **argv) {
  if (argc != 2) { fprintf(stderr, "usage: settz <minutes east of UTC>\n"); return 2; }
  struct tz_old tz = { -atoi(argv[1]), 0 };
  if (syscall(__NR_settimeofday, NULL, &tz) < 0) { perror("settimeofday"); return 1; }
  return 0;
}

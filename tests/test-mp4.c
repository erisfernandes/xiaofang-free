/* Feeds an Annex B H.264 file through src/mp4.h, one frame per slice, 30 fps.
   Usage: test-mp4 in.h264 out.mp4 (tests/test-mp4.sh makes the input with ffmpeg and checks the result) */
#include "../src/mp4.h"
int main(int argc, char **argv) {
  FILE *in = fopen(argv[1], "rb"); static unsigned char d[1 << 24]; int n = fread(d, 1, sizeof d, in);
  struct mp4 m; if (!mp4_open(&m, argv[2], 320, 240)) return 1;
  int s = -1; unsigned ts = 0;
  for (int i = 0; i + 2 <= n; i++) {
    int at_end = i + 2 == n, start = !at_end && d[i] == 0 && d[i + 1] == 0 && d[i + 2] == 1;
    if (!start && !at_end) continue;
    if (s >= 0) {
      int e = at_end ? n : (i > 0 && d[i - 1] == 0 ? i - 1 : i), t = d[s] & 0x1f;
      mp4_nal(&m, d + s, e - s);
      if (t == 1 || t == 5) { mp4_frame_end(&m, ts, t == 5); ts += 3000; }
    }
    s = i + 3; i += 2;
  }
  return mp4_close(&m) ? 0 : 1;
}

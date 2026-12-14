/* xiaofang-free video server. One sensor frame feeds two encoders (high and low)
   and each one is served over RTSP: rtsp://<camera>/high and rtsp://<camera>/low (RTP over TCP).
   Usage: video [-p port] [-a user:ha1] [-l width height] [-g mic gain 0-100] [-b boost 1-8] [-n]
   Audio from the microphone goes as a second track (G.711 A-law, 8 kHz) when /dev/snd/pcmC0D0c opens.
   Recording: while /tmp/xf/rec holds "high|low <folder>" (written by rec.sh), that stream goes to the card in
   MP4 pieces of 5 minutes, each starting on a key frame.
   With -a, RTSP requires Digest authentication. ha1 is md5(user:xiaofang-free:password), so the password itself is never stored. The video path was measured on the device:
   see docs/ESTUDO-FANG-HACKS.md. */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <poll.h>
#include <sys/syscall.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <unistd.h>
#include <linux/videodev2.h>
#include <sound/asound.h>
#include <time.h>
#include <pthread.h>
#include "md5.h"
#include "mp4.h"

/* ---------- Sonix V4L2 ---------- */
struct sbuf { /* Sonix v4l2_buffer: 24 bytes longer than the standard one */
  unsigned index, type, bytesused, flags, field, ts_sec, ts_usec, timecode[4], sequence, memory;
  unsigned long m; unsigned length, input, reserved, extra[6];
};
#define S_QUERYBUF 0xc05c5609u
#define S_QBUF 0xc05c560fu
#define S_DQBUF 0xc05c5611u
#define CAP V4L2_BUF_TYPE_VIDEO_CAPTURE
#define OUT V4L2_BUF_TYPE_VIDEO_OUTPUT
#define SENSOR_W 1920
#define SENSOR_H 1080

static void die(const char *what) { fprintf(stderr, "%s: %s\n", what, strerror(errno)); exit(1); }
static void xioctl(int fd, unsigned long req, void *arg, const char *what) { if (ioctl(fd, req, arg) < 0) die(what); }
static struct sbuf buf(unsigned type, unsigned mem, unsigned i) {
  struct sbuf b; memset(&b, 0, sizeof b); b.type = type; b.memory = mem; b.index = i; return b;
}
static void set_ctrl(int fd, unsigned id, int v) { struct v4l2_control c = { id, v }; xioctl(fd, VIDIOC_S_CTRL, &c, "S_CTRL"); }
static void set_fps(int fd, unsigned type) {
  struct v4l2_streamparm p; memset(&p, 0, sizeof p);
  p.type = type; p.parm.capture.timeperframe.numerator = 1; p.parm.capture.timeperframe.denominator = 30;
  xioctl(fd, VIDIOC_S_PARM, &p, "S_PARM");
}
static void set_fmt(int fd, unsigned type, unsigned w, unsigned h, unsigned pf, unsigned field, unsigned line, unsigned size, unsigned cs) {
  struct v4l2_format f; memset(&f, 0, sizeof f);
  f.type = type; f.fmt.pix.width = w; f.fmt.pix.height = h; f.fmt.pix.pixelformat = pf;
  f.fmt.pix.field = field; f.fmt.pix.bytesperline = line; f.fmt.pix.sizeimage = size; f.fmt.pix.colorspace = cs;
  xioctl(fd, VIDIOC_S_FMT, &f, "S_FMT");
}
static void reqbufs(int fd, unsigned type, unsigned mem, unsigned n) {
  struct v4l2_requestbuffers r; memset(&r, 0, sizeof r); r.count = n; r.type = type; r.memory = mem;
  xioctl(fd, VIDIOC_REQBUFS, &r, "REQBUFS");
}

/* 90 kHz RTP clock from the real time since start. Counting frames as if there were always 30
   drifts behind the audio when the sensor slows down (low light), and players stall to resync.
   Raw syscall 263 (32-bit clock_gettime): the toolchain's libc asks for the 64-bit one, absent in 2.6.35. */
static unsigned now90k(void) {
  static long s0 = -1; static unsigned base;
  struct { long sec, nsec; } t;
  if (syscall(263, 1 /* CLOCK_MONOTONIC */, &t) != 0) return base += 3000;   /* no clock: 30 fps as before */
  if (s0 < 0) s0 = t.sec;
  return base = (unsigned)(t.sec - s0) * 90000u + (unsigned)(t.nsec / 11111);   /* 11111 ns per tick */
}

/* ---------- Streams ---------- */
struct stream {
  const char *name; int fd; unsigned w, h; void *mem;
  unsigned char sps[64], pps[64]; int nsps, npps;
  unsigned short seq; unsigned ssrc;
  int qp, target, bytes, frames; /* rate control: bytes per second around target */
};
static struct stream st[2] = { { .name = "high", .fd = -1, .w = 1920, .h = 1080, .target = 300000 },
                              { .name = "low", .fd = -1, .w = 960, .h = 540, .target = 90000 } };
static void *sensor_mem[2]; static unsigned sensor_len[2];

static void open_encoder(struct stream *s, const char *dev) {
  s->fd = open(dev, O_RDWR); if (s->fd < 0) die(dev);
  set_ctrl(s->fd, 0x981900, 1); /* Sonix private controls, values copied from the stock server */
  set_ctrl(s->fd, 0x981901, 1);
  set_ctrl(s->fd, 0x981902, 0x80);
  set_fps(s->fd, OUT); set_fps(s->fd, CAP);
  set_fmt(s->fd, OUT, SENSOR_W, SENSOR_H, v4l2_fourcc('S', '4', '2', '0'), 0, 0, 0, 0);
  set_fmt(s->fd, CAP, s->w, s->h, V4L2_PIX_FMT_H264, 0, s->w * 3 / 2, s->w * s->h * 3 / 2, 3);
  reqbufs(s->fd, OUT, V4L2_MEMORY_USERPTR, 2);
  reqbufs(s->fd, CAP, V4L2_MEMORY_MMAP, 1);
  struct sbuf b = buf(CAP, V4L2_MEMORY_MMAP, 0);
  xioctl(s->fd, S_QUERYBUF, &b, "QUERYBUF");
  s->mem = mmap(0, b.length, PROT_READ | PROT_WRITE, MAP_SHARED, s->fd, b.m);
  if (s->mem == MAP_FAILED) die("mmap encoder");
  set_ctrl(s->fd, 0x990a66, 30); /* GOP */
  s->qp = 34;
  set_ctrl(s->fd, 0x990a5e, s->qp); /* QP */
  set_ctrl(s->fd, 0x990a5f, s->qp);
  xioctl(s->fd, S_QBUF, &b, "QBUF");
}

static int open_sensor(void) {
  int fd = open("/dev/video0", O_RDWR); if (fd < 0) die("/dev/video0");
  struct v4l2_crop cr; memset(&cr, 0, sizeof cr); cr.type = CAP; cr.c.width = SENSOR_W; cr.c.height = SENSOR_H;
  xioctl(fd, VIDIOC_S_CROP, &cr, "S_CROP");
  set_fps(fd, CAP);
  set_fmt(fd, CAP, SENSOR_W, SENSOR_H, v4l2_fourcc('S', '4', '2', '0'), 4, 0, 0, 0);
  reqbufs(fd, CAP, V4L2_MEMORY_MMAP, 2);
  for (unsigned i = 0; i < 2; i++) {
    struct sbuf b = buf(CAP, V4L2_MEMORY_MMAP, i);
    xioctl(fd, S_QUERYBUF, &b, "QUERYBUF sensor");
    sensor_len[i] = b.length;
    sensor_mem[i] = mmap(0, b.length, PROT_READ | PROT_WRITE, MAP_SHARED, fd, b.m);
    if (sensor_mem[i] == MAP_FAILED) die("mmap sensor");
  }
  return fd;
}

/* The toolchain's libc uses 64-bit time syscalls (pselect6_time64...) that kernel 2.6.35 lacks,
   so poll and the send timeout go straight to the old syscalls. */
static int poll_old(struct pollfd *f, int n) { return syscall(__NR_poll, f, n, -1); }
struct timeval_old { long sec, usec; };
#define SO_SNDTIMEO_OLD_ 21

static void random_bytes(void *out, int n) {
  int fd = open("/dev/urandom", O_RDONLY);
  if (fd < 0 || read(fd, out, n) != n) die("/dev/urandom");
  close(fd);
}

/* ---------- audio: ALSA without alsa-lib ---------- */
static int pcm = -1;
static struct stream au = { .name = "audio" };

static void hw_mask(struct snd_pcm_hw_params *p, int var, unsigned val) {
  struct snd_mask *m = &p->masks[var - SNDRV_PCM_HW_PARAM_FIRST_MASK];
  memset(m, 0, sizeof *m); m->bits[val >> 5] = 1u << (val & 31);
}
static void hw_int(struct snd_pcm_hw_params *p, int var, unsigned val) {
  struct snd_interval *i = &p->intervals[var - SNDRV_PCM_HW_PARAM_FIRST_INTERVAL];
  memset(i, 0, sizeof *i); i->min = i->max = val; i->integer = 1;
}
/* Microphone gain: ALSA mixer control, value in percent of its range. */
static void ctl_set(int fd, const char *name, int percent) {
  struct snd_ctl_elem_info in; memset(&in, 0, sizeof in);
  in.id.iface = SNDRV_CTL_ELEM_IFACE_MIXER; snprintf((char *)in.id.name, sizeof in.id.name, "%s", name);
  if (ioctl(fd, SNDRV_CTL_IOCTL_ELEM_INFO, &in) < 0) { fprintf(stderr, "%s: %s\n", name, strerror(errno)); return; }
  struct snd_ctl_elem_value v; memset(&v, 0, sizeof v); v.id = in.id;
  long lo = in.value.integer.min, hi = in.value.integer.max;
  for (unsigned i = 0; i < in.count && i < 128; i++) v.value.integer.value[i] = lo + (hi - lo) * percent / 100;
  if (ioctl(fd, SNDRV_CTL_IOCTL_ELEM_WRITE, &v) < 0) fprintf(stderr, "%s: %s\n", name, strerror(errno));
  else fprintf(stderr, "%s = %ld (range %ld..%ld)\n", name, lo + (hi - lo) * percent / 100, lo, hi);
}
static int mic_gain = 100, boost = 8, no_audio;   /* -g analog gain, -b digital boost, -n no audio track */

static void open_audio(void) {
  int c = open("/dev/snd/controlC0", O_RDWR);
  if (c >= 0) { ctl_set(c, "PCM Capture Channel0 Gain-Switch", 100); ctl_set(c, "PCM Capture Channel0 Gain", mic_gain); close(c); }
  int fd = open("/dev/snd/pcmC0D0c", O_RDONLY | O_NONBLOCK);
  if (fd < 0) { fprintf(stderr, "no audio: %s\n", strerror(errno)); return; }
  struct snd_pcm_hw_params p; memset(&p, 0, sizeof p);
  for (int i = 0; i <= SNDRV_PCM_HW_PARAM_LAST_MASK - SNDRV_PCM_HW_PARAM_FIRST_MASK; i++) memset(&p.masks[i], 0xff, sizeof p.masks[i]);
  for (int i = 0; i <= SNDRV_PCM_HW_PARAM_LAST_INTERVAL - SNDRV_PCM_HW_PARAM_FIRST_INTERVAL; i++) p.intervals[i].max = ~0u;
  p.rmask = ~0u;
  hw_mask(&p, SNDRV_PCM_HW_PARAM_ACCESS, SNDRV_PCM_ACCESS_RW_INTERLEAVED);
  hw_mask(&p, SNDRV_PCM_HW_PARAM_FORMAT, SNDRV_PCM_FORMAT_S16_LE);
  hw_int(&p, SNDRV_PCM_HW_PARAM_CHANNELS, 1);
  hw_int(&p, SNDRV_PCM_HW_PARAM_RATE, 8000);
  if (ioctl(fd, SNDRV_PCM_IOCTL_HW_PARAMS, &p) < 0 || ioctl(fd, SNDRV_PCM_IOCTL_PREPARE) < 0 || ioctl(fd, SNDRV_PCM_IOCTL_START) < 0) {
    fprintf(stderr, "no audio: %s\n", strerror(errno)); close(fd); return;
  }
  pcm = fd; random_bytes(&au.ssrc, 4);
}
static unsigned char alaw(int v) { /* G.711 A-law from 16-bit linear */
  static const int end[8] = { 0x1f, 0x3f, 0x7f, 0xff, 0x1ff, 0x3ff, 0x7ff, 0xfff };
  int mask = 0xd5, seg = 0;
  v >>= 3;
  if (v < 0) { mask = 0x55; v = -v - 1; }
  while (seg < 8 && v > end[seg]) seg++;
  if (seg == 8) return 0x7f ^ mask;
  return ((seg << 4) | ((seg < 2 ? v >> 1 : v >> seg) & 0xf)) ^ mask;
}

/* ---------- RTSP ---------- */
#define MAXCLIENTS 8
struct client {
  int fd; int stream; int playing; int wait_key;
  int vch, ach, audio; /* interleaved channels chosen in SETUP */
  int sndbuf;          /* socket send buffer, to skip frames instead of blocking on a slow client */
  char in[4096]; int nin;
  char nonce[33]; unsigned session;
};
static struct client cl[MAXCLIENTS];
static char user[64], ha1[33];
static const char *REALM = "xiaofang-free";

static void drop(struct client *c) { if (c->fd >= 0) close(c->fd); memset(c, 0, sizeof *c); c->fd = -1; }

static int send_all(struct client *c, const void *p, int n) {
  const char *s = p;
  while (n > 0) {
    int r = send(c->fd, s, n, MSG_NOSIGNAL);
    if (r <= 0) { drop(c); return -1; }
    s += r; n -= r;
  }
  return 0;
}

static const char *header(const char *req, const char *name, char *val, int max) {
  int n = strlen(name);
  for (const char *p = req; (p = strstr(p, "\r\n")); ) {
    p += 2;
    if (!strncasecmp(p, name, n) && p[n] == ':') {
      p += n + 1; while (*p == ' ') p++;
      int i = 0; while (p[i] && p[i] != '\r' && i < max - 1) { val[i] = p[i]; i++; }
      val[i] = 0; return val;
    }
  }
  return 0;
}

/* name="value" inside the Authorization header */
static int auth_field(const char *auth, const char *name, char *val, int max) {
  char key[32]; snprintf(key, sizeof key, "%s=\"", name);
  const char *p = strstr(auth, key); if (!p) return 0;
  p += strlen(key);
  int i = 0; while (p[i] && p[i] != '"' && i < max - 1) { val[i] = p[i]; i++; }
  val[i] = 0; return 1;
}

static int same(const char *a, const char *b) { /* constant time */
  size_t n = strlen(a); if (n != strlen(b)) return 0;
  unsigned char d = 0; for (size_t i = 0; i < n; i++) d |= a[i] ^ b[i];
  return d == 0;
}

static int authorized(struct client *c, const char *req, const char *method) {
  if (!user[0]) return 1;
  char auth[1024], u[64], n[64], uri[512], r[64], ha2[33], want[33], tmp[1200];
  if (!header(req, "Authorization", auth, sizeof auth) || strncasecmp(auth, "Digest ", 7)) return 0;
  if (!auth_field(auth, "username", u, sizeof u) || !auth_field(auth, "nonce", n, sizeof n) ||
      !auth_field(auth, "uri", uri, sizeof uri) || !auth_field(auth, "response", r, sizeof r)) return 0;
  if (!c->nonce[0] || !same(n, c->nonce) || !same(u, user)) return 0;
  snprintf(tmp, sizeof tmp, "%s:%s", method, uri); md5_hex(tmp, ha2);
  snprintf(tmp, sizeof tmp, "%s:%s:%s", ha1, n, ha2); md5_hex(tmp, want);
  for (char *p = r; *p; p++) if (*p >= 'A' && *p <= 'F') *p += 32;
  return same(r, want);
}

static void base64(const unsigned char *in, int n, char *out) {
  static const char t[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  int o = 0;
  for (int i = 0; i < n; i += 3) {
    unsigned v = in[i] << 16 | (i + 1 < n ? in[i + 1] << 8 : 0) | (i + 2 < n ? in[i + 2] : 0);
    out[o++] = t[v >> 18 & 63]; out[o++] = t[v >> 12 & 63];
    out[o++] = i + 1 < n ? t[v >> 6 & 63] : '='; out[o++] = i + 2 < n ? t[v & 63] : '=';
  }
  out[o] = 0;
}

/* Which stream the URL asks for: .../high or .../low, with or without /track at the end. */
static int stream_of(const char *url) {
  for (int i = 0; i < 2; i++) {
    char a[16], b[24]; snprintf(a, sizeof a, "/%s", st[i].name); snprintf(b, sizeof b, "/%s/", st[i].name);
    if (strstr(url, b)) return i;
    const char *p = strstr(url, a);
    if (p && p[strlen(a)] == 0) return i;
  }
  return -1;
}

static void reply(struct client *c, int code, const char *msg, const char *cseq, const char *extra, const char *body) {
  char r[2048];
  int n = snprintf(r, sizeof r, "RTSP/1.0 %d %s\r\nCSeq: %s\r\nServer: xiaofang-free\r\n%s", code, msg, cseq, extra ? extra : "");
  if (body) n += snprintf(r + n, sizeof r - n, "Content-Type: application/sdp\r\nContent-Length: %d\r\n\r\n%s", (int)strlen(body), body);
  else n += snprintf(r + n, sizeof r - n, "\r\n");
  send_all(c, r, n);
}

static void handle(struct client *c, char *req) {
  char method[16] = "", url[512] = "", cseq[16] = "0", extra[512] = "", tr[256];
  sscanf(req, "%15s %511s", method, url);
  header(req, "CSeq", cseq, sizeof cseq);
  if (!strcmp(method, "OPTIONS")) {
    reply(c, 200, "OK", cseq, "Public: OPTIONS, DESCRIBE, SETUP, PLAY, TEARDOWN, GET_PARAMETER\r\n", 0); return;
  }
  if (!authorized(c, req, method)) {
    unsigned char r[16]; random_bytes(r, 16);
    for (int i = 0; i < 16; i++) sprintf(c->nonce + 2 * i, "%02x", r[i]);
    snprintf(extra, sizeof extra, "WWW-Authenticate: Digest realm=\"%s\", nonce=\"%s\"\r\n", REALM, c->nonce);
    reply(c, 401, "Unauthorized", cseq, extra, 0); return;
  }
  int s = stream_of(url);
  if (!strcmp(method, "DESCRIBE")) {
    if (s < 0) { reply(c, 404, "Not Found", cseq, 0, 0); return; }
    if (!st[s].nsps || !st[s].npps) { reply(c, 503, "Service Unavailable", cseq, 0, 0); return; }
    char sps64[128], pps64[128], sdp[1024], base[600];
    base64(st[s].sps, st[s].nsps, sps64); base64(st[s].pps, st[s].npps, pps64);
    snprintf(sdp, sizeof sdp,
      "v=0\r\no=- 0 0 IN IP4 0.0.0.0\r\ns=xiaofang-free %s\r\nt=0 0\r\nm=video 0 RTP/AVP 96\r\nc=IN IP4 0.0.0.0\r\n"
      "a=rtpmap:96 H264/90000\r\na=fmtp:96 packetization-mode=1;profile-level-id=%02x%02x%02x;sprop-parameter-sets=%s,%s\r\n"
      "a=control:track\r\n%s", st[s].name, st[s].sps[1], st[s].sps[2], st[s].sps[3], sps64, pps64,
      pcm >= 0 ? "m=audio 0 RTP/AVP 8\r\na=rtpmap:8 PCMA/8000\r\na=control:audio\r\n" : "");
    snprintf(base, sizeof base, "Content-Base: %s%s\r\n", url, url[strlen(url) - 1] == '/' ? "" : "/");
    reply(c, 200, "OK", cseq, base, sdp); return;
  }
  if (!strcmp(method, "SETUP")) {
    if (s < 0) { reply(c, 404, "Not Found", cseq, 0, 0); return; }
    if (!header(req, "Transport", tr, sizeof tr) || !strstr(tr, "TCP")) {
      reply(c, 461, "Unsupported Transport", cseq, 0, 0); return; /* RTP over TCP only */
    }
    int isau = strstr(url, "/audio") != 0, ch = isau ? 2 : 0;
    const char *il = strstr(tr, "interleaved=");
    if (il) ch = atoi(il + 12) & 0xfe;
    if (isau && pcm < 0) { reply(c, 404, "Not Found", cseq, 0, 0); return; }
    if (isau) { c->audio = 1; c->ach = ch; } else { c->stream = s; c->vch = ch; }
    if (!c->session) { random_bytes(&c->session, 4); c->session |= 1; }
    snprintf(extra, sizeof extra, "Transport: RTP/AVP/TCP;unicast;interleaved=%d-%d\r\nSession: %08x;timeout=60\r\n", ch, ch + 1, c->session);
    reply(c, 200, "OK", cseq, extra, 0); return;
  }
  if (!strcmp(method, "PLAY")) {
    snprintf(extra, sizeof extra, "Session: %08x\r\nRange: npt=0.000-\r\n", c->session);
    reply(c, 200, "OK", cseq, extra, 0);
    c->playing = 1; c->wait_key = 1; return;
  }
  if (!strcmp(method, "GET_PARAMETER")) { snprintf(extra, sizeof extra, "Session: %08x\r\n", c->session); reply(c, 200, "OK", cseq, extra, 0); return; }
  if (!strcmp(method, "TEARDOWN")) { reply(c, 200, "OK", cseq, 0, 0); drop(c); return; }
  reply(c, 501, "Not Implemented", cseq, 0, 0);
}

static void read_client(struct client *c) {
  int r = recv(c->fd, c->in + c->nin, sizeof c->in - 1 - c->nin, 0);
  if (r <= 0) { drop(c); return; }
  c->nin += r;
  for (;;) {
    if (c->nin >= 4 && c->in[0] == '$') { /* client RTCP over TCP: ignored */
      int n = 4 + ((unsigned char)c->in[2] << 8 | (unsigned char)c->in[3]);
      if (c->nin < n) break;
      memmove(c->in, c->in + n, c->nin - n); c->nin -= n; continue;
    }
    c->in[c->nin] = 0;
    char *end = strstr(c->in, "\r\n\r\n");
    if (!end) { if (c->nin >= (int)sizeof c->in - 1) drop(c); break; }
    int n = end + 4 - c->in; end[2] = 0;
    handle(c, c->in);
    if (c->fd < 0) return;
    memmove(c->in, c->in + n, c->nin - n); c->nin -= n;
  }
}

/* ---------- RTP ---------- */
static void rtp(struct client *c, struct stream *s, int ch, int pt, const unsigned char *hdr, int nhdr, const unsigned char *d, int n, unsigned ts, int last) {
  unsigned char p[16]; int len = 12 + nhdr + n;
  p[0] = '$'; p[1] = ch; p[2] = len >> 8; p[3] = len;
  p[4] = 0x80; p[5] = pt | (last ? 0x80 : 0);
  p[6] = s->seq >> 8; p[7] = s->seq; s->seq++;
  p[8] = ts >> 24; p[9] = ts >> 16; p[10] = ts >> 8; p[11] = ts;
  p[12] = s->ssrc >> 24; p[13] = s->ssrc >> 16; p[14] = s->ssrc >> 8; p[15] = s->ssrc;
  if (send_all(c, p, 16) || (nhdr && send_all(c, hdr, nhdr))) return;
  send_all(c, d, n);
}

/* Room left in the client's send buffer. A client that is behind skips frames until the next
   key frame, so one slow Wi-Fi link never stalls the camera or the other clients. */
static int room(struct client *c) {
  int queued = 0;
  if (ioctl(c->fd, TIOCOUTQ, &queued) < 0) return 1 << 20;
  return c->sndbuf - queued;
}

static void send_nal(struct stream *s, const unsigned char *nal, int n, unsigned ts, int last) {
  unsigned short seq0 = s->seq; /* every client gets the same numbering */
  for (int k = 0; k < MAXCLIENTS; k++) {
    struct client *c = &cl[k];
    if (c->fd < 0 || !c->playing || c->stream != s - st || c->wait_key) continue;
    if (room(c) < n + n / 1400 * 20 + 64) { c->wait_key = 1; continue; }
    s->seq = seq0;
    if (n <= 1400) rtp(c, s, c->vch, 96, 0, 0, nal, n, ts, last);
    else { /* FU-A */
      unsigned char fu[2]; const unsigned char *p = nal + 1; int left = n - 1;
      fu[0] = (nal[0] & 0xe0) | 28;
      for (int first = 1; left > 0 && c->fd >= 0; first = 0) {
        int m = left > 1400 ? 1400 : left;
        fu[1] = (nal[0] & 0x1f) | (first ? 0x80 : 0) | (m == left ? 0x40 : 0);
        rtp(c, s, c->vch, 96, fu, 2, p, m, ts, last && m == left);
        p += m; left -= m;
      }
    }
  }
  s->seq = seq0 + (n <= 1400 ? 1 : (n - 1 + 1399) / 1400);
}

/* Splits Annex B H.264 into NAL units, keeps SPS/PPS and sends them to the clients. */
/* Fixed QP makes motion (someone moving the camera) blow up to several times the Wi-Fi budget.
   Once a second the QP moves toward the byte target: up fast on a spike, down slowly when quiet. */
static void rate_control(struct stream *s, int n) {
  s->bytes += n;
  if (++s->frames < 30) return;
  int qp = s->qp;
  if (s->bytes > s->target * 3 / 2) qp += 3;
  else if (s->bytes > s->target * 11 / 10) qp += 1;
  else if (s->bytes < s->target * 7 / 10) qp -= 1;
  if (qp < 26) qp = 26;
  if (qp > 46) qp = 46;
  if (qp != s->qp) {
    struct v4l2_control c = { 0x990a5e, qp };
    if (ioctl(s->fd, VIDIOC_S_CTRL, &c) == 0) { c.id = 0x990a5f; ioctl(s->fd, VIDIOC_S_CTRL, &c); s->qp = qp; }
  }
  s->bytes = s->frames = 0;
}

/* ---------- Recording ---------- */
/* The card stalls for whole seconds now and then. Written from the camera loop, that stalled the microphone too and
   the sound turned into a hammer, then a turbine (13/12/2026). So a thread writes the card from a queue; the loop only
   copies the frame. Queue full (card too slow): the piece is closed and a new one starts at the next key frame. */
struct job { struct job *next; int kind, key, len; unsigned ts, w, h; char name[160];   /* kind 0 open, 1 frame, 2 close */
  unsigned char sps[64], pps[64]; int nsps, npps; unsigned char d[]; };
static struct job *jhead, *jtail; static long jbytes;
static pthread_mutex_t jmu = PTHREAD_MUTEX_INITIALIZER; static pthread_cond_t jcv = PTHREAD_COND_INITIALIZER;
static volatile int rec_broken;   /* set by the writer when a piece failed */
#define JMAX (1536L * 1024)

static int push(struct job *j) {
  pthread_mutex_lock(&jmu);
  if (j->kind == 1 && jbytes + j->len > JMAX) { pthread_mutex_unlock(&jmu); free(j); return 0; }
  j->next = 0; if (jtail) jtail->next = j; else jhead = j; jtail = j; jbytes += j->len;
  pthread_cond_signal(&jcv); pthread_mutex_unlock(&jmu); return 1;
}
static void *writer(void *arg) {
  static struct mp4 rec; int fails = 0;
  for (;;) {
    pthread_mutex_lock(&jmu);
    while (!jhead) pthread_cond_wait(&jcv, &jmu);
    struct job *j = jhead; jhead = j->next; if (!jhead) jtail = 0; jbytes -= j->len;
    pthread_mutex_unlock(&jmu);
    if (j->kind == 0) {
      if (rec.f) mp4_close(&rec);
      if (!mp4_open(&rec, j->name, j->w, j->h)) { if (!fails++) fprintf(stderr, "recording: cannot write %s\n", j->name); rec_broken = 1; }
      else { fails = 0; memcpy(rec.sps, j->sps, 64); rec.nsps = j->nsps; memcpy(rec.pps, j->pps, 64); rec.npps = j->npps; }
    } else if (j->kind == 1 && rec.f) {
      for (int p = 0; p + 4 <= j->len; ) {
        int n = j->d[p] << 24 | j->d[p + 1] << 16 | j->d[p + 2] << 8 | j->d[p + 3];
        mp4_nal(&rec, j->d + p + 4, n); p += 4 + n;
      }
      mp4_frame_end(&rec, j->ts, j->key);
      if (ferror(rec.f)) { fprintf(stderr, "recording: card write failed\n"); mp4_close(&rec); rec_broken = 1; }
    } else if (j->kind == 2) {
      unsigned n = rec.n;
      if (rec.f && !mp4_close(&rec)) fprintf(stderr, "recording: could not finish the piece (%s, %u frames)\n", mp4_why, n);
      if (j->key) { free(j); return 0; }   /* quit */
    }
    free(j);
  }
}

static int rec_stream = -1, rec_on; static unsigned rec_t0, rec_n; static char rec_dir[100];
static void rec_close(int quit) {
  struct job *j = calloc(1, sizeof *j); if (!j) return;
  j->kind = 2; j->key = quit; push(j); rec_on = 0;
}

static volatile sig_atomic_t stopping;
static void on_term(int sig) { stopping = 1; }   /* start.sh restarts the video on most settings: keep the piece */

static void rec_check(void) { /* once a second: what rec.sh asks for */
  char line[128] = "", q[8] = "", dir[100] = ""; int want = -1;
  FILE *f = fopen("/tmp/xf/rec", "r");
  if (f) { if (fgets(line, sizeof line, f) && sscanf(line, "%7s %99s", q, dir) == 2) want = !strcmp(q, "low"); fclose(f); }
  if (want != rec_stream || strcmp(dir, rec_dir)) {
    if (rec_on) rec_close(0);
    rec_stream = want; snprintf(rec_dir, sizeof rec_dir, "%s", dir);
  }
}

static void rec_frame(struct stream *s, const unsigned char *d, const int *start, const int *end, int q, unsigned ts, int key) {
  if (rec_stream != s - st) return;
  if (rec_broken) { rec_broken = 0; rec_on = 0; }
  if (rec_on && key && (ts - rec_t0 >= 300u * 90000u || rec_n >= MP4_MAX - 1)) rec_close(0);
  if (!rec_on && key) {
    struct { long sec, usec; } tv = { 0, 0 }; struct tm tm;
    syscall(78, &tv, 0);   /* gettimeofday with 32-bit time: ARM EABI has no time syscall (13), it gave -1 */
    time_t now = tv.sec;
    if (now < 1700000000) return;   /* clock not set yet (1970 after a restart): no piece named 1970 */
    gmtime_r(&now, &tm);   /* the clock runs in local time */
    struct job *o = calloc(1, sizeof *o); if (!o) return;
    snprintf(o->name, sizeof o->name, "%s/%04d-%02d-%02d_%02d-%02d-%02d.mp4", rec_dir, tm.tm_year + 1900, tm.tm_mon + 1, tm.tm_mday, tm.tm_hour, tm.tm_min, tm.tm_sec);
    o->w = s->w; o->h = s->h; memcpy(o->sps, s->sps, s->nsps); o->nsps = s->nsps; memcpy(o->pps, s->pps, s->npps); o->npps = s->npps;
    push(o); rec_on = 1; rec_t0 = ts; rec_n = 0;
  }
  if (!rec_on) return;
  int len = 0;
  for (int k = 0; k < q; k++) if (end[k] > start[k]) len += 4 + end[k] - start[k];
  struct job *j = malloc(sizeof *j + len); if (!j) return;
  j->kind = 1; j->ts = ts; j->key = key; j->len = len;
  unsigned char *p = j->d;
  for (int k = 0; k < q; k++) if (end[k] > start[k]) {
    int n = end[k] - start[k]; p[0] = n >> 24; p[1] = n >> 16; p[2] = n >> 8; p[3] = n; memcpy(p + 4, d + start[k], n); p += 4 + n;
  }
  if (!push(j)) { fprintf(stderr, "recording: card too slow, piece cut\n"); rec_close(0); return; }
  rec_n++;
}

static void publish(struct stream *s, const unsigned char *d, int n, unsigned ts) {
  int key = 0, start[64], end[64], q = 0;
  rate_control(s, n);
  for (int i = 0; i + 2 < n && q < 64; ) {
    if (d[i] == 0 && d[i + 1] == 0 && d[i + 2] == 1) {
      if (q) end[q - 1] = i > 0 && d[i - 1] == 0 ? i - 1 : i; /* 4-byte start code */
      start[q++] = i + 3; i += 3;
    } else i++;
  }
  if (!q) return;
  end[q - 1] = n;
  for (int k = 0; k < q; k++) {
    const unsigned char *nal = d + start[k]; int m = end[k] - start[k], t = nal[0] & 0x1f;
    if (m <= 0) continue;
    if (t == 7 && m <= (int)sizeof s->sps) { memcpy(s->sps, nal, m); s->nsps = m; }
    if (t == 8 && m <= (int)sizeof s->pps) { memcpy(s->pps, nal, m); s->npps = m; }
    if (t == 5) key = 1;
  }
  rec_frame(s, d, start, end, q, ts, key);
  if (key) for (int k = 0; k < MAXCLIENTS; k++) if (cl[k].fd >= 0 && cl[k].stream == s - st) cl[k].wait_key = 0;
  for (int k = 0; k < q; k++) {
    int m = end[k] - start[k];
    if (m > 0) send_nal(s, d + start[k], m, ts, k == q - 1);
  }
}

static FILE *dump, *dumpt;   /* diagnosis files, see below */
static void send_audio(void) { /* 20 ms per packet */
  static unsigned ts; short in[160]; unsigned char out[160];
  for (;;) {
    /* Only whole 20 ms blocks: reading whatever was there gave 1 to 80 samples a read, and the sample showed noise
       that rose in pitch for 17 s, then a drop, in a cycle (13/12/2026): partial reads past the driver's coarse
       pointer, replaying old data at a drifting phase. */
    snd_pcm_sframes_t av = 0;
    if (ioctl(pcm, SNDRV_PCM_IOCTL_DELAY, &av) < 0) {
      if (errno == EPIPE) { ioctl(pcm, SNDRV_PCM_IOCTL_PREPARE); ioctl(pcm, SNDRV_PCM_IOCTL_START); }
      return;
    }
    if (av < 160) return;
    struct snd_xferi x = { .buf = in, .frames = 160 };
    if (ioctl(pcm, SNDRV_PCM_IOCTL_READI_FRAMES, &x) < 0) {
      if (errno == EPIPE) { ioctl(pcm, SNDRV_PCM_IOCTL_PREPARE); ioctl(pcm, SNDRV_PCM_IOCTL_START); } /* overrun */
      return;
    }
    int n = x.result;
    { /* diagnosis: touch /tmp/xf/dump and the next 30 s of raw microphone go to /tmp/xf/audio.raw (16-bit, 8 kHz) */
      static long left;
      if (!dump && !access("/tmp/xf/dump", F_OK)) { unlink("/tmp/xf/dump"); dump = fopen("/tmp/xf/audio.raw", "w"); dumpt = fopen("/tmp/xf/audio.ts", "w"); left = 8000L * 30; }
      if (dump) { fwrite(in, 2, n, dump); if ((left -= n) <= 0) { fclose(dump); fclose(dumpt); dump = dumpt = 0; } }
    }
    /* Audio time counted in samples falls behind the video's real clock whenever samples are lost (overrun while the
       camera is busy). The players then cut and repeat sound faster and faster, a hammer turning into a turbine
       (13/12/2026). More than 100 ms apart: back to the real clock, minus the samples just read. */
    unsigned clock8k = (unsigned)((unsigned long long)now90k() * 4 / 45) - n;
    /* Jumping back to the clock at each 100 ms (1.3.4) cut and doubled sound in a cycle: the microphone's own clock
       runs a little off 8000 Hz, so the gap always grows. Now the time is slewed by 1 sample a packet (0.6%, unheard)
       while it is more than 50 ms off: the reads come in bursts up to 40 ms apart, and a 20 ms margin touched 30% of
       the packets for nothing. Only a real loss above 1 s still jumps. */
    int off = (int)(clock8k - ts);
    if (off > 8000 || off < -8000) ts = clock8k;
    else if (off > 400) ts += 1;
    else if (off < -400) ts -= 1;
    static int xp, yp;   /* DC block (one-pole high-pass near 30 Hz): the offset and hum, boosted, clipped into a constant tone */
    for (int i = 0; i < n; i++) {
      int y = in[i] - xp + ((yp * 251 + 128) >> 8); xp = in[i]; yp = y;
      int v = y * boost; out[i] = alaw(v > 32767 ? 32767 : v < -32768 ? -32768 : v);
    }
    unsigned short seq0 = au.seq;
    for (int k = 0; k < MAXCLIENTS; k++) {
      struct client *c = &cl[k];
      if (c->fd < 0 || !c->playing || !c->audio) continue;
      if (room(c) < 400) { if (dumpt) fprintf(dumpt, "skip %d\n", k); continue; }
      au.seq = seq0; rtp(c, &au, c->ach, 8, 0, 0, out, n, ts, 1);
      if (dumpt) fprintf(dumpt, "%u %u %d %d %d\n", now90k(), ts, n, k, room(c));
    }
    if (dumpt) fprintf(dumpt, "x %u %u %d\n", now90k(), ts, n);
    au.seq = seq0 + 1; ts += n;
  }
}

int main(int argc, char **argv) {
  int port = 554;
  for (int i = 1; i < argc; i++) {
    if (!strcmp(argv[i], "-p") && i + 1 < argc) port = atoi(argv[++i]);
    else if (!strcmp(argv[i], "-a") && i + 1 < argc) {
      char *a = argv[++i], *colon = strchr(a, ':');
      if (!colon || colon == a || colon - a > 32 || strlen(colon + 1) != 32 || strspn(colon + 1, "0123456789abcdef") != 32) { fprintf(stderr, "-a user:ha1 (32 lowercase hex digits)\n"); return 2; }
      *colon = 0; snprintf(user, sizeof user, "%s", a); snprintf(ha1, sizeof ha1, "%s", colon + 1);
      memset(colon + 1, 0, 32); /* hide it from the process list */
    } else if (!strcmp(argv[i], "-g") && i + 1 < argc) { mic_gain = atoi(argv[++i]); if (mic_gain < 0 || mic_gain > 100) mic_gain = 80; }
    else if (!strcmp(argv[i], "-b") && i + 1 < argc) { boost = atoi(argv[++i]); if (boost < 1 || boost > 8) boost = 2; }
    else if (!strcmp(argv[i], "-n")) no_audio = 1;
    else if (!strcmp(argv[i], "-l") && i + 2 < argc) { st[1].w = atoi(argv[++i]); st[1].h = atoi(argv[++i]); }
    else { fprintf(stderr, "usage: video [-p port] [-a user:ha1] [-l width height] [-g mic gain 0-100] [-b boost 1-8] [-n]\n"); return 2; }
  }
  signal(SIGPIPE, SIG_IGN);
  signal(SIGTERM, on_term);
  for (int k = 0; k < MAXCLIENTS; k++) cl[k].fd = -1;
  for (int i = 0; i < 2; i++) random_bytes(&st[i].ssrc, 4);

  int sensor = open_sensor();
  if (!no_audio) open_audio();
  open_encoder(&st[0], "/dev/video1");
  open_encoder(&st[1], "/dev/video2");
  for (unsigned i = 0; i < 2; i++) { struct sbuf b = buf(CAP, V4L2_MEMORY_MMAP, i); xioctl(sensor, S_QBUF, &b, "QBUF sensor"); }
  int t = CAP; xioctl(sensor, VIDIOC_STREAMON, &t, "STREAMON sensor");
  for (int i = 0; i < 2; i++) { t = OUT; xioctl(st[i].fd, VIDIOC_STREAMON, &t, "STREAMON"); t = CAP; xioctl(st[i].fd, VIDIOC_STREAMON, &t, "STREAMON"); }

  int srv = socket(AF_INET, SOCK_STREAM, 0); if (srv < 0) die("socket");
  int one = 1; setsockopt(srv, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
  struct sockaddr_in a; memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(port); a.sin_addr.s_addr = INADDR_ANY;
  if (bind(srv, (void *)&a, sizeof a) || listen(srv, 4)) die("bind");
  printf("RTSP on port %d: /high %ux%u, /low %ux%u, %s, %s\n", port, st[0].w, st[0].h, st[1].w, st[1].h, pcm >= 0 ? "with audio" : "no audio", user[0] ? "password required" : "NO password");
  fflush(stdout);

  unsigned frame = 0; pthread_t wt;
  if (pthread_create(&wt, 0, writer, 0)) die("writer thread");
  for (;;) {
    struct pollfd pf[3 + MAXCLIENTS]; int who[MAXCLIENTS], n = 3;
    pf[0].fd = srv; pf[1].fd = sensor; pf[2].fd = pcm; /* poll skips a negative fd */
    for (int k = 0; k < MAXCLIENTS; k++) if (cl[k].fd >= 0) { who[n - 3] = k; pf[n++].fd = cl[k].fd; }
    for (int i = 0; i < n; i++) { pf[i].events = POLLIN; pf[i].revents = 0; }
    if (stopping) { rec_close(1); pthread_join(wt, 0); return 0; }
    if (poll_old(pf, n) < 0) { if (errno == EINTR) continue; die("poll"); }
    if (pf[0].revents) {
      int c = accept(srv, 0, 0);
      if (c >= 0) {
        int k = 0; while (k < MAXCLIENTS && cl[k].fd >= 0) k++;
        if (k == MAXCLIENTS) close(c);
        else {
          struct timeval_old to = { 10, 0 }; /* sends are sized to fit the buffer; this only catches a dead link */
          int buf = 1 << 20; socklen_t len = sizeof buf;
          setsockopt(c, SOL_SOCKET, SO_SNDTIMEO_OLD_, &to, sizeof to);
          setsockopt(c, SOL_SOCKET, SO_SNDBUF, &buf, sizeof buf); /* capped by net.core.wmem_max, raised in start.sh */
          setsockopt(c, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
          memset(&cl[k], 0, sizeof cl[k]); cl[k].fd = c;
          if (getsockopt(c, SOL_SOCKET, SO_SNDBUF, &cl[k].sndbuf, &len) < 0) cl[k].sndbuf = 65536;
          cl[k].sndbuf -= cl[k].sndbuf / 4; /* the kernel counts its own overhead in the buffer */
        }
      }
    }
    for (int i = 3; i < n; i++) if (pf[i].revents && cl[who[i - 3]].fd == pf[i].fd) read_client(&cl[who[i - 3]]);
    if (pcm >= 0 && pf[2].revents) send_audio();
    if (!pf[1].revents) continue;

    struct sbuf ib = buf(CAP, V4L2_MEMORY_MMAP, 0);
    xioctl(sensor, S_DQBUF, &ib, "DQBUF sensor");
    for (int i = 0; i < 2; i++) {
      struct sbuf ob = buf(OUT, V4L2_MEMORY_USERPTR, ib.index);
      ob.m = (unsigned long)sensor_mem[ib.index]; ob.length = sensor_len[ib.index];
      xioctl(st[i].fd, S_QBUF, &ob, "QBUF input");
    }
    unsigned ts = now90k(); frame++;
    if (frame % 30 == 0) rec_check();
    for (int i = 0; i < 2; i++) {
      struct sbuf hb = buf(CAP, V4L2_MEMORY_MMAP, 0);
      xioctl(st[i].fd, S_DQBUF, &hb, "DQBUF h264");
      publish(&st[i], st[i].mem, hb.bytesused, ts);
      struct sbuf vb = buf(CAP, V4L2_MEMORY_MMAP, hb.index); /* requeue zeroed, or the encoder emits only key frames */
      xioctl(st[i].fd, S_QBUF, &vb, "QBUF h264");
      struct sbuf db = buf(OUT, V4L2_MEMORY_USERPTR, 0);
      xioctl(st[i].fd, S_DQBUF, &db, "DQBUF input");
    }
    struct sbuf rb = buf(CAP, V4L2_MEMORY_MMAP, ib.index);
    xioctl(sensor, S_QBUF, &rb, "QBUF sensor");
  }
}

/* Checks MD5 and the Digest computation (RFC 1321 vectors and the RFC 2617 example). Runs on the camera. */
#include <stdlib.h>
#include <stdio.h>
#include "md5.h"

static void check(const char *txt, const char *want) {
  char h[33]; md5_hex(txt, h);
  if (strcmp(h, want)) { printf("FAILED md5(\"%s\") = %s, expected %s\n", txt, h, want); exit(1); }
}

int main(void) {
  check("", "d41d8cd98f00b204e9800998ecf8427e");
  check("abc", "900150983cd24fb0d6963f7d28e17f72");
  check("message digest", "f96b697d7cb7938d525a2f31aaf161d0");
  check("12345678901234567890123456789012345678901234567890123456789012345678901234567890", "57edf4a22be3c955ac49da2e2107b67a");
  /* RFC 2617 section 3.5 without qop: the HA1:nonce:HA2 form the server uses */
  char ha1[33], ha2[33], r[33], t[256];
  md5_hex("Mufasa:testrealm@host.com:Circle Of Life", ha1);
  check("Mufasa:testrealm@host.com:Circle Of Life", "939e7578ed9e3c518a452acee763bce9");
  md5_hex("GET:/dir/index.html", ha2);
  snprintf(t, sizeof t, "%s:dcd98b7102dd2f0e8b11d0f600bfb0c093:%s", ha1, ha2);
  md5_hex(t, r);
  if (strcmp(r, "670fd8c2df070c60b045671b8b24ff02")) { printf("FAILED digest %s\n", r); return 1; }
  printf("md5 ok\n");
  return 0;
}

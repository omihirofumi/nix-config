#include <Carbon/Carbon.h>
#include <CoreFoundation/CoreFoundation.h>
#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#ifndef DEFAULT_IME_PORT
#define DEFAULT_IME_PORT 45971
#endif

static const char NOTIFY_PAYLOAD[] = "HXIME01\n";
static const size_t NOTIFY_PAYLOAD_LEN = 8;

static bool is_loopback_or_tailscale_ipv4(uint32_t host_order_ip) {
  return ((host_order_ip & 0xff000000U) == 0x7f000000U) ||
         ((host_order_ip & 0xffc00000U) == 0x64400000U);
}

static bool is_property_true(TISInputSourceRef source, CFStringRef key) {
  CFTypeRef value = TISGetInputSourceProperty(source, key);
  return value != NULL && CFGetTypeID(value) == CFBooleanGetTypeID() &&
         CFBooleanGetValue((CFBooleanRef)value);
}

static bool is_selectable_input_source(TISInputSourceRef source) {
  return is_property_true(source, kTISPropertyInputSourceIsEnabled) &&
         is_property_true(source, kTISPropertyInputSourceIsSelectCapable);
}

static TISInputSourceRef copy_input_source_by_id(const char *id) {
  CFStringRef id_str = CFStringCreateWithCString(kCFAllocatorDefault, id,
                                                 kCFStringEncodingUTF8);
  if (id_str == NULL) {
    return NULL;
  }

  const void *keys[] = { kTISPropertyInputSourceID };
  const void *values[] = { id_str };
  CFDictionaryRef filter = CFDictionaryCreate(
      kCFAllocatorDefault, keys, values, 1, &kCFTypeDictionaryKeyCallBacks,
      &kCFTypeDictionaryValueCallBacks);
  CFRelease(id_str);
  if (filter == NULL) {
    return NULL;
  }

  CFArrayRef list = TISCreateInputSourceList(filter, false);
  CFRelease(filter);
  if (list == NULL) {
    return NULL;
  }

  TISInputSourceRef result = NULL;
  CFIndex count = CFArrayGetCount(list);
  for (CFIndex i = 0; i < count; i++) {
    TISInputSourceRef candidate =
        (TISInputSourceRef)CFArrayGetValueAtIndex(list, i);
    if (is_selectable_input_source(candidate)) {
      result = (TISInputSourceRef)CFRetain(candidate);
      break;
    }
  }
  CFRelease(list);
  return result;
}

static void select_ascii_input_source(void) {
  const char *override_id = getenv("HX_IME_ASCII_ID");
  if (override_id != NULL && override_id[0] == '\0') {
    override_id = NULL;
  }

  TISInputSourceRef current = TISCopyCurrentKeyboardInputSource();
  if (override_id == NULL && current != NULL &&
      is_property_true(current, kTISPropertyInputSourceIsASCIICapable)) {
    CFRelease(current);
    return;
  }

  TISInputSourceRef target = NULL;
  if (override_id != NULL) {
    target = copy_input_source_by_id(override_id);
  } else {
    TISInputSourceRef candidate =
        TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
    if (candidate != NULL) {
      if (is_selectable_input_source(candidate)) {
        target = candidate;
      } else {
        CFRelease(candidate);
      }
    }
    if (target == NULL) {
      target = TISCopyCurrentASCIICapableKeyboardInputSource();
    }
  }

  if (target == NULL) {
    if (current != NULL) {
      CFRelease(current);
    }
    return;
  }

  if (current != NULL) {
    CFTypeRef cur_id =
        TISGetInputSourceProperty(current, kTISPropertyInputSourceID);
    CFTypeRef tgt_id =
        TISGetInputSourceProperty(target, kTISPropertyInputSourceID);
    if (cur_id != NULL && tgt_id != NULL && CFEqual(cur_id, tgt_id)) {
      CFRelease(target);
      CFRelease(current);
      return;
    }
  }

  (void)TISSelectInputSource(target);
  CFRelease(target);
  if (current != NULL) {
    CFRelease(current);
  }
}

static void on_udp_readable(CFSocketRef s, CFSocketCallBackType type,
                            CFDataRef address, const void *data, void *info) {
  (void)type;
  (void)address;
  (void)data;
  (void)info;

  int fd = CFSocketGetNative(s);
  bool should_switch = false;
  unsigned char buf[64];

  for (;;) {
    struct sockaddr_in peer;
    socklen_t peer_len = sizeof(peer);
    ssize_t n = recvfrom(fd, buf, sizeof(buf), 0, (struct sockaddr *)&peer,
                         &peer_len);
    if (n <= 0) {
      break;
    }
    if (peer.sin_family != AF_INET) {
      continue;
    }
    if (!is_loopback_or_tailscale_ipv4(ntohl(peer.sin_addr.s_addr))) {
      continue;
    }
    if ((size_t)n >= NOTIFY_PAYLOAD_LEN &&
        memcmp(buf, NOTIFY_PAYLOAD, NOTIFY_PAYLOAD_LEN) == 0) {
      should_switch = true;
    }
  }

  if (should_switch) {
    select_ascii_input_source();
  }
}

int main(void) {
  uint16_t port = DEFAULT_IME_PORT;
  const char *port_env = getenv("HX_IME_PORT");
  if (port_env != NULL && port_env[0] != '\0') {
    char *end = NULL;
    long parsed = strtol(port_env, &end, 10);
    if (end != port_env && *end == '\0' && parsed > 0 && parsed <= 65535) {
      port = (uint16_t)parsed;
    }
  }

  int fd = socket(AF_INET, SOCK_DGRAM, 0);
  if (fd < 0) {
    perror("socket");
    return 1;
  }

  int reuse = 1;
  (void)setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));

  int flags = fcntl(fd, F_GETFL);
  if (flags >= 0) {
    (void)fcntl(fd, F_SETFL, flags | O_NONBLOCK);
  }

  struct sockaddr_in addr;
  memset(&addr, 0, sizeof(addr));
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = htonl(INADDR_ANY);
  addr.sin_port = htons(port);

  if (bind(fd, (const struct sockaddr *)&addr, sizeof(addr)) != 0) {
    perror("bind");
    close(fd);
    return 1;
  }

  CFSocketRef cfsock = CFSocketCreateWithNative(
      kCFAllocatorDefault, fd, kCFSocketReadCallBack, on_udp_readable, NULL);
  if (cfsock == NULL) {
    fprintf(stderr, "failed to create CFSocket\n");
    close(fd);
    return 1;
  }

  CFRunLoopSourceRef source =
      CFSocketCreateRunLoopSource(kCFAllocatorDefault, cfsock, 0);
  if (source == NULL) {
    fprintf(stderr, "failed to create CFRunLoopSource\n");
    CFRelease(cfsock);
    return 1;
  }

  CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
  CFRunLoopRun();

  CFRelease(source);
  CFRelease(cfsock);
  return 0;
}

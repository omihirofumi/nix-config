#define _DEFAULT_SOURCE
#define _DARWIN_C_SOURCE

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

#ifdef __APPLE__
#include <util.h>
#else
#include <pty.h>
#endif

#ifndef REAL_HX
#error "REAL_HX must be defined"
#endif

#ifndef DEFAULT_IME_HOST
#error "DEFAULT_IME_HOST must be defined"
#endif

#ifndef DEFAULT_IME_PORT
#define DEFAULT_IME_PORT 45971
#endif

static const char NOTIFY_PAYLOAD[] = "HXIME01\n";
static const size_t NOTIFY_PAYLOAD_LEN = 8;

static int sig_pipe_write_fd = -1;

struct mode_state {
  bool in_alt_screen;
  bool is_text_input;
  bool entered_alt;
  int notify_fd;
};

enum csi_state {
  CSI_GROUND,
  CSI_ESC,
  CSI_PARAM,
};

struct csi_parser {
  enum csi_state state;
  char params[32];
  size_t param_len;
  bool overflow;
};

static void set_cloexec(int fd) {
  int flags = fcntl(fd, F_GETFD);
  if (flags >= 0) {
    (void)fcntl(fd, F_SETFD, flags | FD_CLOEXEC);
  }
}

static void set_nonblock(int fd) {
  int flags = fcntl(fd, F_GETFL);
  if (flags >= 0) {
    (void)fcntl(fd, F_SETFL, flags | O_NONBLOCK);
  }
}

static int make_pipe(int fds[2], bool nonblock_read, bool nonblock_write) {
  if (pipe(fds) != 0) {
    return -1;
  }
  set_cloexec(fds[0]);
  set_cloexec(fds[1]);
  if (nonblock_read) {
    set_nonblock(fds[0]);
  }
  if (nonblock_write) {
    set_nonblock(fds[1]);
  }
  return 0;
}

static void trigger_notify(int notify_fd) {
  if (notify_fd < 0) {
    return;
  }
  const unsigned char byte = 1;
  ssize_t n;
  do {
    n = write(notify_fd, &byte, 1);
  } while (n < 0 && errno == EINTR);
}

static void on_signal(int sig) {
  int saved_errno = errno;
  if (sig_pipe_write_fd >= 0) {
    unsigned char byte = (unsigned char)sig;
    (void)write(sig_pipe_write_fd, &byte, 1);
  }
  errno = saved_errno;
}

static bool write_all(int fd, const unsigned char *buf, size_t len) {
  size_t offset = 0;
  while (offset < len) {
    ssize_t n = write(fd, buf + offset, len - offset);
    if (n > 0) {
      offset += (size_t)n;
      continue;
    }
    if (n < 0 && errno == EINTR) {
      continue;
    }
    if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
      struct pollfd pfd = { .fd = fd, .events = POLLOUT };
      if (poll(&pfd, 1, 50) < 0 && errno != EINTR) {
        return false;
      }
      continue;
    }
    return false;
  }
  return true;
}

static uint64_t monotonic_seconds(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) {
    return 0;
  }
  return (uint64_t)ts.tv_sec;
}

static bool resolve_ime_target(const char *host, uint16_t port,
                               struct sockaddr_in *out_addr,
                               bool *has_cache,
                               uint64_t *next_resolve_at) {
  struct in_addr literal;
  if (inet_pton(AF_INET, host, &literal) == 1) {
    memset(out_addr, 0, sizeof(*out_addr));
    out_addr->sin_family = AF_INET;
    out_addr->sin_port = htons(port);
    out_addr->sin_addr = literal;
    return true;
  }

  uint64_t now = monotonic_seconds();
  if (*next_resolve_at != 0 && now < *next_resolve_at) {
    return *has_cache;
  }

  char port_str[16];
  snprintf(port_str, sizeof(port_str), "%u", (unsigned)port);

  struct addrinfo hints;
  memset(&hints, 0, sizeof(hints));
  hints.ai_family = AF_INET;
  hints.ai_socktype = SOCK_DGRAM;

  struct addrinfo *res = NULL;
  if (getaddrinfo(host, port_str, &hints, &res) == 0 && res != NULL) {
    memcpy(out_addr, res->ai_addr, sizeof(*out_addr));
    out_addr->sin_port = htons(port);
    freeaddrinfo(res);
    *has_cache = true;
    *next_resolve_at = now + 60;
    return true;
  }

  if (res != NULL) {
    freeaddrinfo(res);
  }
  *next_resolve_at = now + 5;
  return *has_cache;
}

static void *notifier_main(void *arg) {
  int read_fd = *(int *)arg;
  free(arg);

  const char *host = getenv("HX_IME_HOST");
  if (host == NULL || host[0] == '\0') {
    host = DEFAULT_IME_HOST;
  }

  uint16_t port = DEFAULT_IME_PORT;
  const char *port_env = getenv("HX_IME_PORT");
  if (port_env != NULL && port_env[0] != '\0') {
    char *end = NULL;
    long parsed = strtol(port_env, &end, 10);
    if (end != port_env && *end == '\0' && parsed > 0 && parsed <= 65535) {
      port = (uint16_t)parsed;
    }
  }

  int sock = -1;
  struct sockaddr_in cached_addr;
  memset(&cached_addr, 0, sizeof(cached_addr));
  bool has_cache = false;
  uint64_t next_resolve_at = 0;

  unsigned char drain[64];
  for (;;) {
    ssize_t n = read(read_fd, drain, sizeof(drain));
    if (n < 0 && errno == EINTR) {
      continue;
    }
    if (n <= 0) {
      break;
    }

    if (!resolve_ime_target(host, port, &cached_addr, &has_cache,
                            &next_resolve_at)) {
      continue;
    }

    if (sock < 0) {
      sock = socket(AF_INET, SOCK_DGRAM, 0);
      if (sock < 0) {
        continue;
      }
      set_cloexec(sock);
      set_nonblock(sock);
    }

    (void)sendto(sock, NOTIFY_PAYLOAD, NOTIFY_PAYLOAD_LEN, 0,
                 (const struct sockaddr *)&cached_addr, sizeof(cached_addr));
  }

  if (sock >= 0) {
    close(sock);
  }
  close(read_fd);
  return NULL;
}

typedef void (*csi_callback_t)(char final, const char *params, size_t param_len,
                               bool overflow, struct mode_state *state);

static void csi_feed(struct csi_parser *p, const unsigned char *buf, size_t len,
                     csi_callback_t cb, struct mode_state *state) {
  for (size_t i = 0; i < len; i++) {
    unsigned char ch = buf[i];
    switch (p->state) {
      case CSI_GROUND:
        if (ch == 0x1b) {
          p->state = CSI_ESC;
        }
        break;
      case CSI_ESC:
        if (ch == '[') {
          p->state = CSI_PARAM;
          p->param_len = 0;
          p->overflow = false;
        } else if (ch != 0x1b) {
          p->state = CSI_GROUND;
        }
        break;
      case CSI_PARAM:
        if (ch >= 0x40 && ch <= 0x7e) {
          p->params[p->param_len] = '\0';
          cb((char)ch, p->params, p->param_len, p->overflow, state);
          p->state = CSI_GROUND;
        } else if (ch >= 0x20 && ch <= 0x3f) {
          if (p->param_len < sizeof(p->params) - 1) {
            p->params[p->param_len++] = (char)ch;
          } else {
            p->overflow = true;
          }
        } else if (ch == 0x1b) {
          p->state = CSI_ESC;
        } else {
          p->state = CSI_GROUND;
        }
        break;
    }
  }
}

static void handle_stdout_csi(char final, const char *params, size_t param_len,
                              bool overflow, struct mode_state *state) {
  (void)param_len;
  if (overflow) {
    return;
  }
  if (final == 'h' && strcmp(params, "?1049") == 0) {
    state->in_alt_screen = true;
    state->is_text_input = false;
    state->entered_alt = true;
  } else if (final == 'l' && strcmp(params, "?1049") == 0) {
    state->in_alt_screen = false;
    state->is_text_input = false;
  } else if (final == 'l' && strcmp(params, "?25") == 0) {
    state->is_text_input = false;
  } else if (final == 'q') {
    if (strcmp(params, "5 ") == 0 || strcmp(params, "6 ") == 0) {
      state->is_text_input = true;
    } else if (strcmp(params, "0 ") == 0 || strcmp(params, "1 ") == 0 ||
               strcmp(params, "2 ") == 0 || strcmp(params, "3 ") == 0 ||
               strcmp(params, "4 ") == 0) {
      state->is_text_input = false;
    }
  }
}

static void handle_stdin_csi(char final, const char *params, size_t param_len,
                             bool overflow, struct mode_state *state) {
  if (overflow || !state->in_alt_screen || state->is_text_input) {
    return;
  }
  if (final == 'I' && param_len == 0) {
    trigger_notify(state->notify_fd);
  } else if (final == 'u' &&
             (strcmp(params, "27") == 0 || strncmp(params, "27;", 3) == 0 ||
              strcmp(params, "91;5") == 0)) {
    trigger_notify(state->notify_fd);
  }
}

static bool should_bypass(int argc, char **argv) {
  const char *disable = getenv("HX_IME_DISABLE");
  if (disable != NULL && strcmp(disable, "1") == 0) {
    return true;
  }
  if (!isatty(STDIN_FILENO) || !isatty(STDOUT_FILENO)) {
    return true;
  }
  for (int i = 1; i < argc; i++) {
    if (strcmp(argv[i], "--") == 0) {
      break;
    }
    if (strcmp(argv[i], "-h") == 0 || strcmp(argv[i], "--help") == 0 ||
        strcmp(argv[i], "-V") == 0 || strcmp(argv[i], "--version") == 0 ||
        strcmp(argv[i], "--health") == 0) {
      return true;
    }
  }
  return false;
}

static void install_signal_handlers(void) {
  const int signals[] = { SIGWINCH, SIGCHLD, SIGUSR1, SIGTERM, SIGHUP };
  struct sigaction sa;
  memset(&sa, 0, sizeof(sa));
  sa.sa_handler = on_signal;
  sigemptyset(&sa.sa_mask);
  for (size_t i = 0; i < sizeof(signals) / sizeof(signals[0]); i++) {
    sigaction(signals[i], &sa, NULL);
  }
}

static void sync_winsize(int master_fd) {
  struct winsize ws;
  if (ioctl(STDIN_FILENO, TIOCGWINSZ, &ws) == 0) {
    (void)ioctl(master_fd, TIOCSWINSZ, &ws);
  }
}

int main(int argc, char **argv) {
  if (should_bypass(argc, argv)) {
    execv(REAL_HX, argv);
    _exit(127);
  }

  struct termios orig_termios;
  if (tcgetattr(STDIN_FILENO, &orig_termios) != 0) {
    execv(REAL_HX, argv);
    _exit(127);
  }

  struct winsize ws;
  bool has_ws = (ioctl(STDIN_FILENO, TIOCGWINSZ, &ws) == 0);

  int master_fd = -1;
  pid_t child_pid =
      forkpty(&master_fd, NULL, &orig_termios, has_ws ? &ws : NULL);
  if (child_pid < 0) {
    execv(REAL_HX, argv);
    _exit(127);
  }
  if (child_pid == 0) {
    execv(REAL_HX, argv);
    _exit(127);
  }

  set_cloexec(master_fd);

  int notify_pipe[2] = { -1, -1 };
  int sig_pipe[2] = { -1, -1 };
  bool have_notify = (make_pipe(notify_pipe, false, true) == 0);
  if (have_notify) {
    int *thread_fd = malloc(sizeof(int));
    if (thread_fd != NULL) {
      *thread_fd = notify_pipe[0];
      pthread_t tid;
      if (pthread_create(&tid, NULL, notifier_main, thread_fd) == 0) {
        pthread_detach(tid);
      } else {
        free(thread_fd);
        close(notify_pipe[0]);
        close(notify_pipe[1]);
        notify_pipe[0] = -1;
        notify_pipe[1] = -1;
        have_notify = false;
      }
    } else {
      close(notify_pipe[0]);
      close(notify_pipe[1]);
      notify_pipe[0] = -1;
      notify_pipe[1] = -1;
      have_notify = false;
    }
  }

  if (make_pipe(sig_pipe, true, true) == 0) {
    sig_pipe_write_fd = sig_pipe[1];
    install_signal_handlers();
    on_signal(SIGCHLD);
  }

  struct termios raw = orig_termios;
  cfmakeraw(&raw);
  (void)tcsetattr(STDIN_FILENO, TCSANOW, &raw);

  struct mode_state state = {
    .in_alt_screen = false,
    .is_text_input = false,
    .entered_alt = false,
    .notify_fd = have_notify ? notify_pipe[1] : -1,
  };
  struct csi_parser out_parser;
  struct csi_parser in_parser;
  memset(&out_parser, 0, sizeof(out_parser));
  memset(&in_parser, 0, sizeof(in_parser));

  bool child_reaped = false;
  int exit_status = 0;
  bool stdin_open = true;
  unsigned char buf[16384];

  for (;;) {
    struct pollfd pfds[3];
    pfds[0].fd = master_fd;
    pfds[0].events = POLLIN;
    pfds[1].fd = stdin_open ? STDIN_FILENO : -1;
    pfds[1].events = POLLIN;
    pfds[2].fd = sig_pipe[0];
    pfds[2].events = POLLIN;

    int rc = poll(pfds, 3, -1);
    if (rc < 0) {
      if (errno == EINTR) {
        continue;
      }
      break;
    }

    if (pfds[2].revents & POLLIN) {
      unsigned char sig_buf[64];
      ssize_t sn;
      while ((sn = read(sig_pipe[0], sig_buf, sizeof(sig_buf))) > 0) {
        for (ssize_t i = 0; i < sn; i++) {
          int sig = (int)sig_buf[i];
          if (sig == SIGWINCH) {
            sync_winsize(master_fd);
          } else if (sig == SIGUSR1 || sig == SIGTERM || sig == SIGHUP) {
            /* Forward SIGUSR1 so Home Manager helix config reloads do not terminate the wrapper. */
            if (!child_reaped) {
              (void)kill(child_pid, sig);
            }
          } else if (sig == SIGCHLD) {
            int st = 0;
            pid_t w;
            while (!child_reaped &&
                   (w = waitpid(child_pid, &st, WNOHANG | WUNTRACED)) > 0) {
              if (WIFSTOPPED(st)) {
                (void)tcsetattr(STDIN_FILENO, TCSANOW, &orig_termios);
                struct sigaction old_tstp;
                struct sigaction dfl;
                memset(&dfl, 0, sizeof(dfl));
                dfl.sa_handler = SIG_DFL;
                sigemptyset(&dfl.sa_mask);
                sigaction(SIGTSTP, &dfl, &old_tstp);
                (void)kill(getpid(), SIGTSTP);
                sigaction(SIGTSTP, &old_tstp, NULL);
                (void)tcsetattr(STDIN_FILENO, TCSANOW, &raw);
                sync_winsize(master_fd);
                (void)kill(-child_pid, SIGCONT);
                (void)kill(child_pid, SIGCONT);
                if (state.in_alt_screen && !state.is_text_input) {
                  trigger_notify(state.notify_fd);
                }
              } else if (WIFEXITED(st) || WIFSIGNALED(st)) {
                child_reaped = true;
                exit_status = st;
              }
            }
          }
        }
      }
    }

    if (pfds[0].revents & (POLLIN | POLLHUP | POLLERR)) {
      ssize_t n = read(master_fd, buf, sizeof(buf));
      if (n > 0) {
        bool prev_is_text_input = state.is_text_input;
        state.entered_alt = false;
        csi_feed(&out_parser, buf, (size_t)n, handle_stdout_csi, &state);
        if (state.in_alt_screen && !state.is_text_input &&
            (state.entered_alt || prev_is_text_input)) {
          trigger_notify(state.notify_fd);
        }
        (void)write_all(STDOUT_FILENO, buf, (size_t)n);
      } else if (n == 0 || (errno != EINTR && errno != EAGAIN)) {
        break;
      }
    }

    if (stdin_open && (pfds[1].revents & (POLLIN | POLLHUP | POLLERR))) {
      ssize_t n = read(STDIN_FILENO, buf, sizeof(buf));
      if (n > 0) {
        if (n == 1 && buf[0] == 0x1b && state.in_alt_screen &&
            !state.is_text_input) {
          trigger_notify(state.notify_fd);
        }
        csi_feed(&in_parser, buf, (size_t)n, handle_stdin_csi, &state);
        if (!write_all(master_fd, buf, (size_t)n)) {
          break;
        }
      } else if (n == 0 || (errno != EINTR && errno != EAGAIN)) {
        stdin_open = false;
      }
    }
  }

  (void)tcsetattr(STDIN_FILENO, TCSANOW, &orig_termios);
  close(master_fd);

  if (!child_reaped) {
    int st = 0;
    while (waitpid(child_pid, &st, 0) < 0 && errno == EINTR) {
    }
    exit_status = st;
  }

  if (notify_pipe[1] >= 0) {
    close(notify_pipe[1]);
  }
  if (sig_pipe[0] >= 0) {
    close(sig_pipe[0]);
  }
  if (sig_pipe[1] >= 0) {
    close(sig_pipe[1]);
  }

  if (WIFEXITED(exit_status)) {
    return WEXITSTATUS(exit_status);
  }
  if (WIFSIGNALED(exit_status)) {
    return 128 + WTERMSIG(exit_status);
  }
  return 0;
}

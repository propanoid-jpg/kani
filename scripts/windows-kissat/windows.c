// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

#include <windows.h>
#include <stdlib.h>

static HANDLE timer;
static void (*on_alarm)(void);

double kissat_wall_clock_time(void) {
  return GetTickCount64() / 1000.0;
}

static void CALLBACK timeout(void *unused, BOOLEAN fired) {
  on_alarm();
}

void kissat_init_alarm(void (*handler)(void)) {
  on_alarm = handler;
}

void kissat_reset_alarm(void) {
  if (timer && !DeleteTimerQueueTimer(NULL, timer, INVALID_HANDLE_VALUE))
    abort();
  timer = NULL;
}

void alarm(unsigned seconds) {
  kissat_reset_alarm();
  if (!seconds)
    return;
  if (seconds > MAXDWORD / 1000 ||
      !CreateTimerQueueTimer(&timer, NULL, timeout, NULL, seconds * 1000, 0,
                             WT_EXECUTEONLYONCE))
    abort();
}

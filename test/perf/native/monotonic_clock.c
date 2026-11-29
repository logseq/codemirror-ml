#include <caml/alloc.h>
#include <caml/fail.h>

#ifdef _WIN32
#include <windows.h>
#else
#include <time.h>
#endif

CAMLprim value codemirror_perf_monotonic_now(value unit) {
  (void)unit;
#ifdef _WIN32
  LARGE_INTEGER counter, frequency;
  if (!QueryPerformanceFrequency(&frequency) ||
      !QueryPerformanceCounter(&counter)) {
    caml_failwith("QueryPerformanceCounter");
  }
  return caml_copy_double((double)counter.QuadPart / (double)frequency.QuadPart);
#else
  struct timespec now;
  if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
    caml_failwith("clock_gettime(CLOCK_MONOTONIC)");
  }
  return caml_copy_double((double)now.tv_sec + (double)now.tv_nsec / 1e9);
#endif
}

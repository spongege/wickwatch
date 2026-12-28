#include <inttypes.h>
#include <libproc.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

// The activity fixture spends 80 ms of CPU time per second, enough to cross
// Wickwatch's 50 ms threshold. Presence uses the same process, asleep.
static void workload(int active) {
    const struct timespec pause = {1, 0};
    for (;;) {
        if (active) {
            clock_t start = clock();
            while (clock() - start < CLOCKS_PER_SEC * 0.08) {}
        }
        nanosleep(&pause, NULL);
    }
}

int main(int argc, char **argv) {
    if (argc != 2) return 64;
    if (strcmp(argv[1], "activity") == 0) workload(1);
    if (strcmp(argv[1], "presence") == 0) workload(0);
    struct rusage_info_v2 usage = {0};
    mach_timebase_info_data_t scale;
    if (proc_pid_rusage(atoi(argv[1]), RUSAGE_INFO_V2, (rusage_info_t *)&usage) ||
        mach_timebase_info(&scale) != KERN_SUCCESS) return 1;
    double seconds = (double)scale.numer / scale.denom / 1e9;
    printf("%.9f %.9f %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",
           seconds * (usage.ri_user_time + usage.ri_system_time),
           seconds * (usage.ri_child_user_time + usage.ri_child_system_time),
           usage.ri_resident_size, usage.ri_phys_footprint, usage.ri_interrupt_wkups);
    return 0;
}

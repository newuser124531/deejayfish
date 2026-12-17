// Reproduce the observed process tree without running RPM or touching its database.
#include <signal.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <unistd.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>

namespace {

[[noreturn]] void waitForever()
{
    for (;;)
        pause();
}

void leaf(const char *name, bool live = false)
{
    const pid_t pid = fork();
    if (pid < 0)
        std::exit(2);
    if (pid == 0) {
        prctl(PR_SET_NAME, name);
        if (live)
            waitForever();
        _exit(0);
    }
    if (!live) {
        siginfo_t status{};
        if (waitid(P_PID, pid, &status, WEXITED | WNOWAIT) != 0)
            std::exit(2);
    }
}

pid_t spawn(const char *script, const char *role)
{
    const pid_t pid = fork();
    if (pid < 0)
        std::exit(2);
    if (pid == 0) {
        setenv("FIXTURE_ROLE", role, 1);
        execl("/proc/self/exe", "/bin/sh", script, "1", nullptr);
        _exit(2);
    }
    return pid;
}

} // namespace

int main(int argc, char **argv)
{
    const char *role = getenv("FIXTURE_ROLE");
    if (argc < 2)
        return 2;
    if (!role) {
        prctl(PR_SET_NAME, "rpm");
        const pid_t hook = spawn(argv[1], "hook");
        int status = 0;
        return waitpid(hook, &status, 0) == hook && status == 0 ? 0 : 1;
    }
    if (std::strcmp(role, "hook") == 0) {
        const pid_t worker = spawn(argv[1], "worker");
        int status = 0;
        return waitpid(worker, &status, 0) == worker ? 0 : 1;
    }
    if (std::strcmp(role, "worker") == 0) {
        leaf("update-desktop-", getenv("FIXTURE_LIVE_UPDATER") != nullptr);
        spawn(argv[1], "watchdog");
        waitForever();
    }
    leaf("sleep");
    std::puts("watchdog ready");
    std::fflush(stdout);
    waitForever();
}

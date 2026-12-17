// Complete the outgoing DeejayFish 1.1.11 RPM hook on affected Sailfish systems.
// Invoked only by the versioned RPM removal trigger, in a transient service.
#include <chrono>
#include <dirent.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

#include <cctype>
#include <cstdio>
#include <map>
#include <sstream>
#include <string>
#include <thread>
#include <utility>
#include <vector>

namespace {

// Sailfish SDKs can have headers that predate the kernel on the phone.
#if defined(SYS_pidfd_send_signal)
constexpr long signalCall = SYS_pidfd_send_signal;
#elif defined(__aarch64__)
constexpr long signalCall = 424;
#endif

#ifndef DEEJAYFISH_RPM_TMP
#define DEEJAYFISH_RPM_TMP "/var/tmp/"
#endif

struct File {
    explicit File(int fd) : fd(fd) {}
    ~File() { if (fd >= 0) close(fd); }
    File(const File &) = delete;
    File &operator=(const File &) = delete;
    const int fd;
};

std::string readText(int fd)
{
    char buffer[4096];
    std::string text;
    ssize_t count;
    while ((count = read(fd, buffer, sizeof(buffer))) > 0) {
        text.append(buffer, static_cast<size_t>(count));
        if (text.size() > sizeof(buffer))
            return {};
    }
    return count == 0 ? text : std::string();
}

std::string readAt(int dir, const std::string &name)
{
    const File file(openat(dir, name.c_str(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW));
    return readText(file.fd);
}

struct Process {
    explicit Process(int pid)
        : pid(pid), dir(open(("/proc/" + std::to_string(pid)).c_str(),
                             O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW))
    {
        struct stat info;
        if (fstat(dir.fd, &info) != 0)
            return;
        owner = info.st_uid;
        const auto text = readAt(dir.fd, "stat");
        const auto first = text.find('(');
        const auto last = text.rfind(')');
        if (first == std::string::npos || last == std::string::npos || first >= last)
            return;
        name = text.substr(first + 1, last - first - 1);
        std::istringstream fields(text.substr(last + 1));
        fields >> state >> parent;
        std::string field;
        for (int i = 5; i < 22 && fields; ++i)
            fields >> field;
        fields >> start;
    }

    const int pid;
    const File dir;
    uid_t owner = static_cast<uid_t>(-1);
    int parent = 0;
    char state = '\0';
    unsigned long long start = 0;
    std::string name;
};

std::map<int, std::vector<int>> childProcesses()
{
    // The per-thread children file is optional in the kernel. Read normal proc entries.
    std::map<int, std::vector<int>> children;
    DIR *proc = opendir("/proc");
    if (!proc)
        return children;
    while (const auto *entry = readdir(proc)) {
        int pid;
        char trailing;
        if (std::sscanf(entry->d_name, "%d%c", &pid, &trailing) != 1 || pid <= 1)
            continue;
        const Process process(pid);
        if (process.start != 0)
            children[process.parent].push_back(pid);
    }
    closedir(proc);
    return children;
}

std::string scriptPath(const Process &process)
{
    if (process.state != 'S' || process.start == 0 || process.owner != geteuid())
        return {};
    const auto args = readAt(process.dir.fd, "cmdline");
    const auto second = args.find('\0', 8);
    if (args.compare(0, 8, "/bin/sh\0", 8) != 0 || second == std::string::npos ||
        args.size() < second + 3 || args.back() != '\0')
        return {};
    const auto count = args.substr(second + 1, args.size() - second - 2);
    if (count.find_first_not_of("0123456789") != std::string::npos || count == "0")
        return {};
    const std::string prefix = DEEJAYFISH_RPM_TMP "rpm-tmp.";
    const auto path = args.substr(8, second - 8);
    if (path.compare(0, prefix.size(), prefix) != 0 || path.size() <= prefix.size() ||
        path.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789",
                               prefix.size()) != std::string::npos)
        return {};
    return path;
}

std::string compact(const std::string &text)
{
    std::string result;
    for (unsigned char ch : text) {
        if (!std::isspace(ch))
            result += static_cast<char>(ch);
    }
    return result;
}

bool legacyHook(const std::string &path)
{
    const File script(open(path.c_str(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK));
    struct stat info;
    if (fstat(script.fd, &info) != 0 || info.st_uid != geteuid() ||
        !S_ISREG(info.st_mode) || (info.st_mode & (S_IWGRP | S_IWOTH)))
        return false;

    // Both watchdog releases have this body. Release 3 also closed the updater's stdin.
    static const std::string start = compact(R"SH(run_bounded() (
        limit=$1; shift;
        "$@")SH");
    static const std::string rest = compact(R"SH(& command_pid=$!;
        (
            timer_pid=;
            trap 'if [ -n "$timer_pid" ]; then kill "$timer_pid" 2>/dev/null || :; wait "$timer_pid" 2>/dev/null || :; fi; exit 0' TERM;
            sleep "$limit" & timer_pid=$!;
            wait "$timer_pid" || exit 0;
            timer_pid=;
            kill -TERM "$command_pid" || exit 0;
            sleep 2 & timer_pid=$!;
            wait "$timer_pid" || exit 0;
            timer_pid=;
            kill -KILL "$command_pid" || :;
        ) </dev/null >/dev/null 2>&1 & watchdog_pid=$!;
        status=0; wait "$command_pid" || status=$?;
        kill "$watchdog_pid" 2>/dev/null || :;
        wait "$watchdog_pid" 2>/dev/null || :;
        exit "$status";
    )
    run_bounded 8 /usr/bin/update-desktop-database /usr/share/applications >/dev/null 2>&1 || :
    )SH");
    const auto text = compact(readText(script.fd));
    return text == start + rest || text == start + "</dev/null" + rest;
}

bool stopShell(const Process &process)
{
    // The proc directory descriptor refers to this process even if its PID is reused.
    return syscall(signalCall, process.dir.fd, SIGKILL, nullptr, 0) == 0;
}

bool finishHook(const Process &rpm, const std::string &previous, std::string &sample)
{
    auto processes = childProcesses();
    const auto &hooks = processes[rpm.pid];
    if (hooks.size() != 1)
        return false;
    const Process hook(hooks.front());
    const auto path = scriptPath(hook);
    if (hook.parent != rpm.pid || path.empty() || !legacyHook(path))
        return false;

    const auto &workers = processes[hook.pid];
    if (workers.size() != 1)
        return false;
    const Process worker(workers.front());
    if (worker.parent != hook.pid || scriptPath(worker) != path)
        return false;

    const auto &children = processes[worker.pid];
    if (children.empty() || children.size() > 2)
        return false;
    int timerPid = 0;
    for (int id : children) {
        const Process child(id);
        if (child.parent != worker.pid)
            return false;
        if (child.state == 'Z' && child.name == "update-desktop-")
            continue;
        if (timerPid || scriptPath(child) != path)
            return false;
        timerPid = id;
    }
    if (!timerPid)
        return false;

    const Process timer(timerPid);
    const auto &sleeps = processes[timer.pid];
    if (timer.parent != worker.pid || scriptPath(timer) != path ||
        sleeps.size() != 1)
        return false;
    const Process deadline(sleeps.front());
    if (deadline.parent != timer.pid || deadline.state != 'Z' || deadline.name != "sleep")
        return false;

    std::ostringstream key;
    for (const Process *p : {&hook, &worker, &timer, &deadline})
        key << p->pid << '/' << p->start << ' ';
    sample = key.str();
    if (previous != sample)
        return false;

    // Do not signal RPM or its outer hook. The hook's `|| :` handles the worker exit.
    const bool timerStopped = stopShell(timer);
    const bool workerStopped = stopShell(worker);
    if (timerStopped && workerStopped)
        std::puts("DeejayFish: released the stalled 1.1.11 cleanup hook.");
    return timerStopped && workerStopped;
}

} // namespace

int main(int argc, char **argv)
{
    int rpmPid;
    unsigned long long rpmStart;
    char trailing;
    if (argc != 3 || std::sscanf(argv[1], "%d%c", &rpmPid, &trailing) != 1 || rpmPid <= 1 ||
        std::sscanf(argv[2], "%llu%c", &rpmStart, &trailing) != 1 || rpmStart == 0)
        return 2;

    using Clock = std::chrono::steady_clock;
    const auto deadline = Clock::now() + std::chrono::seconds(35);
    std::string stalled;
    while (Clock::now() < deadline) {
        const Process rpm(rpmPid);
        if (rpm.start != rpmStart || rpm.name != "rpm" || rpm.owner != geteuid())
            return 0;
        if (syscall(signalCall, rpm.dir.fd, 0, nullptr, 0) != 0) {
            std::perror("DeejayFish: could not check the RPM process descriptor");
            return 1;
        }
        std::string sample;
        if (finishHook(rpm, stalled, sample))
            return 0;
        stalled = std::move(sample);
        std::this_thread::sleep_for(std::chrono::seconds(2));
    }
    return 0;
}

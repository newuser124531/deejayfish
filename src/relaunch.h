// SPDX-License-Identifier: AGPL-3.0-only
#pragma once
#include <cerrno>
#include <cstdlib>
#include <dirent.h>
#include <fcntl.h>
#include <unistd.h>

namespace DeejayFishLifecycle {
// All previous engine workers and Qt objects must be gone before calling this.
// Set FD_CLOEXEC on residual descriptors to avoid carrying the previous profile's
// open files, audio devices, or sockets into the new process image.
inline bool sealDescriptors() {
    DIR *dir=::opendir("/proc/self/fd");
    if(!dir)return false;
    const int ownFd=::dirfd(dir);
    bool ok=true;
    for(;;){
        errno=0;
        dirent *entry=::readdir(dir);
        if(!entry){if(errno)ok=false;break;}
        char *end=nullptr;
        const long number=::strtol(entry->d_name,&end,10);
        if(*end||number<3||number==ownFd)continue;
        const int fd=static_cast<int>(number);
        const int flags=::fcntl(fd,F_GETFD);
        if(flags<0){if(errno!=EBADF)ok=false;continue;}
        if(::fcntl(fd,F_SETFD,flags|FD_CLOEXEC)<0&&errno!=EBADF)ok=false;
    }
    ::closedir(dir);
    return ok;
}
// execv preserves the process ID and its existing OS sandbox. It never elevates
// privileges, creates an unconfined helper, or passes account data on argv.
inline int replaceImage(const char *executable) {
    if(!sealDescriptors())return -1;
    if(::unsetenv("WAYLAND_SOCKET")!=0)return -1;
    char *const args[]={const_cast<char *>(executable),nullptr};
    return ::execv(executable,args);
}
}

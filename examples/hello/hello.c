#include <stdio.h>
#include <unistd.h>
#include <sys/utsname.h>
#include <sys/syspage.h>

int main(void) {
    struct utsname u;
    uname(&u);
    printf("hello from %s %s on %s, %d CPU(s), pid %d\n",
           u.sysname, u.release, u.machine, _syspage_ptr->num_cpu, getpid());
    return 0;
}

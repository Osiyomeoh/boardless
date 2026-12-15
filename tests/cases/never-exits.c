/* Never exits: boardless must give up at its timeout (exit 124) and stop the VM. */
#include <unistd.h>
int main(void) { for (;;) pause(); }

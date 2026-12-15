/* Reads stdin to the end. Under boardless stdin is empty, so this should print "stdin: 0 bytes" and exit 0. */
#include <stdio.h>
int main(void) {
    long n = 0;
    while (getchar() != EOF) n++;
    printf("stdin: %ld bytes\n", n);
    return 0;
}

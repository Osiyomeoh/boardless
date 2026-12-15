/* Exits 7 after printing its arguments: checks argument passing and exit-code passthrough. */
#include <stdio.h>
int main(int argc, char **argv) {
    for (int i = 1; i < argc; i++) printf("arg%d=[%s]\n", i, argv[i]);
    return 7;
}

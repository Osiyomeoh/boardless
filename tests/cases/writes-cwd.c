/* Writes a file in the current directory, reads it back and prints where it ran. */
#include <stdio.h>
#include <string.h>
#include <unistd.h>
int main(void) {
    char cwd[256] = "?";
    if (!getcwd(cwd, sizeof cwd)) strcpy(cwd, "?");
    FILE *f = fopen("probe.txt", "w");
    if (!f) { printf("cwd %s: cannot write: ", cwd); fflush(stdout); perror("fopen"); return 1; }
    fputs("ok\n", f); fclose(f);
    char buf[8] = ""; f = fopen("probe.txt", "r"); fgets(buf, sizeof buf, f); fclose(f);
    printf("cwd %s: wrote and read back %s", cwd, buf);
    printf("stdin is %sa terminal, stdout is %sa terminal\n", isatty(0) ? "" : "not ", isatty(1) ? "" : "not ");
    return strcmp(buf, "ok\n") != 0;
}

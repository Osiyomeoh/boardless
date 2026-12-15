/*
 * power-cut: how long does the inverter battery last through tonight's outage?
 *
 * A small QNX 8.0 program that models a home inverter battery through one day of grid supply and
 * outages, the way many homes in Lagos live with it. It shows three QNX primitives working together:
 *
 *   - a periodic timer that delivers a pulse (timer_create + SIGEV_PULSE_INIT), one per simulated minute;
 *   - a server thread on a channel (ChannelCreate / MsgReceive) that advances the battery on each pulse
 *     and answers state queries;
 *   - a client thread that sends a state query with MsgSend. The server holds the reply until the next
 *     simulated hour (a deferred reply), so the client prints exactly one row per hour without a timer
 *     of its own.
 *
 * The battery and load are modelled, not measured. Defaults: 12 V 200 Ah lead-acid, 50% usable
 * (1,200 Wh), 120 W daytime load, 250 W from 18:00 to 23:00, 300 W charging while the grid is on.
 *
 * Usage: power-cut [-s hours-on/off,...] [-t tick-ms]
 *   -s  supply pattern from 00:00, alternating ON and OFF hours, e.g. "6,4,3,5,2,4" (must sum to 24)
 *   -t  real milliseconds per simulated minute (default 5)
 * Exit status: 0 if the lights stayed on all day, 1 if the battery ran flat, 2 on a usage error.
 */
#include <errno.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/neutrino.h>
#include <sys/siginfo.h>

#define PULSE_TICK   (_PULSE_CODE_MINAVAIL)
#define MSG_STATE    1
#define DAY_MINUTES  (24 * 60)

#define USABLE_WH    1200.0   /* 12 V x 200 Ah x 50% depth of discharge */
#define CHARGE_W     300.0
#define DAY_LOAD_W   120.0
#define EVE_LOAD_W   250.0

struct state_msg { uint16_t type; };

struct state_reply {
    int    minute;        /* simulated minute of the day, 0..1440 */
    int    grid_on;
    double load_w;
    double stored_wh;
    double hours_left;    /* at the current load, if the grid stays off */
    int    dark_minutes;  /* minutes with the battery flat and no grid */
    int    done;
};

static int  pattern[48];
static int  npattern;
static int  chid;

static int grid_on_at(int minute) {
    int h = minute / 60, acc = 0;
    for (int i = 0; i < npattern; i++) {
        acc += pattern[i];
        if (h < acc) return (i % 2) == 0;   /* even entries are ON spans */
    }
    return 0;
}

static double load_at(int minute) {
    int h = minute / 60;
    return (h >= 18 && h < 23) ? EVE_LOAD_W : DAY_LOAD_W;
}

static int parse_pattern(const char *s) {
    char buf[256], *tok, *save;
    int sum = 0;
    snprintf(buf, sizeof buf, "%s", s);
    npattern = 0;
    for (tok = strtok_r(buf, ",", &save); tok; tok = strtok_r(NULL, ",", &save)) {
        int v = atoi(tok);
        if (v < 0 || npattern >= 48) return -1;
        pattern[npattern++] = v;
        sum += v;
    }
    return sum == 24 ? 0 : -1;
}

/* The client: MsgSend blocks until the server replies on the hour; stop when the day is over. */
static void *client(void *arg) {
    (void)arg;
    int coid = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0);
    if (coid == -1) { perror("ConnectAttach"); return NULL; }
    printf(" time  grid  load   battery  lasts\n");
    for (;;) {
        struct state_msg m = { .type = MSG_STATE };
        struct state_reply r;
        if (MsgSend(coid, &m, sizeof m, &r, sizeof r) == -1) { perror("MsgSend"); break; }
        double pct = 100.0 * r.stored_wh / USABLE_WH;
        char lasts[16];
        if (r.grid_on)            snprintf(lasts, sizeof lasts, "-");
        else if (r.stored_wh <= 0) snprintf(lasts, sizeof lasts, "DARK");
        else                       snprintf(lasts, sizeof lasts, "%.1f h", r.hours_left);
        printf("%02d:%02d  %-4s  %3.0f W  %5.1f%%   %s\n", r.minute / 60, r.minute % 60,
               r.grid_on ? "on" : "OFF", r.load_w, pct, lasts);
        fflush(stdout);
        if (r.done) break;
    }
    ConnectDetach(coid);
    return NULL;
}

int main(int argc, char **argv) {
    long tick_ms = 5;
    const char *sched = "6,4,3,5,2,4";   /* 11 h of supply in 24 h */
    int opt;
    while ((opt = getopt(argc, argv, "s:t:")) != -1) {
        if (opt == 's') sched = optarg;
        else if (opt == 't') tick_ms = atol(optarg);
        else { fprintf(stderr, "usage: power-cut [-s on,off,...] [-t tick-ms]\n"); return 2; }
    }
    if (tick_ms < 1 || parse_pattern(sched) != 0) {
        fprintf(stderr, "power-cut: supply pattern must be whole hours summing to 24, e.g. 6,4,3,5,2,4\n");
        return 2;
    }

    chid = ChannelCreate(0);
    if (chid == -1) { perror("ChannelCreate"); return 1; }

    /* The timer pulses our own channel through a side-channel connection. */
    int self = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0);
    struct sigevent ev;
    SIGEV_PULSE_INIT(&ev, self, SIGEV_PULSE_PRIO_INHERIT, PULSE_TICK, 0);
    timer_t tid;
    if (timer_create(CLOCK_MONOTONIC, &ev, &tid) == -1) { perror("timer_create"); return 1; }
    struct itimerspec its = {
        .it_value    = { 0, tick_ms * 1000000L },
        .it_interval = { 0, tick_ms * 1000000L },
    };
    if (tick_ms >= 1000) {
        its.it_value.tv_sec = its.it_interval.tv_sec = tick_ms / 1000;
        its.it_value.tv_nsec = its.it_interval.tv_nsec = (tick_ms % 1000) * 1000000L;
    }

    printf("power-cut on QNX: supply %s (ON,OFF,... hours from 00:00), %.0f Wh usable, tick %ld ms\n",
           sched, USABLE_WH, tick_ms);

    struct state_reply st = { .minute = 0, .stored_wh = USABLE_WH };
    pthread_t cl;
    pthread_create(&cl, NULL, client, NULL);
    timer_settime(tid, 0, &its, NULL);

    int min_pct = 100, done = 0;
    rcvid_t waiting = 0;            /* a client blocked in MsgSend, waiting for the next hour */
    int first = 1;
    while (!done) {
        union { struct _pulse pulse; struct state_msg msg; } in;
        rcvid_t rcvid = MsgReceive(chid, &in, sizeof in, NULL);
        if (rcvid == -1) { perror("MsgReceive"); break; }
        if (rcvid > 0) {
            if (in.msg.type != MSG_STATE) { MsgError(rcvid, ENOSYS); continue; }
            waiting = rcvid;
            if (!first) continue;   /* hold the reply until the hour turns */
            first = 0;              /* the very first query is answered at once (00:00) */
        } else {
            if (in.pulse.code != PULSE_TICK || st.minute >= DAY_MINUTES) continue;
            st.grid_on = grid_on_at(st.minute);
            st.load_w = load_at(st.minute);
            if (st.grid_on) {
                st.stored_wh += CHARGE_W / 60.0;
                if (st.stored_wh > USABLE_WH) st.stored_wh = USABLE_WH;
            } else {
                st.stored_wh -= st.load_w / 60.0;
                if (st.stored_wh <= 0) { st.stored_wh = 0; st.dark_minutes++; }
            }
            st.minute++;
            int pct = (int)(100.0 * st.stored_wh / USABLE_WH);
            if (pct < min_pct) min_pct = pct;
            if (st.minute % 60 != 0 || !waiting) continue;
        }
        /* Reply to the waiting client with the state at the top of this hour. */
        int m = st.minute % DAY_MINUTES;
        st.grid_on = grid_on_at(m);
        st.load_w = load_at(m);
        st.hours_left = st.load_w > 0 ? st.stored_wh / st.load_w : 0;
        st.done = st.minute >= DAY_MINUTES;
        MsgReply(waiting, EOK, &st, sizeof st);
        waiting = 0;
        done = st.done;
    }

    timer_delete(tid);
    pthread_join(cl, NULL);
    printf("lowest charge %d%%; %d min without power after the battery ran flat\n", min_pct, st.dark_minutes);
    return st.dark_minutes > 0 ? 1 : 0;
}

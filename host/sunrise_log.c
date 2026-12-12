#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <limits.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifdef _WIN32
#include <windows.h>
typedef HANDLE Port;
#define INVALID_PORT INVALID_HANDLE_VALUE
#else
#include <fcntl.h>
#include <termios.h>
#include <unistd.h>
typedef int Port;
#define INVALID_PORT (-1)
#endif

typedef struct {
    char clock[6];
    const char *kind;
    unsigned peak;
    unsigned count;
} Event;

static volatile sig_atomic_t stopping;

static void interrupt(int signum)
{
    (void)signum;
    stopping = 1;
}

static bool valid_clock(const char *clock)
{
    return strlen(clock) == 5 && clock[0] >= '0' && clock[0] <= '2' &&
           clock[1] >= '0' && clock[1] <= '9' && clock[2] == ':' &&
           clock[3] >= '0' && clock[3] <= '5' &&
           clock[4] >= '0' && clock[4] <= '9' &&
           (clock[0] != '2' || clock[1] <= '3');
}

static bool parse_event(const char *line, Event *event)
{
    *event = (Event){.clock = "-", .kind = line};
    if (!strcmp(line, "CLAP") || !strcmp(line, "WOKE_UP"))
        return true;
    if (!strncmp(line, "NOREACT ", 8) && valid_clock(line + 8)) {
        event->kind = "NOREACT";
        memcpy(event->clock, line + 8, sizeof event->clock);
        return true;
    }
    int length = 0;
    if (sscanf(line, "N %5s peak=%6u cnt=%6u%n", event->clock, &event->peak,
               &event->count, &length) == 3 && !line[length] &&
        valid_clock(event->clock)) {
        event->kind = "N";
        return true;
    }
    return false;
}

static Port open_port(const char *device)
{
#ifdef _WIN32
    char path[128];
    if (strncmp(device, "\\\\.\\", 4) != 0) {
        int length = snprintf(path, sizeof path, "\\\\.\\%s", device);
        if (length < 0 || (size_t)length >= sizeof path)
            return INVALID_PORT;
        device = path;
    }
    Port port = CreateFileA(device, GENERIC_READ | GENERIC_WRITE, 0, NULL,
                            OPEN_EXISTING, 0, NULL);
    if (port == INVALID_PORT)
        return INVALID_PORT;
    DCB settings = {.DCBlength = sizeof settings};
    COMMTIMEOUTS timeouts = {.ReadIntervalTimeout = MAXDWORD,
                             .ReadTotalTimeoutConstant = 100,
                             .WriteTotalTimeoutConstant = 1000};
    if (!GetCommState(port, &settings))
        goto fail;
    settings.BaudRate = CBR_115200;
    settings.ByteSize = 8;
    settings.Parity = NOPARITY;
    settings.StopBits = ONESTOPBIT;
    settings.fBinary = TRUE;
    settings.fParity = FALSE;
    settings.fOutxCtsFlow = settings.fOutxDsrFlow = FALSE;
    settings.fDsrSensitivity = FALSE;
    settings.fDtrControl = DTR_CONTROL_DISABLE;
    settings.fRtsControl = RTS_CONTROL_DISABLE;
    settings.fOutX = settings.fInX = FALSE;
    if (!SetCommState(port, &settings) || !SetCommTimeouts(port, &timeouts))
        goto fail;
    return port;
fail:
    CloseHandle(port);
    return INVALID_PORT;
#else
    Port port = open(device, O_RDWR | O_NOCTTY);
    if (port == INVALID_PORT)
        return INVALID_PORT;
    struct termios settings;
    if (tcgetattr(port, &settings) != 0) {
        close(port);
        return INVALID_PORT;
    }
    settings.c_iflag = settings.c_oflag = settings.c_lflag = 0;
    settings.c_cflag = CS8 | CLOCAL | CREAD;
    settings.c_cc[VMIN] = 0;
    settings.c_cc[VTIME] = 1;
    if (cfsetispeed(&settings, B115200) || cfsetospeed(&settings, B115200) ||
        tcsetattr(port, TCSAFLUSH, &settings)) {
        close(port);
        return INVALID_PORT;
    }
    return port;
#endif
}

static void close_port(Port port)
{
#ifdef _WIN32
    CloseHandle(port);
#else
    close(port);
#endif
}

static int receive(Port port, char *byte)
{
#ifdef _WIN32
    DWORD count;
    return ReadFile(port, byte, 1, &count, NULL) ? (int)count : -1;
#else
    ssize_t count = read(port, byte, 1);
    return count < 0 && errno == EINTR ? 0 : (int)count;
#endif
}

static bool transmit(Port port, const char *data)
{
    size_t remaining = strlen(data);
    while (remaining) {
#ifdef _WIN32
        DWORD sent;
        if (!WriteFile(port, data, (DWORD)remaining, &sent, NULL) || !sent)
            return false;
#else
        ssize_t sent = write(port, data, remaining);
        if (sent < 0 && errno == EINTR)
            continue;
        if (sent <= 0)
            return false;
#endif
        data += sent;
        remaining -= (size_t)sent;
    }
    return true;
}

static bool local_timestamp(char *result, size_t capacity, const char *format)
{
    time_t now = time(NULL);
    struct tm *local = localtime(&now);
    return local && strftime(result, capacity, format, local) != 0;
}

static int monitor(const char *device, const char *csv_path, const char *alarm)
{
    Port port = open_port(device);
    if (port == INVALID_PORT) {
        fprintf(stderr, "Cannot open %s at 115200 8N1\n", device);
        return EXIT_FAILURE;
    }
    FILE *csv = fopen(csv_path, "a");
    if (!csv) {
        perror(csv_path);
        close_port(port);
        return EXIT_FAILURE;
    }
    char command[24];
    char clock[6];
    bool ok = local_timestamp(clock, sizeof clock, "%H:%M");
    if (ok) {
        snprintf(command, sizeof command, "TIME %s\n", clock);
        ok = transmit(port, command);
    }
    if (ok && alarm) {
        snprintf(command, sizeof command, "ALARM %s\n", alarm);
        ok = transmit(port, command);
    }

    char line[128], byte;
    size_t length = 0;
    bool overflow = false;
    signal(SIGINT, interrupt);
    while (ok && !stopping) {
        int count = receive(port, &byte);
        if (count < 0) {
            ok = false;
            break;
        }
        if (!count || byte == '\r')
            continue;
        if (byte == '\n') {
            line[length] = '\0';
            Event event;
            char timestamp[32];
            if (!overflow && parse_event(line, &event) &&
                local_timestamp(timestamp, sizeof timestamp, "%Y-%m-%dT%H:%M:%S")) {
                ok = fprintf(csv, "%s,%s,%s,%u,%u\n", timestamp, event.clock,
                             event.kind, event.peak, event.count) >= 0 &&
                     fflush(csv) == 0;
                puts(line);
            }
            length = 0;
            overflow = false;
        } else if (length < sizeof line - 1) {
            line[length++] = byte;
        } else {
            overflow = true;
        }
    }
    close_port(port);
    if (fclose(csv))
        ok = false;
    if (!ok)
        fputs("Serial communication or CSV write failed\n", stderr);
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}

static int summary(const char *path)
{
    FILE *csv = fopen(path, "r");
    if (!csv) {
        perror(path);
        return EXIT_FAILURE;
    }
    char line[160], event[16];
    unsigned wake = 0, timeout = 0, claps = 0, samples = 0, max_peak = 0;
    unsigned peak, count;
    while (fgets(line, sizeof line, csv)) {
        if (sscanf(line, "%*[^,],%*[^,],%15[^,],%u,%u", event, &peak, &count) != 3)
            continue;
        if (!strcmp(event, "WOKE_UP"))
            ++wake;
        else if (!strcmp(event, "NOREACT"))
            ++timeout;
        else if (!strcmp(event, "CLAP"))
            ++claps;
        else if (!strcmp(event, "N")) {
            ++samples;
            if (peak > max_peak)
                max_peak = peak;
        }
    }
    bool ok = !ferror(csv);
    fclose(csv);
    if (ok)
        printf("Minute records: %u\nPeak: %u\nClaps: %u\nWoke up: %u\nNo reaction: %u\n",
               samples, max_peak, claps, wake, timeout);
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}

int main(int argc, char **argv)
{
    if (argc == 3 && !strcmp(argv[1], "summary"))
        return summary(argv[2]);
    if ((argc == 4 || (argc == 5 && valid_clock(argv[4]))) && !strcmp(argv[1], "monitor"))
        return monitor(argv[2], argv[3], argc == 5 ? argv[4] : NULL);
    fprintf(stderr, "usage: %s monitor PORT LOG.csv [ALARM_HH:MM]\n"
                    "       %s summary LOG.csv\n", argv[0], argv[0]);
    return EXIT_FAILURE;
}

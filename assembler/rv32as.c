#define _POSIX_C_SOURCE 200809L
#include <ctype.h>
#include <errno.h>
#include <inttypes.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    char *name;
    uint32_t address;
} Label;

typedef struct {
    size_t line;
    uint32_t address;
    unsigned words;
    char *text;
} Statement;

typedef struct {
    const char *path;
    size_t line;
    Label *labels;
    size_t label_count;
    Statement *statements;
    size_t statement_count;
    uint32_t address;
} Assembly;

static void error(const Assembly *assembly, const char *message, const char *detail)
{
    fprintf(stderr, "%s:%zu: %s%s%s\n", assembly->path, assembly->line,
            message, detail ? ": " : "", detail ? detail : "");
    exit(EXIT_FAILURE);
}

static void *append(void *array, size_t count, size_t size)
{
    if (count >= SIZE_MAX / size) {
        fputs("assembler: input too large\n", stderr);
        exit(EXIT_FAILURE);
    }
    void *result = realloc(array, (count + 1) * size);
    if (!result) {
        perror("realloc");
        exit(EXIT_FAILURE);
    }
    return result;
}

static char *copy(const char *text)
{
    char *result = strdup(text);
    if (!result) {
        perror("strdup");
        exit(EXIT_FAILURE);
    }
    return result;
}

static char *trim(char *text)
{
    while (isspace((unsigned char)*text))
        ++text;
    char *end = text + strlen(text);
    while (end > text && isspace((unsigned char)end[-1]))
        *--end = '\0';
    return text;
}

static bool label_start(unsigned char c)
{
    return isalpha(c) || c == '_' || c == '.' || c == '$';
}

static bool valid_label(const char *name)
{
    if (!label_start((unsigned char)*name++))
        return false;
    for (; *name; ++name) {
        unsigned char c = (unsigned char)*name;
        if (!label_start(c) && !isdigit(c))
            return false;
    }
    return true;
}

static const Label *find_label(const Assembly *assembly, const char *name)
{
    for (size_t i = 0; i < assembly->label_count; ++i) {
        if (strcmp(assembly->labels[i].name, name) == 0)
            return &assembly->labels[i];
    }
    return NULL;
}

static void add_label(Assembly *assembly, char *name)
{
    if (!valid_label(name))
        error(assembly, "invalid label", name);
    if (find_label(assembly, name))
        error(assembly, "duplicate label", name);
    assembly->labels = append(assembly->labels, assembly->label_count, sizeof(Label));
    assembly->labels[assembly->label_count++] = (Label){copy(name), assembly->address};
}

static unsigned statement_words(Assembly *assembly, char *text)
{
    if (*text == '.' && strncmp(text, ".word", 5) != 0)
        error(assembly, "unsupported directive", text);
    return 1;
}

static void first_pass(Assembly *assembly, FILE *input)
{
    char *buffer = NULL;
    size_t capacity = 0;
    ssize_t length;
    while ((length = getline(&buffer, &capacity, input)) >= 0) {
        ++assembly->line;
        if (memchr(buffer, '\0', (size_t)length))
            error(assembly, "unexpected NUL byte", NULL);
        char *comment = strchr(buffer, '#');
        if (comment)
            *comment = '\0';
        char *text = trim(buffer);
        char *colon;
        while ((colon = strchr(text, ':'))) {
            *colon = '\0';
            add_label(assembly, trim(text));
            text = trim(colon + 1);
        }
        if (!*text)
            continue;

        unsigned words = statement_words(assembly, text);
        if (words > (UINT32_MAX - assembly->address) / 4)
            error(assembly, "program exceeds 32-bit address space", NULL);
        assembly->statements = append(assembly->statements, assembly->statement_count,
                                      sizeof(Statement));
        assembly->statements[assembly->statement_count++] =
            (Statement){assembly->line, assembly->address, words, copy(text)};
        assembly->address += words * 4;
    }
    free(buffer);
    if (ferror(input) || !feof(input))
        error(assembly, "cannot read input", strerror(errno));
}

static void release(Assembly *assembly)
{
    for (size_t i = 0; i < assembly->label_count; ++i)
        free(assembly->labels[i].name);
    for (size_t i = 0; i < assembly->statement_count; ++i)
        free(assembly->statements[i].text);
    free(assembly->labels);
    free(assembly->statements);
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "usage: %s input.s\n", argv[0]);
        return EXIT_FAILURE;
    }
    FILE *input = fopen(argv[1], "r");
    if (!input) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }
    Assembly assembly = {.path = argv[1]};
    first_pass(&assembly, input);
    fclose(input);
    for (size_t i = 0; i < assembly.label_count; ++i)
        printf("%s %08" PRIx32 "\n", assembly.labels[i].name, assembly.labels[i].address);
    release(&assembly);
    return EXIT_SUCCESS;
}

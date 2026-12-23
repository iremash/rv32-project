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

static unsigned statement_words(Assembly *assembly, const char *text);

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

typedef struct {
    char *name;
    char *operands[3];
    unsigned count;
} Operation;

static Operation parse_operation(const Assembly *assembly, char *text)
{
    Operation op = {.name = text};
    while (*text && !isspace((unsigned char)*text))
        ++text;
    if (*text)
        *text++ = '\0';
    text = trim(text);
    while (*text) {
        if (op.count == 3)
            error(assembly, "too many operands", op.name);
        char *comma = strchr(text, ',');
        if (comma)
            *comma = '\0';
        op.operands[op.count++] = trim(text);
        if (!*op.operands[op.count - 1])
            error(assembly, "empty operand", op.name);
        if (!comma)
            break;
        text = trim(comma + 1);
        if (!*text)
            error(assembly, "empty operand", op.name);
    }
    return op;
}

static void expect(const Assembly *assembly, Operation op, unsigned count)
{
    if (op.count != count)
        error(assembly, "wrong number of operands", op.name);
}

static bool parse_number(const char *text, int64_t *value)
{
    char *end;
    errno = 0;
    const char *digits = text + (*text == '+' || *text == '-');
    int base = digits[0] == '0' && (digits[1] == 'x' || digits[1] == 'X') ? 16 : 10;
    *value = strtoimax(text, &end, base);
    return end != text && !*end && !errno;
}

static int64_t number(const Assembly *assembly, const char *text)
{
    int64_t value;
    if (!parse_number(text, &value))
        error(assembly, "invalid integer", text);
    return value;
}

static int64_t li_value(const Assembly *assembly, Operation op)
{
    expect(assembly, op, 2);
    int64_t value = number(assembly, op.operands[1]);
    if (value < INT32_MIN || value > UINT32_MAX)
        error(assembly, "li constant out of range", op.operands[1]);
    return value > INT32_MAX ? value - (INT64_C(1) << 32) : value;
}

static bool small_immediate(int64_t value)
{
    return value >= -2048 && value <= 2047;
}

static unsigned statement_words(Assembly *assembly, const char *text)
{
    char *buffer = copy(text);
    Operation op = parse_operation(assembly, buffer);
    unsigned words = 1;
    if (!strcmp(op.name, "li"))
        words = small_immediate(li_value(assembly, op)) ? 1 : 2;
    if (!strcmp(op.name, ".org")) {
        expect(assembly, op, 1);
        int64_t target = number(assembly, op.operands[0]);
        if (target < assembly->address || target > UINT32_MAX || target % 4)
            error(assembly, ".org requires a forward, word-aligned address", op.operands[0]);
        words = ((uint32_t)target - assembly->address) / 4;
    }
    free(buffer);
    return words;
}

static uint32_t field(const Assembly *assembly, int64_t value, int64_t min,
                      int64_t max, uint32_t mask)
{
    if (value < min || value > max)
        error(assembly, "immediate out of range", NULL);
    return (uint32_t)value & mask;
}

static uint32_t reg(const Assembly *assembly, const char *name)
{
    static const char *const aliases[] = {
        "zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2",
        "s0", "s1", "a0", "a1", "a2", "a3", "a4", "a5",
        "a6", "a7", "s2", "s3", "s4", "s5", "s6", "s7",
        "s8", "s9", "s10", "s11", "t3", "t4", "t5", "t6"
    };
    const char *digits = name + 1;
    if (*name == 'x' && isdigit((unsigned char)*digits) &&
        (!digits[1] || (digits[0] != '0' && isdigit((unsigned char)digits[1]) && !digits[2]))) {
        int64_t value = number(assembly, digits);
        if (value <= 31)
            return (uint32_t)value;
    }
    for (uint32_t i = 0; i < sizeof aliases / sizeof *aliases; ++i) {
        if (!strcmp(name, aliases[i]))
            return i;
    }
    if (!strcmp(name, "fp"))
        return 8;
    error(assembly, "invalid register", name);
    return 0;
}

static void memory_operand(const Assembly *assembly, char *text, uint32_t *base,
                           int64_t *offset)
{
    char *open = strchr(text, '(');
    char *close = open ? strchr(open + 1, ')') : NULL;
    if (!close || close[1])
        error(assembly, "expected offset(register)", text);
    *open = *close = '\0';
    *base = reg(assembly, trim(open + 1));
    char *displacement = trim(text);
    *offset = *displacement ? number(assembly, displacement) : 0;
}

static uint32_t relative(const Assembly *assembly, const char *text, uint32_t pc,
                         unsigned bits)
{
    int64_t value;
    if (!parse_number(text, &value)) {
        const Label *label = find_label(assembly, text);
        if (!label)
            error(assembly, "undefined label", text);
        value = (int64_t)label->address - pc;
    }
    if (value % 2)
        error(assembly, "branch or jump offset must be even", text);
    int64_t limit = INT64_C(1) << (bits - 1);
    return field(assembly, value, -limit, limit - 1, (uint32_t)(2 * limit - 1));
}

typedef enum { R, I, SHIFT, LOAD, STORE, BRANCH, U, J, JALR } Format;

typedef struct {
    const char *name;
    Format format;
    uint32_t opcode, funct3, funct7;
} Instruction;

static const Instruction instructions[] = {
    {"add", R, 0x33, 0, 0}, {"sub", R, 0x33, 0, 0x20},
    {"sll", R, 0x33, 1, 0}, {"slt", R, 0x33, 2, 0},
    {"sltu", R, 0x33, 3, 0}, {"xor", R, 0x33, 4, 0},
    {"srl", R, 0x33, 5, 0}, {"sra", R, 0x33, 5, 0x20},
    {"or", R, 0x33, 6, 0}, {"and", R, 0x33, 7, 0},
    {"addi", I, 0x13, 0, 0}, {"slti", I, 0x13, 2, 0},
    {"sltiu", I, 0x13, 3, 0}, {"xori", I, 0x13, 4, 0},
    {"ori", I, 0x13, 6, 0}, {"andi", I, 0x13, 7, 0},
    {"slli", SHIFT, 0x13, 1, 0}, {"srli", SHIFT, 0x13, 5, 0},
    {"srai", SHIFT, 0x13, 5, 0x20},
    {"lb", LOAD, 0x03, 0, 0}, {"lh", LOAD, 0x03, 1, 0},
    {"lw", LOAD, 0x03, 2, 0}, {"lbu", LOAD, 0x03, 4, 0},
    {"lhu", LOAD, 0x03, 5, 0},
    {"sb", STORE, 0x23, 0, 0}, {"sh", STORE, 0x23, 1, 0},
    {"sw", STORE, 0x23, 2, 0},
    {"beq", BRANCH, 0x63, 0, 0}, {"bne", BRANCH, 0x63, 1, 0},
    {"blt", BRANCH, 0x63, 4, 0}, {"bge", BRANCH, 0x63, 5, 0},
    {"bltu", BRANCH, 0x63, 6, 0}, {"bgeu", BRANCH, 0x63, 7, 0},
    {"lui", U, 0x37, 0, 0}, {"auipc", U, 0x17, 0, 0},
    {"jal", J, 0x6f, 0, 0}, {"jalr", JALR, 0x67, 0, 0}
};

static uint32_t encode_instruction(const Assembly *assembly, Operation op,
                                   const Instruction *inst, uint32_t pc)
{
    char **args = op.operands;
    uint32_t base = inst->opcode | (inst->funct3 << 12) | (inst->funct7 << 25);
    uint32_t rd, rs1, rs2, imm;
    int64_t offset;

    switch (inst->format) {
    case R:
        expect(assembly, op, 3);
        rd = reg(assembly, args[0]);
        rs1 = reg(assembly, args[1]);
        rs2 = reg(assembly, args[2]);
        return base | (rd << 7) | (rs1 << 15) | (rs2 << 20);
    case I:
    case SHIFT:
        expect(assembly, op, 3);
        rd = reg(assembly, args[0]);
        rs1 = reg(assembly, args[1]);
        offset = number(assembly, args[2]);
        imm = inst->format == SHIFT ? field(assembly, offset, 0, 31, 31)
                                    : field(assembly, offset, -2048, 2047, 0xfff);
        return base | (rd << 7) | (rs1 << 15) | (imm << 20);
    case LOAD:
    case JALR:
        if (inst->format == JALR && op.count == 3) {
            rs1 = reg(assembly, args[1]);
            offset = number(assembly, args[2]);
        } else {
            expect(assembly, op, 2);
            memory_operand(assembly, args[1], &rs1, &offset);
        }
        rd = reg(assembly, args[0]);
        imm = field(assembly, offset, -2048, 2047, 0xfff);
        return base | (rd << 7) | (rs1 << 15) | (imm << 20);
    case STORE:
        expect(assembly, op, 2);
        rs2 = reg(assembly, args[0]);
        memory_operand(assembly, args[1], &rs1, &offset);
        imm = field(assembly, offset, -2048, 2047, 0xfff);
        return base | ((imm & 31) << 7) | (rs1 << 15) | (rs2 << 20) | ((imm >> 5) << 25);
    case BRANCH:
        expect(assembly, op, 3);
        rs1 = reg(assembly, args[0]);
        rs2 = reg(assembly, args[1]);
        imm = relative(assembly, args[2], pc, 13);
        return base | ((imm & 0x800) >> 4) | ((imm & 0x1e) << 7) |
               (rs1 << 15) | (rs2 << 20) | ((imm & 0x7e0) << 20) | ((imm & 0x1000) << 19);
    case U:
        expect(assembly, op, 2);
        rd = reg(assembly, args[0]);
        imm = field(assembly, number(assembly, args[1]), -524288, 1048575, 0xfffff);
        return base | (rd << 7) | (imm << 12);
    case J:
        expect(assembly, op, 2);
        rd = reg(assembly, args[0]);
        imm = relative(assembly, args[1], pc, 21);
        return base | (rd << 7) | (imm & 0xff000) | ((imm & 0x800) << 9) |
               ((imm & 0x7fe) << 20) | ((imm & 0x100000) << 11);
    }
    abort();
}

static uint32_t fence_mask(const Assembly *assembly, const char *text)
{
    uint32_t mask = 0;
    for (const char *c = text; *c; ++c) {
        const char *flags = "wroi";
        const char *flag = strchr(flags, *c);
        if (!flag || (mask & (1u << (flag - flags))))
            error(assembly, "invalid fence flags", text);
        mask |= 1u << (flag - flags);
    }
    return mask;
}

static uint32_t csr_address(const Assembly *assembly, const char *name)
{
    static const struct {
        const char *name;
        uint32_t address;
    } names[] = {
        {"mstatus", 0x300}, {"mie", 0x304}, {"mtvec", 0x305},
        {"mepc", 0x341}, {"mcause", 0x342}
    };
    for (size_t i = 0; i < sizeof names / sizeof *names; ++i) {
        if (!strcmp(name, names[i].name))
            return names[i].address;
    }
    return field(assembly, number(assembly, name), 0, 0xfff, 0xfff);
}

static uint32_t encode(const Assembly *assembly, Operation op, uint32_t pc)
{
    if (!strcmp(op.name, "csrrw") || !strcmp(op.name, "csrrs")) {
        expect(assembly, op, 3);
        uint32_t rd = reg(assembly, op.operands[0]);
        uint32_t csr = csr_address(assembly, op.operands[1]);
        uint32_t rs1 = reg(assembly, op.operands[2]);
        uint32_t funct3 = !strcmp(op.name, "csrrw") ? 1 : 2;
        return (csr << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | 0x73;
    }
    if (!strcmp(op.name, "mret")) {
        expect(assembly, op, 0);
        return 0x30200073;
    }
    if (!strcmp(op.name, ".word")) {
        expect(assembly, op, 1);
        const Label *label = find_label(assembly, op.operands[0]);
        if (label)
            return label->address;
        return field(assembly, number(assembly, op.operands[0]), INT32_MIN,
                     UINT32_MAX, UINT32_MAX);
    }
    if (!strcmp(op.name, "fence")) {
        if (!op.count)
            return 0x0ff0000f;
        expect(assembly, op, 2);
        return 0x0f | (fence_mask(assembly, op.operands[0]) << 24) |
                      (fence_mask(assembly, op.operands[1]) << 20);
    }
    if (!strcmp(op.name, "ecall") || !strcmp(op.name, "ebreak")) {
        expect(assembly, op, 0);
        return !strcmp(op.name, "ecall") ? 0x00000073 : 0x00100073;
    }
    for (size_t i = 0; i < sizeof instructions / sizeof *instructions; ++i) {
        if (!strcmp(op.name, instructions[i].name))
            return encode_instruction(assembly, op, &instructions[i], pc);
    }
    error(assembly, "unknown instruction or directive", op.name);
    return 0;
}

static void encode_operation(const Assembly *assembly, Operation op, uint32_t pc,
                             uint32_t words[2])
{
    char **args = op.operands;
    if (!strcmp(op.name, "li")) {
        int64_t value = li_value(assembly, op);
        uint32_t rd = reg(assembly, args[0]);
        uint32_t bits = (uint32_t)value;
        if (small_immediate(value)) {
            words[0] = 0x13 | (rd << 7) | ((bits & 0xfff) << 20);
        } else {
            // ADDI sign-extends its low 12 bits, so round the LUI field up.
            words[0] = 0x37 | (rd << 7) | ((bits + 0x800u) & 0xfffff000u);
            words[1] = 0x13 | (rd << 7) | (rd << 15) | ((bits & 0xfff) << 20);
        }
        return;
    }
    if (!strcmp(op.name, "nop")) {
        expect(assembly, op, 0);
        op = (Operation){"addi", {"zero", "zero", "0"}, 3};
    } else if (!strcmp(op.name, "mv")) {
        expect(assembly, op, 2);
        op = (Operation){"addi", {args[0], args[1], "0"}, 3};
    } else if (!strcmp(op.name, "j")) {
        expect(assembly, op, 1);
        op = (Operation){"jal", {"zero", args[0]}, 2};
    } else if (!strcmp(op.name, "ret")) {
        expect(assembly, op, 0);
        op = (Operation){"jalr", {"zero", "ra", "0"}, 3};
    } else if (!strcmp(op.name, "beqz") || !strcmp(op.name, "bnez")) {
        expect(assembly, op, 2);
        char *branch = !strcmp(op.name, "beqz") ? "beq" : "bne";
        op = (Operation){branch, {args[0], "zero", args[1]}, 3};
    }
    words[0] = encode(assembly, op, pc);
}

static void second_pass(Assembly *assembly, FILE *output)
{
    for (size_t i = 0; i < assembly->statement_count; ++i) {
        Statement *statement = &assembly->statements[i];
        assembly->line = statement->line;
        Operation op = parse_operation(assembly, statement->text);
        if (!strcmp(op.name, ".org")) {
            for (unsigned word = 0; word < statement->words; ++word)
                fputs("00000000\n", output);
            continue;
        }
        uint32_t words[2];
        encode_operation(assembly, op, statement->address, words);
        for (unsigned word = 0; word < statement->words; ++word)
            fprintf(output, "%08" PRIx32 "\n", words[word]);
    }
}

static void output_error(const char *path)
{
    perror(path);
    exit(EXIT_FAILURE);
}

static void write_hex(Assembly *assembly, const char *path)
{
    // Validate the entire source before opening the destination.
    FILE *image = tmpfile();
    if (!image)
        output_error("tmpfile");
    second_pass(assembly, image);
    if (ferror(image) || fflush(image) == EOF || fseek(image, 0, SEEK_SET))
        output_error("temporary image");

    FILE *output = path ? fopen(path, "w") : stdout;
    if (!output)
        output_error(path);
    const char *destination = path ? path : "stdout";
    char buffer[4096];
    size_t size;
    while ((size = fread(buffer, 1, sizeof buffer, image)) != 0) {
        if (fwrite(buffer, 1, size, output) != size)
            output_error(destination);
    }
    if (ferror(image))
        output_error("temporary image");
    fclose(image);
    if (fclose(output) == EOF)
        output_error(destination);
}

int main(int argc, char **argv)
{
    if (argc != 2 && argc != 3) {
        fprintf(stderr, "usage: %s input.s [output.hex]\n", argv[0]);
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
    write_hex(&assembly, argc == 3 ? argv[2] : NULL);
    release(&assembly);
    return EXIT_SUCCESS;
}

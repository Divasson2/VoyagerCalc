/* test_prog15_long.c - HP-15C program listing past 896 bytes (15.2 pool registers below 0x80).
 *
 * The 15.2 pool starts at Nut 0x40, so a program can grow down through registers 0x7F..0x40.
 * Registers 0xFF..0x80 hold 896 bytes. The listing reader used to reject a program-end pointer
 * whose register was below 0x80, which made vc_inspect report 0 lines. Paste then treated the
 * next step as refused and restored the previous memory.
 *
 * This test builds 2 KB images and reads them through vc_inspect / vc_inspect_program. It does
 * not need firmware: the machine calls are stubbed and the Continuous Memory window is the image.
 *
 * SPDX-License-Identifier: MIT
 * Copyright (c) 2026 José González Divassón */
#include "voyager_core.h"
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static int fails, checks;
#define CHECK(cond, ...) do { checks++; if (!(cond)) { fails++; printf("  FAIL %s:%d: ", __FILE__, __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

static uint8_t mem[VC_MEMORY_SIZE];
static int variant = 152;

const uint8_t *vci_dump(const vc_calc *c) { (void)c; return mem; }
uint32_t vci_rom_base(const vc_calc *c) { (void)c; return 0; }
int vci_rom_word(const vc_calc *c, uint32_t rb, uint32_t i) { (void)c; (void)rb; (void)i; return -1; }
int vci_ext16(const vc_calc *c) { (void)c; return 0; }
int vci_flash_u16(const vc_calc *c, uint32_t addr) { (void)c; (void)addr; return -1; }
uint32_t vci_busy_ticks(const vc_calc *c) { (void)c; return 0; }
int vci_key_held(const vc_calc *c) { (void)c; return 0; }
int vc_model(const vc_calc *c) { (void)c; return VC_MODEL_15C; }
int vc_model_variant(const vc_calc *c) { (void)c; return variant; }
int vc_engine(const vc_calc *c) { (void)c; return VC_ENGINE_RUNNER; }
uint32_t vc_get_annunciators(vc_calc *c) { (void)c; return 0; }
int vc_mem16_layout(const vc_calc *c) { (void)c; return VC_MEM16_NONE; }

/* Program byte i, same layout as inspect.c: register 0xFF at dump 0x7E8, 7 bytes, growing down. */
static uint32_t byte_off(int i) {
    int r = i / 7;
    return 0x7E8u - 8u * (uint32_t)r + (uint32_t)(i % 7);
}
static void put_ptr(uint32_t off, int reg, int pos) {
    mem[off] = (uint8_t)reg;
    mem[off + 1] = (uint8_t)pos;
}
static void end_ptr(int nbytes, int *reg, int *pos) {
    if (nbytes <= 0) { *reg = 0; *pos = 0; return; }
    *reg = 0xFF - (nbytes - 1) / 7;
    *pos = (nbytes - 1) % 7 + 1;
}

/* n one-byte steps of digit 1 (opcode 0xF1). */
static void load_program(int lines) {
    int i, nbytes = 0, reg, pos;
    memset(mem, 0, sizeof mem);
    /* Plausible 15.2 map: R2 below 0xA0. The listing itself only needs S16 / S17 and the program bytes. */
    mem[0x118 + 6] = 0xC0;
    mem[0x118 + 5] = 0xC0;
    mem[0x118 + 4] = 0xC0;
    mem[0x118 + 3] = 0xC0;
    mem[0x118 + 2] = 0xC0;
    mem[0x118 + 1] = 0xC0;
    mem[0x118 + 0] = 0xC0;
    for (i = 0; i < lines; i++) mem[byte_off(nbytes++)] = 0xF1;     /* 1 */
    end_ptr(nbytes, &reg, &pos);
    put_ptr(0x70 + 8 * 0x16, reg, pos);         /* S16 program end */
    put_ptr(0x70 + 8 * 0x17, reg, pos);         /* S17 current step = last */
    printf("  image: %d lines, %d bytes, S16 reg 0x%02X pos %d\n", lines, nbytes, reg, pos);
}

static void expect_listing(const char *name, int want_lines, int want_bytes) {
    vc_calc *c = (vc_calc *)mem;               /* handle is unused; stubs ignore it */
    vc_inspect_info in;
    vc_pool15 pool;
    static vc_prog_line p[1200];
    int n, i;
    CHECK(vc_inspect(c, &in) == VC_OK, "%s: vc_inspect", name);
    CHECK(in.lines == want_lines, "%s: lines %d, want %d", name, in.lines, want_lines);
    CHECK(in.line == want_lines, "%s: current line %d, want %d", name, in.line, want_lines);
    n = vc_inspect_program(c, 1, p, 1200);
    CHECK(n == want_lines, "%s: listing %d, want %d", name, n, want_lines);
    if (n > 0) {
        CHECK(p[0].line == 1 && p[n - 1].line == want_lines, "%s: line numbers %d..%d", name, p[0].line, p[n - 1].line);
        CHECK(!strcmp(p[n - 1].mnemonic, "1"), "%s: last step '%s'", name, p[n - 1].mnemonic);
    }
    CHECK(vc_inspect_pool15(c, &pool) == VC_OK, "%s: pool", name);
    CHECK(pool.prog_bytes == want_bytes, "%s: pool prog_bytes %d, want %d", name, pool.prog_bytes, want_bytes);
    /* Reload is the same image read again, as after saving and opening a memory file. */
    CHECK(vc_inspect(c, &in) == VC_OK && in.lines == want_lines, "%s: listing after reload", name);
    for (i = 0; i < n && i < 3; i++)
        CHECK(p[i].len == 1 || p[i].len == 2, "%s: step %d len %d", name, i + 1, p[i].len);
}

int main(void) {
    printf("== HP-15C listing across the 896-byte pointer boundary\n");

    variant = 152;
    load_program(0);
    {
        vc_inspect_info in; vc_calc *c = (vc_calc *)mem;
        CHECK(vc_inspect(c, &in) == VC_OK && in.lines == 0, "empty program lines %d", in.lines);
        CHECK(vc_inspect_program(c, 1, NULL, 0) == 0, "empty listing");
    }

    load_program(448);                         /* stock 15.0 one-byte capacity, pointer stays above 0x80 */
    expect_listing("448 ones", 448, 448);

    load_program(896);                         /* exactly 896 bytes: last register 0x80 */
    expect_listing("896 ones", 896, 896);

    load_program(897);                         /* first byte in register 0x7F */
    expect_listing("897 ones", 897, 897);

    load_program(976);
    expect_listing("976 ones", 976, 976);

    /* 976 lines with two-byte steps, like the attached mix49-976 listing (1032 bytes). */
    {
        int nbytes = 0, reg, pos, lines = 0;
        memset(mem, 0, sizeof mem);
        mem[0x118 + 6] = 0xC0;
        mem[0x118 + 0] = 0x40;
        while (lines < 976) {
            if (lines == 0 || (lines % 17) == 1) {
                mem[byte_off(nbytes++)] = 0x0F;    /* f LBL A, two bytes */
                mem[byte_off(nbytes++)] = 0x0A;
            } else {
                mem[byte_off(nbytes++)] = 0xF1;
            }
            lines++;
        }
        end_ptr(nbytes, &reg, &pos);
        put_ptr(0x70 + 8 * 0x16, reg, pos);
        put_ptr(0x70 + 8 * 0x17, 0x7F, 1);         /* current step sitting in register 0x7F */
        printf("  mixed image: %d lines, %d bytes, S16 reg 0x%02X pos %d\n", lines, nbytes, reg, pos);
        {
            vc_calc *c = (vc_calc *)mem;
            vc_inspect_info in;
            static vc_prog_line p[1200];
            int n;
            CHECK(lines == 976 && nbytes > 896, "mixed %d lines %d bytes", lines, nbytes);
            CHECK(vc_inspect(c, &in) == VC_OK, "mixed inspect");
            CHECK(in.lines == lines, "mixed lines %d want %d", in.lines, lines);
            n = vc_inspect_program(c, 1, p, 1200);
            CHECK(n == lines, "mixed listing %d want %d", n, lines);
            if (n > 0) {
                CHECK(!strcmp(p[0].mnemonic, "LBL A") && p[0].len == 2, "mixed first '%s' len %d", p[0].mnemonic, p[0].len);
                CHECK(p[n - 1].line == lines, "mixed last line %d", p[n - 1].line);
            }
            CHECK(in.line > 0, "mixed current line %d (pointer in 0x7F)", in.line);
        }
    }

    /* 15.0 still lists a program that stays inside its own pool (base 0xA0). */
    variant = 150;
    load_program(200);
    expect_listing("15.0 200 ones", 200, 200);

    printf("%d checks, %d failed\n%s\n", checks, fails, fails ? "PROG15 LONG: FAIL" : "PROG15 LONG: OK");
    return fails != 0;
}

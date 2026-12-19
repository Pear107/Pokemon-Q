/*
 * mgba_harness.c — 无头 libmgba 实机（真实 GBA ROM）存档验证小工具。
 *
 * 构建（Ubuntu 22.04，已安装 mgba-sdl / libmgba-dev）：
 *   gcc tools/mgba_harness.c -o /tmp/mgba_harness -lmgba -lm
 * 准备真实 ROM（/tmp/pokeemerald 为 pokeemerald 源码）：
 *   cd /tmp/pokeemerald && make -j5 MODERN=1   # 产出 pokeemerald_modern.gba（16 MiB, BPEE）
 * 用法：
 *   /tmp/mgba_harness <rom.gba> <save.sav|-> <outdir> [动作...]
 * 动作：wait:N / shot:NAME / press:KEY[:N] / tap:KEY[:N] / dump:PATH / read:ADDR[:COUNT]
 *   KEY 可为 A/B/START/SELECT/UP/DOWN/LEFT/RIGHT/L/R，可用 + 组合（如 START+A）。
 * 示例（加载项目导出存档 → 主菜单 CONTINUE → 进入 LittlerootTown）：
 *   /tmp/mgba_harness /tmp/pokeemerald/pokeemerald_modern.gba /tmp/test_export.sav /tmp/mgout \
 *     wait:3300 press:START:20 wait:120 press:START:20 wait:120 press:START:20 wait:160 \
 *     shot:menu press:A:16 wait:240 shot:game
 * 说明：shot 输出 P6 PPM（240×160，libmgba 32 位像素内存序 B,G,R,A）；
 *       dump 从 mGBA 卡带 FLASH 镜像（GBASavedata）落盘真实 ROM 的 128 KiB .sav。
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <mgba/core/core.h>
#include <mgba/internal/gba/input.h>
#include <mgba/internal/gba/gba.h>
#include <mgba/core/config.h>
#include <mgba/core/log.h>
#include <mgba-util/vfs.h>
#include <mgba/gba/interface.h>

static void quietlog(struct mLogger* l, int cat, enum mLogLevel level, const char* fmt, va_list args) {
    (void)l; (void)cat; (void)level; (void)fmt; (void)args;
}

static color_t* g_vbuf = NULL;
static unsigned g_w = 240, g_h = 160;
static void save_png(struct mCore* core, const char* path) {
    (void)core;
    if (!g_vbuf) return;
    char ppm[600];
    snprintf(ppm, sizeof ppm, "%s.ppm", path);
    FILE* f = fopen(ppm, "wb");
    fprintf(f, "P6\n%u %u\n255\n", g_w, g_h);
    for (unsigned y = 0; y < g_h; y++) {
        for (unsigned x = 0; x < g_w; x++) {
            color_t c = g_vbuf[y * g_w + x];
            unsigned char rgb[3] = { (unsigned char)(c & 0xFF), (unsigned char)((c >> 8) & 0xFF), (unsigned char)((c >> 16) & 0xFF) };
            fwrite(rgb, 1, 3, f);
        }
    }
    fclose(f);
}

static void dump_save(struct mCore* core, const char* path) {
    void* data = NULL;
    size_t sz = core->savedataClone(core, &data);
    if (!sz || !data) {
        struct GBA* gba = (struct GBA*)core->board;
        struct GBASavedata* sd = &gba->memory.savedata;
        size_t s2 = GBASavedataSize(sd);
        size_t want = s2 > 0 ? s2 : 0x20000;
        fprintf(stderr, "savedataClone failed; fallback type=%d size=%zu data=%p vf=%p\n", (int)sd->type, s2, (void*)sd->data, (void*)sd->vf);
        data = calloc(1, want);
        if (sd->vf) {
            sd->vf->seek(sd->vf, 0, SEEK_SET);
            sz = sd->vf->read(sd->vf, data, want);
        } else if (sd->data) {
            memcpy(data, sd->data, want);
            sz = want;
        }
        if (!sz) { fprintf(stderr, "fallback also failed\n"); free(data); return; }
    }
    FILE* f = fopen(path, "wb");
    fwrite(data, 1, sz, f);
    fclose(f);
    free(data);
    fprintf(stderr, "dumped save %zu bytes to %s\n", sz, path);
}

int main(int argc, char** argv) {
    if (argc < 4) { fprintf(stderr, "usage: %s rom sav outdir [actions...]\n", argv[0]); return 2; }
    const char* rom = argv[1];
    const char* sav = argv[2];
    const char* outdir = argv[3];
    mLogSetDefaultLogger(&(struct mLogger){ .log = quietlog });
    struct mCore* core = mCoreCreate(mPLATFORM_GBA);
    if (!core) { fprintf(stderr, "mCoreCreate failed\n"); return 1; }
    if (!core->init(core)) { fprintf(stderr, "core init failed\n"); return 1; }
    mCoreInitConfig(core, "harness");
    struct mCoreOptions opts = {0};
    opts.skipBios = true;
    opts.useBios = false;
    opts.logLevel = 0;
    mCoreConfigLoadDefaults(&core->config, &opts);
    mCoreConfigMap(&core->config, &core->opts);
    if (!mCoreLoadFile(core, rom)) { fprintf(stderr, "load rom failed\n"); return 1; }
    core->loadConfig(core, &core->config);
    core->reset(core);
    if (sav && strcmp(sav, "-") != 0 && strcmp(sav, "none") != 0) {
        if (!mCoreLoadSaveFile(core, sav, false)) { fprintf(stderr, "load save failed\n"); return 1; }
        core->reset(core);
    }
    unsigned w = 240, h = 160;
    core->desiredVideoDimensions(core, &w, &h);
    color_t* vbuf = calloc(w * h, sizeof(color_t));
    g_vbuf = vbuf; g_w = w; g_h = h;
    core->setVideoBuffer(core, vbuf, w);
    core->reset(core);
    fprintf(stderr, "video %ux%u\n", w, h);
    int shot_idx = 0;
    char spath[512];
    // default: wait 500 frames, take screenshot
    int frames = 0;
    if (argc == 4) {
        for (int i = 0; i < 520; i++) core->runFrame(core);
        frames = 520;
        snprintf(spath, sizeof spath, "%s/shot_%s_default.png", outdir, sav ? "sav" : "new");
        save_png(core, spath);
    }
    // actions: "wait:N" "shot:NAME" "press:KEY:N" "tap:KEY:N" "dump:PATH"
    for (int a = 4; a < argc; a++) {
        char buf[256]; strncpy(buf, argv[a], 255); buf[255]=0;
        char* cmd = strtok(buf, ":");
        char* p1 = strtok(NULL, ":");
        char* p2 = strtok(NULL, ":");
        if (!cmd) continue;
        if (!strcmp(cmd, "wait")) {
            int n = p1 ? atoi(p1) : 60;
            for (int i = 0; i < n; i++) core->runFrame(core);
            frames += n;
        } else if (!strcmp(cmd, "shot")) {
            snprintf(spath, sizeof spath, "%s/%s_%02d.png", outdir, p1 ? p1 : "shot", shot_idx++);
            save_png(core, spath);
        } else if (!strcmp(cmd, "dump")) {
            dump_save(core, p1 ? p1 : "/tmp/mgba_dump.sav");
        } else if (!strcmp(cmd, "press") || !strcmp(cmd, "tap")) {
            uint32_t keys = 0;
            if (p1) {
                char* k = strtok(p1, "+");
                while (k) {
                    if (!strcmp(k, "A")) keys |= 1u << GBA_KEY_A;
                    else if (!strcmp(k, "B")) keys |= 1u << GBA_KEY_B;
                    else if (!strcmp(k, "START")) keys |= 1u << GBA_KEY_START;
                    else if (!strcmp(k, "SELECT")) keys |= 1u << GBA_KEY_SELECT;
                    else if (!strcmp(k, "UP")) keys |= 1u << GBA_KEY_UP;
                    else if (!strcmp(k, "DOWN")) keys |= 1u << GBA_KEY_DOWN;
                    else if (!strcmp(k, "LEFT")) keys |= 1u << GBA_KEY_LEFT;
                    else if (!strcmp(k, "RIGHT")) keys |= 1u << GBA_KEY_RIGHT;
                    else if (!strcmp(k, "L")) keys |= 1u << GBA_KEY_L;
                    else if (!strcmp(k, "R")) keys |= 1u << GBA_KEY_R;
                    k = strtok(NULL, "+");
                }
            }
            int n = p2 ? atoi(p2) : 8;
            core->setKeys(core, keys);
            fprintf(stderr, "press keys=%08x get=%08x n=%d keyinput_before=%04x\n", keys, core->getKeys(core), n, core->busRead16(core, 0x04000130));
            for (int i = 0; i < n; i++) {
                core->runFrame(core);
                if (i < 2) fprintf(stderr, "  frame %d keyinput=%04x keysActive=%04x\n", i, core->busRead16(core, 0x04000130), (unsigned)((struct GBA*)core->board)->keysActive);
            }
            core->setKeys(core, 0);
            frames += n;
            if (!strcmp(cmd, "tap")) {
                for (int i = 0; i < 6; i++) core->runFrame(core);
                frames += 6;
            }
        } else if (!strcmp(cmd, "read")) {
            // read 32-bit at address p1, optional count p2
            if (p1) {
                uint32_t addr = (uint32_t)strtoul(p1, NULL, 0);
                int cnt = p2 ? atoi(p2) : 8;
                printf("READ 0x%08x:", addr);
                for (int i = 0; i < cnt; i++) printf(" %08x", core->busRead32(core, addr + i*4));
                printf("\n");
            }
        } else if (!strcmp(cmd, "waitmem")) {
            // wait until *(u16*)addr != 0 or timeout
            uint32_t addr = p1 ? (uint32_t)strtoul(p1, NULL, 0) : 0;
            int n = p2 ? atoi(p2) : 600;
            for (int i = 0; i < n; i++) core->runFrame(core);
            if (addr) printf("MEM 0x%08x = %08x\n", addr, core->busRead32(core, addr));
            frames += n;
        }
    }
    fprintf(stderr, "frames=%d coreframes=%u\n", frames, core->frameCounter(core));
    free(vbuf);
    core->deinit(core);
    return 0;
}

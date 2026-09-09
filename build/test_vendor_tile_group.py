#!/usr/bin/env python3
"""Host ASan/UBSan test of the actual legacy/full DRM tile-ID entry points."""
import os
from pathlib import Path
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "drivers/gpu/drm/drm_connector.c").read_text()
header = (root / "include/drm/drm_connector.h").read_text()
group = re.search(r"struct drm_tile_group \{.*?\n\};", header, re.S)[0]
start = source.index("static struct drm_tile_group *drm_get_tile_group(")
end = source.index("EXPORT_SYMBOL(drm_mode_create_tile_group);", start)
functions = source[start:end]
prefix = r"""
#include <assert.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
typedef uint8_t u8;
struct kref { int refs; };
struct drm_tile_group;
struct idr { struct drm_tile_group *entry[8]; };
struct drm_device { struct { int idr_mutex; struct idr tile_idr; } mode_config; };
#define GFP_KERNEL 0
#define EXPORT_SYMBOL(name)
#define mutex_lock(p) ((void)(p))
#define mutex_unlock(p) ((void)(p))
#define kzalloc(n, g) calloc(1, n)
#define kfree free
#define idr_for_each_entry(map, tg, id) \
    for ((id) = 1; (id) < 8; (id)++) if (((tg) = (map)->entry[id]) != NULL)
static void kref_init(struct kref *r) { r->refs = 1; }
static int kref_get_unless_zero(struct kref *r) { if (!r->refs) return 0; ++r->refs; return 1; }
static int idr_alloc(struct idr *map, void *p, int start, int end, int g) {
    for (int i = start; i < 8; ++i) if (!map->entry[i]) { map->entry[i] = p; return i; }
    return -1;
}
"""
tests = r"""
int main(void) {
    struct drm_device dev = {};
    char *legacy = malloc(8), *full = malloc(9);
    struct drm_tile_group *old, *a, *b;
    assert(legacy && full);
    memcpy(legacy, "12345678", 8);
    memcpy(full, legacy, 8);
    old = drm_mode_create_tile_group(&dev, legacy);
    assert(old && old->group_data[8] == 0);
    assert(drm_mode_get_tile_group(&dev, legacy) == old);
    full[8] = 1;
    assert(!drm_mode_get_tile_group_id(&dev, full));
    a = drm_mode_create_tile_group_id(&dev, full);
    assert(a && drm_mode_get_tile_group_id(&dev, full) == a);
    full[8] = 2;
    assert(!drm_mode_get_tile_group_id(&dev, full));
    b = drm_mode_create_tile_group_id(&dev, full);
    assert(b && a != b && drm_mode_get_tile_group_id(&dev, full) == b);
    assert(drm_mode_get_tile_group(&dev, legacy) == old);
    for (int i = 1; i < 8; ++i) free(dev.mode_config.tile_idr.entry[i]);
    free(legacy);
    free(full);
    puts("DRM tile IDs: legacy 8-byte buffers and distinct 9-byte IDs passed");
}
"""
with tempfile.TemporaryDirectory() as directory:
    path = Path(directory)
    (path / "test.c").write_text(prefix + group + functions + tests)
    subprocess.run([os.environ.get("CC", "cc"), "-g", "-O1",
                    "-fsanitize=address,undefined", "-fno-omit-frame-pointer",
                    str(path / "test.c"), "-o", str(path / "test")], check=True)
    subprocess.run([str(path / "test")], check=True,
                   env={**os.environ, "ASAN_OPTIONS": "detect_leaks=1"})

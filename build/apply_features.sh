#!/usr/bin/env bash
#
# apply_features.sh -- apply the YuccaA feature set onto the clean sm8650 base.
#
# Runs from the kernel source root. Driven by environment:
#   MODE        resukisu (default) | lkm
#   CACHE       directory for fetched upstream patch sources
#   SUSFS_PIN           susfs4ksu commit to use
#   SUPER_BUILDERS_PIN  Super-Builders commit to use for ZeroMount
#   WILD_PIN            WildKernels/kernel_patches commit to use
#
# resukisu : KSU built-in + SUSFS + ZeroMount + everything else
# lkm      : pure kernel (no KSU/SUSFS/ZeroMount); KSU is injected at flash time
#            by the KSU manager app patching init_boot. SUSFS must be OFF
#            because fs/susfs.c references ksu_* symbols that only link with
#            CONFIG_KSU=y.
set +e
KROOT="$(pwd)"
MODE="${MODE:-resukisu}"
CACHE="${CACHE:-$KROOT/.build_cache}"
SUSFS_PIN="${SUSFS_PIN:-153f88df3be2501d2d33364f8fe05247aecb3cef}" # SUSFS v2.3.0, 2026-09-06
SUSFS_BRANCH="${SUSFS_BRANCH:-gki-android14-6.1}"
SUPER_BUILDERS_PIN="${SUPER_BUILDERS_PIN:-c2cb71614868fe742cbffee2b6f3126523432673}" # android14-6.1 ReSukiSU ZeroMount
WILD_PIN="${WILD_PIN:-5a5d5d8}"
SUSFS_URL=https://github.com/ShirkNeko/susfs4ksu.git
SUPER_BUILDERS_URL=https://github.com/Enginex0/Super-Builders.git
WILD_URL=https://github.com/WildKernels/kernel_patches.git
RESUKISU_REF="${RESUKISU_REF:-f1dd81dc96d7f3f6691e6ac8b50fba9ae8a2f17c}"
RESUKISU_SETUP="https://raw.githubusercontent.com/ReSukiSU/ReSukiSU/${RESUKISU_REF}/kernel/setup.sh"
BBG_SETUP=https://github.com/vc-teahouse/Baseband-guard/raw/main/setup.sh
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$CACHE"

log(){ echo "[features:$MODE] $*"; }

clone_pin(){ # url pin destdir
  local url="$1" pin="$2" dst="$3"
  if [ ! -d "$dst/.git" ]; then git clone --quiet "$url" "$dst" || return 1; fi
  git -C "$dst" fetch --quiet origin "$pin" 2>/dev/null
  git -C "$dst" checkout --quiet "$pin" 2>/dev/null || git -C "$dst" checkout --quiet "$pin"
}

try_patch(){ # patchfile label
  [ -f "$1" ] || { log "?miss $2"; return; }
  if /usr/bin/patch -p1 -R --dry-run -s -f --no-backup-if-mismatch <"$1" >/dev/null 2>&1; then log "=already $2"
  elif /usr/bin/patch -p1 --forward -F3 -s --no-backup-if-mismatch <"$1" >/dev/null 2>&1; then log "+ok $2"
  else log "!SKIP $2"; fi
  find . -name '*.rej' -delete 2>/dev/null; find . -name '*.orig' -delete 2>/dev/null; }

require_patch(){ # patchfile label
  [ -f "$1" ] || { log "!miss $2"; exit 1; }
  if /usr/bin/patch -p1 -R --dry-run -s -f --no-backup-if-mismatch <"$1" >/dev/null 2>&1; then
    log "=already $2"
  elif /usr/bin/patch -p1 --forward -F3 -s --no-backup-if-mismatch <"$1" >/dev/null 2>&1; then
    log "+ok $2"
  else
    log "!FAIL $2"
    find . -name '*.rej' -print
    exit 1
  fi
  find . -name '*.rej' -delete 2>/dev/null; find . -name '*.orig' -delete 2>/dev/null
}

fix_zeromount_task_mmu(){
  python3 - <<'PY'
import pathlib
import sys

p = pathlib.Path('fs/proc/task_mmu.c')
if not p.exists():
    sys.exit(0)

lines = p.read_text().splitlines(keepends=True)
clean = []
i = 0
while i < len(lines):
    if (
        lines[i].strip() == '#ifdef CONFIG_ZEROMOUNT'
        and i + 2 < len(lines)
        and 'zeromount_spoof_mmap_metadata(inode, &dev, &ino);' in lines[i + 1]
        and lines[i + 2].strip() == '#endif'
    ):
        i += 3
        continue
    clean.append(lines[i])
    i += 1

hook = [
    '#ifdef CONFIG_ZEROMOUNT\n',
    '\t\tzeromount_spoof_mmap_metadata(inode, &dev, &ino);\n',
    '#endif\n',
]

for start, line in enumerate(clean):
    if line.startswith('\tif (file) {'):
        for end in range(start + 1, len(clean)):
            if clean[end].startswith('\t}'):
                block = ''.join(clean[start:end])
                if (
                    'struct inode *inode' in block
                    and 'dev = inode->i_sb->s_dev;' in block
                    and 'ino = inode->i_ino;' in block
                ):
                    clean[end:end] = hook
                    p.write_text(''.join(clean))
                    sys.exit(0)
                break

raise SystemExit('ZeroMount task_mmu fixup failed: file-backed VMA block not found')
PY
  log "  ZeroMount task_mmu metadata hook fixed"
}

zeromount_core_present(){
  [ -f fs/zeromount.c ] &&
    [ -f include/linux/zeromount.h ] &&
    grep -q 'config ZEROMOUNT' fs/Kconfig &&
    grep -q 'CONFIG_ZEROMOUNT' fs/Makefile &&
    grep -q 'zeromount_getname_hook' fs/namei.c &&
    grep -q 'zeromount_inject_dents' fs/readdir.c
}

############################################################
log "1/7 ReSukiSU sources (KSU symlink must resolve at Kconfig time, even in lkm)"
( set -o pipefail; curl -fLSs "$RESUKISU_SETUP" | bash -s "$RESUKISU_REF" ) || exit 1
[ "$(git -C KernelSU rev-parse HEAD)" = "$RESUKISU_REF" ] || { log "ReSukiSU revision mismatch"; exit 1; }
grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig && log "  KSU sources present"

if [ "$MODE" = "resukisu" ]; then
  log "2/7 SUSFS @ $SUSFS_PIN"
  clone_pin "$SUSFS_URL" "$SUSFS_PIN" "$CACHE/susfs" || exit 1
  cp -rf "$CACHE/susfs/kernel_patches/fs/." fs/
  cp -rf "$CACHE/susfs/kernel_patches/include/linux/." include/linux/
  /usr/bin/patch -p1 --forward --fuzz=3 < "$CACHE/susfs/kernel_patches/50_add_susfs_in_gki-android14-6.1.patch" >/dev/null 2>&1
  # ACK-6.1.x include-area skew rejects the susfs namespace.c include hunk; add it,
  # plus the CL_COPY_MNT_NS define the same rejected hunk carries.
  if ! grep -q "linux/susfs_def.h" fs/namespace.c; then
    perl -0pi -e 's{#include <linux/mnt_idmapping.h>\n}{#include <linux/mnt_idmapping.h>\n#ifdef CONFIG_KSU_SUSFS_SUS_MOUNT\n#include <linux/susfs_def.h>\n#endif\n}' fs/namespace.c
    perl -0pi -e 's{#include "internal.h"\n}{#include "internal.h"\n#ifdef CONFIG_KSU_SUSFS_SUS_MOUNT\nextern bool susfs_is_current_ksu_domain(void);\nextern struct static_key_true susfs_is_sdcard_android_data_not_decrypted;\n#define CL_COPY_MNT_NS BIT(25) /* used by copy_mnt_ns() */\n#endif\n}' fs/namespace.c
  fi
  log "  Super-Builders ZeroMount patch @ $SUPER_BUILDERS_PIN"
  clone_pin "$SUPER_BUILDERS_URL" "$SUPER_BUILDERS_PIN" "$CACHE/super_builders" || exit 1
  SB_PATCHES="$CACHE/super_builders/android14-6.1/ReSukiSU/patches"
  if zeromount_core_present; then
    log "=already zeromount"
  else
    require_patch "$SB_PATCHES/60_zeromount-android14-6.1.patch" zeromount
  fi
  fix_zeromount_task_mmu

  # Keep ReSukiSU/SUSFS SELinux hide intact. ReSukiSU detects the SUSFS
  # manual hook via kernel/tools/susfs_compat.mk and exposes the needed
  # fake_status symbols from feature/selinux_hide.c.
  log "  susfs rejects: $(find . -name '*.rej'|wc -l); setresuid hook: $(grep -c ksu_handle_setresuid kernel/sys.c)"
  find . -name '*.rej' -delete 2>/dev/null; find . -name '*.orig' -delete 2>/dev/null
else
  log "2/7 SUSFS skipped (lkm: pure kernel)"
  log "  ZeroMount skipped (lkm: pure kernel)"
fi

log "3/7 Baseband-guard"
( export PATH="/usr/bin:/bin:$PATH"; curl -fsSL "$BBG_SETUP" | bash >/dev/null 2>&1 ) && log "  bbg ok"

log "4/7 retained Unicode/Droidspaces patches @ $WILD_PIN"
clone_pin "$WILD_URL" "$WILD_PIN" "$CACHE/wild"
W="$CACHE/wild/common"


log "5/7 unicode + droidspaces + NTSync"
try_patch "$W/unicode_bypass_fix_6.1+.patch" unicode
try_patch "$W/droidspaces/fix_sysvipc_kabi_6_7_8.patch" droidspaces_kabi
# NTSync: vendored upstream driver (build/features/ntsync) -- no external fetch.
cp -f "$HERE/features/ntsync/ntsync.c" drivers/misc/ntsync.c
cp -f "$HERE/features/ntsync/ntsync.h" include/uapi/linux/ntsync.h
python3 - <<'PY'
import pathlib
kc = pathlib.Path('drivers/misc/Kconfig'); s = kc.read_text()
if 'config NTSYNC' not in s:
    stanza = ('config NTSYNC\n\ttristate "NT synchronization primitive emulation"\n'
              '\tdefault\tm\n\thelp\n'
              '\t  Kernel support for Windows NT synchronization primitive\n'
              '\t  emulation (Wine/Proton). If unsure, say N.\n\n')
    i = s.rfind('\nendmenu')
    kc.write_text((s + '\n' + stanza) if i < 0 else (s[:i+1] + stanza + s[i+1:]))
    print('  ntsync: Kconfig stanza inserted')
mk = pathlib.Path('drivers/misc/Makefile'); m = mk.read_text()
if 'CONFIG_NTSYNC)' not in m:
    mk.write_text(m + '\nobj-$(CONFIG_NTSYNC)\t+= ntsync.o\n')
    print('  ntsync: Makefile wired')
PY
log "  ntsync.c (vendored): $([ -f drivers/misc/ntsync.c ] && echo yes || echo no)"

log "6/7 Re:Kernel (vendored)"
mkdir -p drivers/rekernel
cp -f "$HERE/features/rekernel/." drivers/rekernel/ 2>/dev/null
cp -f "$HERE/features/rekernel/"* drivers/rekernel/
grep -q 'drivers/rekernel/Kconfig' drivers/Kconfig || sed -i '/^endmenu/i source "drivers/rekernel/Kconfig"' drivers/Kconfig
grep -q 'rekernel/' drivers/Makefile || printf '\nobj-$(CONFIG_REKERNEL) += rekernel/\n' >> drivers/Makefile
log "  rekernel wired: $(ls drivers/rekernel | tr '\n' ' ')"

log "7/7 IPv6 NAT hide (config_data scrubs CONFIG_IP6_NF_NAT=y so /proc/config.gz hides it)"
python3 - <<'PY'
import pathlib
p=pathlib.Path('kernel/Makefile'); s=p.read_text()
if 'IP6_NF_NAT_FIX_MARKER' not in s:
    blk='\n# IP6_NF_NAT_FIX_MARKER\ndefine config_fix\n\tif grep -q \'^CONFIG_IP6_NF_NAT=y\' $@; then sed -i \'s/^CONFIG_IP6_NF_NAT=y$$/CONFIG_IP6_NF_NAT=n/\' $@; fi\nendef\n'
    n='filechk_cat = cat $<\n'; i=s.find(n)
    if i>=0:
        s=s[:i+len(n)]+blk+s[i+len(n):]
        r='$(obj)/config_data: arch/arm64/configs/gki_defconfig FORCE\n\t$(call filechk,cat)\n'
        if r in s: s=s.replace(r, r+'\t$(Q)$(config_fix)\n',1)
        p.write_text(s); print('[features] ipv6 hide applied')
PY
# ReSukiSU has its own su compatibility implementation. SUSFS 2.3's
# install_su_fd post-exec API is not part of the pinned ReSukiSU revision.
if [ "$MODE" = "resukisu" ]; then
  compat_patch="$HERE/features/resukisu-susfs-2.3.patch"
  if ! /usr/bin/patch -p1 -R --forward --dry-run --batch --fuzz=0 < "$compat_patch" >/dev/null 2>&1; then
    /usr/bin/patch -p1 --forward --batch --fuzz=0 --no-backup-if-mismatch < "$compat_patch" || exit 1
  fi
fi
log "feature application complete"

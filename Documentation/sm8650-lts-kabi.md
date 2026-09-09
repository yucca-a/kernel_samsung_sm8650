# SM8650 6.1.187 vendor ABI repair

This is a candidate repair for the reported LKM first-splash / black-screen
reboot. The exact firmware, vendor module set and pstore were not available;
the first runtime failure has not been identified from a device log.

The kernel remains on 6.1.187. Wild performance patch removal and the existing
LKM/ReSuki feature selections are unchanged. Module version checks stay enabled.

## Confirmed regressions

Compared with d74232e2b (6.1.172), the released update changes vendor-facing
layouts and interfaces. Examples measured from the compiled arm64 kernels:

- task_struct remains 4800 bytes, but task flags, vendor-data offsets and the
  embedded thread offset change. Equal total size is not enough for ABI safety.
- bdi_writeback grows from 896 to 952 bytes and backing_dev_info from 1320 to
  1376 bytes.
- xhci_hcd grows from 7440 to 7448 bytes; subsequent fields move.
- Qdisc members move despite its unchanged total size.
- GPIO direction and PCI resize APIs change argument lists under old names.
- DRM tile-group interfaces change from eight-byte to nine-byte input IDs.

The before-repair LKM comparison has 2794 CRC mismatches among 4248 baseline
exports selected from the common, Galaxy, Galaxy grey/presubmit and QCOM lists.

## Repair

Use existing KABI reserves for task, Qdisc, writeback and xHCI state. Keep
writeback work and action RCU storage outside the old vendor-visible layouts.
Restore old GPIO/PCI entry points and migrate changed in-tree callers to new
names. Preserve the connection-tracking helper assignment slot while keeping
creator tracking in allocator-owned storage.

Retain old eight-byte DRM tile-group entry points and introduce explicit
nine-byte entry points for new in-tree callers. The ninth stored byte fits
existing arm64 tail padding. Preserve the CPU hotplug enum slot and existing
XFRM/KVM field positions; restrict the new x86 MMIO field to CONFIG_X86.

Restore layout-neutral genksyms views where a new include, signedness or
flexible-array wrapper otherwise changes exported CRCs. These metadata changes
are accompanied by actual BTF layout checks, not forced CRC values.

## Validation

The baseline was rebuilt from d74232e2b with Samsung clang-r510928, the current
LKM configuration normalized by olddefconfig, and the retained Droidspaces
SYSVIPC reserve adaptation. New feature options absent in the old tree are not
part of this comparison. A host-only libbpf warning was demoted to build with
the local newer libc; target compiler flags were unchanged.

Validation:

- LKM and ReSuki Image compilation passed.
- In each mode, all 4248 selected baseline exports have matching CRCs and remain exported.
- In each mode, 28 selected core structures retain their old sizes and member offsets.
- Clean LKM feature application passed without skipped/rejected patches; every
  source file touched by this repair matches the incrementally built tree.
- Existing feature integration checks pass.
- An ASan/UBSan host test runs the actual DRM compatibility entry points with
  heap-allocated eight-byte buffers, and distinguishes nine-byte IDs with equal
  first eight bytes. It passes without out-of-bounds accesses.

Reproduce the checks:

```sh
python3 build/test_vendor_tile_group.py
bash build/test_feature_integration.sh
# Requires pyelftools and matching arm64 production configurations.
python3 build/check_vendor_abi.py BASELINE_OUT CURRENT_OUT \
  --types device task_struct bdi_writeback backing_dev_info Qdisc tc_action \
  xhci_hcd sdhci_host ucsi_connector drm_tile_group xfrm_dev_offload \
  nf_conntrack_expect net_device inode file mm_struct kvm_vcpu \
  kvm_mmio_fragment kvm_coalesced_mmio_ring kvm_stats_desc sock sk_buff \
  irq_desc irq_data drm_connector drm_device net pid_namespace \
  --symbols android/abi_gki_aarch64 android/abi_gki_aarch64_galaxy \
  android/abi_gki_aarch64_galaxy_grey android/abi_gki_aarch64_galaxy_presubmit \
  android/abi_gki_aarch64_qcom
```

## Limits

This does not prove real-device boot or universal GKI compatibility. The
unfiltered LKM comparison still has 105 differing exports outside the selected
lists. The exact vendor modules may import symbols not represented by those
lists. Debug/lockdep/KCOV and non-arm64 configurations are not covered.

Keep a known-working boot image for recovery. Test LKM boot first, then display,
storage/decryption, USB/charging, Wi-Fi/Bluetooth, sensors and suspend/wake.
If it still reboots, obtain pstore/ramoops and the exact model/firmware/ZIP name
before attributing the remaining failure to a specific subsystem.

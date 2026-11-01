# SM8650 Linux 6.1.191 LTS integration (2026-11-01)

Status: **local build and scoped vendor ABI validation passed**.
Merged locally into `codex/build-reliability-netlink-permissions`; published maintenance branch: `main`.
The integration branch is `codex/lts-6.1.191-candidate`. LKM-only maintenance
and the pre-existing local feature/build changes are preserved.

## Source and compatibility

Applied kernel.org incremental patches from 6.1.187 to 6.1.191 using three-way
merges against pristine upstream files. SHA-256 checksums were verified;
OpenPGP signatures were not verified. Exact source URLs and hashes are in
`Documentation/lts-sources-20261101.json`.

Core-owned state uses private allocations or Android KABI reserve slots.
Legacy exports and callback signatures use typed adapters where necessary.
Symbol CRCs are generated normally; module version checks stay enabled.
Implementation details and encoding/lifetime limits are in
`build/LTS_ABI_20261101.txt`.

The added DRM plane atomic_enable callback is deferred: this vendor ABI has no reserve slot and this source has no in-tree users. The established atomic_update/atomic_disable contract and other DRM fixes remain.

This Samsung/Android tree is not byte-identical to vanilla Linux, and these
results do not establish complete upstream CVE coverage.

## Validation results

- Independent fresh worktree, production arm64 defconfig and configured Samsung
  toolchain, `./build.sh lkm`, `PACK=0 ZIP_AFTER=0 USE_CCACHE=0`: **passed**.
- Pre-update local snapshot rebuilt with the corresponding LKM configuration.
- Union of available Android/Galaxy/QCOM symbol lists, restricted to exports
  present in that baseline: **0 differing/missing CRCs of 4248 symbols**.
- Explicit `build/vendor_abi_types.txt` profile: **0 layout changes across
  81 types** (size, old member offsets and bitfield widths).
- Two feature-preparation runs after the successful build: both passed and
  neither changed the built source fingerprint.
- Root-source guard, shell syntax and `git diff --check`: passed.
- Complete-image inventory still contains 58 changed/missing types
  and 22 differing/missing CRCs of 15687 exports outside the
  selected symbol gate. These are recorded, not hidden or treated as a global
  ABI guarantee. Internal types can change independently of the KMI profile.

The checker does not prove every C member type or runtime behavior. Actual
vendor-module binaries, device boot, storage/display/radio, suspend/resume,
other architectures and allmodconfig were not tested. No AnyKernel package
was produced and no phone was flashed. Compiler/configuration warnings remain
in the complete logs; the build is successful, not claimed warning-free.

## Reproduction and retained evidence

Baseline snapshot: `ae7b65e92add57943eede0f5c9ae563654d94754`
(`refs/codex/lts-merge-20261101/sm8650`), including earlier local LKM work.
Validated source snapshot: `6f85efe7464fc660369484143484a6670c0f791e`;
source tree: `24e0b09e89c0481267c66d475be922cf49ef99f2`. That ABI validation predates the README/release metadata update. Release builds are independently rebuilt from the published source commit; see the Release build/ABI manifests.

Artifacts and logs: `/home/yucca/kernels/local-build/lts-merge-20261101`.
Final build: `sm8650-final-build.json` and `sm8650-final-build.log`.
ABI gate: `sm8650-final-vendor-validation.json` (commands and artifact hashes).
Feature stability: `sm8650-final-features.json`.
Whole-image inventory: `sm8650-final-abi-inventory.json`.
Image: `/home/yucca/kernels/local-build/lts-merge-20261101/sm8650-final/out/lkm/arch/arm64/boot/Image`.
The Image's generated version suffix identifies the validated source snapshot.

```sh
./build.sh --check
MODE=lkm PACK=0 ZIP_AFTER=0 USE_CCACHE=0 ./build.sh lkm
symbols=()
for f in android/abi_gki_aarch64 android/abi_gki_aarch64_galaxy \
         android/abi_gki_aarch64_galaxy_grey \
         android/abi_gki_aarch64_galaxy_presubmit android/abi_gki_aarch64_qcom; do
    [ ! -f "$f" ] || symbols+=("$f")
done
python3 build/check_vendor_abi.py BASELINE_OUT CURRENT_OUT \
  --types-file build/vendor_abi_types.txt --symbols "${symbols[@]}"
```

Reproduction requires the same feature-cache revisions and toolchain as the
retained final worktree. The feature-prepared build worktree is separate from
the clean source committed to the maintenance branch.

## Publication identity

The three unpublished integration commits were re-attributed to `yucca-a`
using the account-linked GitHub noreply address before publication. Their
source trees are unchanged. Original validation snapshot IDs remain local
evidence; the baseline commit above is the corresponding published tree.

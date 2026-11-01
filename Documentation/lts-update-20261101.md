# SM8650 Linux 6.1.191 LTS candidate (2026-11-01)

Status: **candidate only; vendor ABI validation failed; not a flashable release**.
The normal maintenance worktree remains at Linux 6.1.187 with its existing
uncommitted LKM-only changes intact. This candidate is on `codex/lts-6.1.191-candidate`.

## Source

Applied the kernel.org incremental LTS patches from 6.1.187 to 6.1.191
using a three-way merge against the corresponding pristine upstream files.
Downloads were checked against the SHA-256 values published at
<https://cdn.kernel.org/pub/linux/kernel/>. This is checksum verification, not
an assertion that OpenPGP signatures were verified. Exact file hashes are in
`Documentation/lts-sources-20261101.json`.

Existing Samsung/Android differences and LKM-only build policy were retained.
The implementation includes vendor API adaptations in USB, F2FS, memory
management, networking and firmware drivers. It is not byte-identical to the
vanilla Linux release, and no claim of complete CVE coverage is made.

## Validation

- Native `./build.sh lkm`, Samsung toolchain, production defconfig, Image target: passed.
- The pre-update snapshot was rebuilt with the corresponding LKM configuration.
- Root-source guard and feature preparation: passed. Two consecutive feature
  passes produce the same tracked source tree.
- SM8550 ptrace patch was rebased and now checks before applying, fails on a
  mismatch and recognizes an already-applied patch. BBG object registration
  is deduplicated after its setup script.
- Selected Android/Galaxy/QCOM export CRCs: **2795 mismatches among 4248 exports**.
- Selected core-structure layout changes: net_device, bpf_prog_aux, Scsi_Host.
- Whole-image comparison: 102 changed/missing structures;
  10127 differing/missing CRCs among 15687 exports.

Equal total structure size does not establish compatibility: field offsets and
bit positions also matter. Module version checks remain enabled. CRC values
were not forced to match. Current differences include shared key-management and
TTY type changes, which propagate through many exported interfaces.
The report deliberately retains failing results.

The built-source worktree is `/home/yucca/kernels/local-build/lts-merge-20261101/sm8650-updated`. The review worktree is
`/home/yucca/kernels/kernel_samsung_sm8650_lts` and omits build-time feature modifications. Compiled Image is
`/home/yucca/kernels/local-build/lts-merge-20261101/sm8650-updated/out/lkm/arch/arm64/boot/Image`; it is for analysis only. Feature-script
and documentation cleanup after compilation was checked independently; a fresh
release build is still required after the outstanding ABI repair.

## Remaining work before promotion

Resolve vendor-facing layouts, enum values, exported function/callback
signatures and symbol CRC changes without removing the upstream correctness
fixes. Recheck the exact vendor module set, then perform device boot, storage,
display, radio and suspend tests. Allmodconfig, other architectures, external
modules and actual device boot were not tested. No AnyKernel ZIP was produced,
no device was flashed and no branch was pushed.

## Recovery and reproduction

Original snapshot: `851a6d9d6185e7e2755860b6d0988a307e7bdb8b` (`refs/codex/lts-merge-20261101/sm8650`).
The original worktree and unified normal build entry continue using the prior
maintenance branch. The full comparison artifacts and build logs are under
`/home/yucca/kernels/local-build/lts-merge-20261101`.

```sh
cd /home/yucca/kernels/kernel_samsung_sm8650_lts
./build.sh --check
./build.sh lkm --no-pack
```

Building this candidate does not imply that the ABI failure has been resolved.

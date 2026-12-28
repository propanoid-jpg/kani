# Native Windows support roadmap

Target x86_64-pc-windows-msvc first. Keep the compiler isolated from the
user's Rust installation. Development builds and commands are in [WINDOWS.md](WINDOWS.md).
Each stage should land in small independently testable commits.

## 1. Regression infrastructure and CI (P0, in progress)

- Run the Rust tests, the 15 suite/mode pairs from scripts/kani-regression.sh
  and a native Windows smoke suite. Keep filters for local reproduction.
- Record per-suite counts, timeouts, runner errors and logs. Never count
  an empty run, an unsupported OS call or a missing tool as a passing proof.
- Run the Windows build and regression on hosted Windows runners. Keep a
  short feedback path and a full run. Do not require a developer shell.
- Classify failures as platform gaps, fixture assumptions, tool availability
  or verifier defects. Retain visible failures until fixes are verified.
- Check the separate manifest-path case. Track the Linux Firecracker
  submodule build and the warnings-denied build separately from compiletest.
- Exit when a clean checkout can reproduce the inventory, the CI run
  publishes results for each suite, and every failure has a disposition.

Baseline before this stage: 391 passing Rust tests and 3 ignored. The kani
suite had 681 passing, 3 failing and 24 ignored. Two failures require POSIX
libc, and one reaches DeleteFileW. This is not the full regression baseline.

### First Windows runs

The runner now discovers all 15 upstream suite/mode pairs and the Windows
smoke suite. The hosted Windows 2022 build, smoke tests and explicit Cargo
manifest check have run successfully. Keep this phase open until the entire
matrix has been reviewed on one revision.

The first local runs identified these groups for follow-up:

- Path handling. Verbatim Windows paths and mixed separators caused empty
  coverage counts. The corrected coverage suite passed 20 of 20 tests.
  The Cargo UI suite passed 30 of 30 after fixing mixed cdylib/rlib output
  and the verbose fixture. Standalone playback needs an executable suffix.
- Solver availability. Five UI tests still expect Kissat or CaDiCaL.
- Platform APIs. The pthread key fixture and the POSIX and DeleteFileW
  failures need separate Windows cases or models.
- Shell fixtures. Native Cargo wrapper, scanner, CBMC usage error and
  delayed-shared-body checks passed on retry. Private Windows test bundles
  now support only_instrument, cbmc_truncated_results, incomplete-marker
  and structured-warnings. verify_std_cmd passed with pinned Rust sources.
- Stage 3 also covers simple-kissat and live-configuration. Stage 5 covers
  DeleteFileW. Track POSIX libc and pthread assumptions in stages 7 and 6.
- Resource limits. Report timeouts separately and retry with the upstream
  timeout before diagnosing a verifier defect. The two upstream Firecracker
  examples are explicitly ignored.

### Preview follow-up

Local runs and targeted retries across revisions leave 12 cases for review.
Keep all of them enabled. This list is separate from the single-revision
hosted report in the Windows MSVC regression artifacts.

| Area | Cases | Next action |
| --- | --- | --- |
| Stage 3 | Five UI cases (unsigned loop synthesis, three solver options and the CaDiCaL attribute), cargo-kani/simple-kissat and json-handler/live-configuration | Check actual solver selection against JSON and diagnostics. CBMC reported MiniSAT when JSON named CaDiCaL. |
| Stage 5 | kani/Slice/pathbuf.rs | Model DeleteFileW and verify file state. |
| Stage 6 | cargo-kani/libc/check_create.expected | Determine the Windows equivalent of pthread key creation. |
| Stage 7 | kani/LibC/posix_memalign.rs and sysconf.rs | Separate POSIX-specific contracts from native equivalents. |
| Performance | expected/shadow/slices/slice_split/test.rs | Retry with the full timeout. A 12-bit object experiment was stopped after ten minutes without a verdict. |

The three slow autoharness fixtures passed on retry. The JSON suite
ran 17 of 18 successfully, with only live-configuration failing.
Preview 1 passed 404 Rust tests with 3 ignored, both native Windows
tests and the explicit Cargo manifest check locally.

## 2. Release and installation (P0, preview)

Build an optimized ZIP with kani-cov, working rustfmt and version metadata.
Verify playback, coverage, list, autoharness and installation from a clean
machine. Exercise Unicode, spaces and long paths. Preserve the default Rust
toolchain through setup, update and removal.

The tag workflow tests the ZIP on Windows Server 2022. It checks the digest,
revision, native ABI, allocator, counterexample playback, Cargo build script,
coverage, list and autoharness with an isolated PATH. The temporary install
uses spaces and Unicode and a proof path longer than 260 characters.
See [installation and updates](WINDOWS.md) for side-by-side extraction.
A hosted build machine includes MSVC. A separate stock Windows installation
without Build Tools still needs validation.

## 3. CBMC and solver parity (P0)

Reproduce the Windows CBMC build, evaluate CaDiCaL and Kissat, and benchmark
contract conversion at 12 and 16 object bits. Keep solver reporting accurate.
Reduce the need for an external C preprocessor without weakening checks.

## 4. Win32 memory, handles and errors (P0)

Model allocation, reallocation, deallocation, handle validity, ownership and
last-error semantics. Include failure paths and negative controls for invalid
access, double release and stale handles.

## 5. Filesystem and UTF-16 (P1)

Model file open, read, write, delete and close with consistent state and error
paths. Cover Windows path prefixes, empty paths and non-Unicode OsString data.

## 6. Synchronization and TLS (P1)

Define the supported execution model before adding SRW locks, critical sections,
wait operations and thread-local state. Report unsupported concurrency explicitly.

## 7. Remaining platform assumptions (P1)

Replace Unix-only process, path, timing and fixture dependencies. Exercise
multi-crate Cargo builds, native build scripts, diagnostics and editor reports.
Keep Git Bash a test dependency only while shell fixtures require it.

## 8. Additional targets (P2)

Validate ARM64 ABI and toolchain availability independently. Evaluate LLBC
and other optional backends with dedicated tests before claiming support.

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

### Preview 1 follow-up

Preview 1 left 12 cases for review. See the Preview 3 results below.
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

### Preview 3 regression review

A clean Windows x64 checkout at c3d8b81 ran all 18 suites using the
optimized bundle. Across suite entries, 2,029 passed, 725 were ignored,
four failed and none timed out. The ignored count includes 685 entries
from kani-fixme and both Linux Firecracker cases. Counts come from the
final compiletest summaries. The original runner read a nested playback
summary for script-based-pre. Commit 9bd787e fixes that reporting error.

All four failures were in script-based-pre. Two fixtures assumed a Unix
compiler location, one could not override the packaged rustfmt via PATH,
and one needs debug cache instrumentation. All four passed together in
the development build after the fixture changes. The 109-case development
rerun at 9bd787e passed 108 cases. Windows denied access when invoking
goto-instrument in build-cache-dirty once. This case passed in isolation
and on the original optimized run. A subsequent local run with four test
workers and the af57dc5 debug bundle passed all 109 cases with no timeouts,
including build-cache-dirty. The cause remains undetermined.

The Preview 3 tag passed local release checks. On December 29, GitHub
paused workflows on the fork due to usage volume. Dispatch returned HTTP
422 despite the repository permissions endpoint reporting enabled.
The fork now uses manual checks on windows-msvc, with a lightweight
preflight by default. A single clean hosted run of the full suite and
its results artifact remain open.

Local follow-up checks passed both workspace Clippy commands, rustfmt,
Python formatting and the license headers of tracked regular files.
Rust tests passed 405 cases with three ignored.

## 2. Release and installation (P0, preview)

Build an optimized ZIP with kani-cov, working rustfmt and version metadata.
Verify playback, coverage, list, autoharness and installation from a clean
machine. Exercise Unicode, spaces and long paths. Preserve the default Rust
toolchain through setup, update and removal.

The inactive tag workflow tests the ZIP on Windows Server 2022. It checks the digest,
revision, native ABI, allocator, counterexample playback, Cargo build script,
coverage, list and autoharness with an isolated PATH. The temporary install
uses spaces and Unicode and a proof path longer than 260 characters.
See [installation and updates](WINDOWS.md) for side-by-side extraction.
A hosted build machine includes MSVC. A separate stock Windows installation
without Build Tools still needs validation. The Preview 3 archive passed
the offline test, including the portable standalone and Cargo probes with
two parallel harness workers and invalid CL and LINK inputs. This machine
has Build Tools installed. Run scripts/test-windows-portable.ps1 on a
stock Windows host to check for other dependencies.

## 3. CBMC and solver parity (P0, Preview 2)

- Build CBMC 6.11.0 from pinned sources with MiniSAT 2.2.1 and CaDiCaL
  3.0.0. Cache the native tools separately. Build Kissat 4.0.1 as an external
  solver with SAFE and QUIET. Preserve default CaDiCaL selection across hosts.
- Fail explicitly on unavailable SAT backends. Test both verdicts and the
  reported solver for each supported SAT solver in the extracted ZIP.
- Disable CaDiCaL congruence closure on MSVC after reproducing an incremental
  gate table crash. The optimization is optional. Keep the math regression
  as a check on repeated SAT calls.
- Prelink twelve floating-point library models in addition to memory models.
  Contracts, native builds and other models may still need MSVC and the SDK.
- Reproduce the width comparison with the command below. The three cases
  include an intentional assigns violation. A timeout is not a proof.

      powershell.exe -NoProfile -File scripts/benchmark-windows-contracts.ps1 -Timeout 120

One local Windows x64 run with CaDiCaL during a parallel build gave these
wall-clock results. Times include Rust compilation and instrumentation.

| Fixture | 12 bits | 16 bits |
| --- | --- | --- |
| check_increment | proved in 3.50 s | proved in 3.04 s |
| check_increment_and_reset | counterexample in 1.88 s | counterexample in 2.37 s |
| verify::check_modify_slice | proved in 16.86 s | timed out after 120 s in CBMC |

Keep the Windows contract default at 12 bits. Increase the width for
object exhaustion. Other proofs retain 16 bits.

## 4. Win32 memory, handles and errors (P0)

Implemented the bounded x64 models described in [WINDOWS.md](WINDOWS.md).
The Windows suite covers raw imports, System, OwnedHandle and last_os_error.
The archive smoke run checks reachability of allocation and duplication
failures. Ten negative controls require specific counterexamples, including
a freed block, a destroyed heap, wrong owner, stale handle and double close.
In-place size changes, numeric handle reuse, access control and cross-process
duplication are not modeled. Stage 5 adds file handles. Stage 6 adds synchronization.

## 5. Filesystem and UTF-16 (P1)

The bounded synchronous file model is in [WINDOWS.md](WINDOWS.md).
The original Slice/pathbuf.rs proof passes at unwind 3. Tests cover
creation, truncation, sharing, EOF, duplicate offsets, pending deletion,
relative and prefixed UTF-16 names and unpaired OsString surrogates.
Three additional counterexamples check writes after close, denied deletion
and file capacity. Directory state and asynchronous I/O remain out of scope.

## 6. Synchronization and TLS (P1, Preview 3)

The single-thread model covers SRW locks, critical sections, TLS, unnamed
events and address waits. See [the limits](WINDOWS.md#synchronization-and-tls).
Windows tests include Rust RwLock and TLS. Five additional negative controls
bring the total to 18. The pthread fixture now checks the diagnostic for an
unsupported import on Windows. Concurrent execution remains unsupported.

## 7. Remaining platform assumptions (P1, Preview 3)

The sysconf and posix_memalign fixtures now exercise native alternatives on
MSVC. Windows runs the original slice_split bounds with Kissat (196 seconds
in a targeted run). The archive test checks a Cargo workspace, a build script
and escaped SARIF source locations under a Unicode path. Git Bash remains
a dependency for shell fixtures. Both backend builds passed with warnings
denied. These targeted checks are separate from a hosted full regression.

## 8. Additional targets (P2, Preview 3)

The private toolchain generated ARM64 COFF and checked Rust ABI layouts.
ARM64 MSVC tools were absent locally. Keep the native package x64-only
until the compiler, models and solver bundle can run on ARM64 hardware.
The experimental LLBC build passed 28 standalone translation cases and one
Cargo case locally. Its suites require successful translation. External
proof engines are outside the scope of this check.

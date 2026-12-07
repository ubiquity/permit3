# Permit3 CI optimization

## Checklist

- [x] Read the repository guidance, all four workflows, and their inputs. Record the baseline.
- [x] Implement and commit change detection, job gating, and runner-minute reductions.
- [x] Validate workflows, exercise the change detector, and run Foundry checks locally.
- [x] Record results, estimated savings, and any owner actions.

## Baseline

The unauthenticated GitHub Actions runs API at `https://api.github.com/repos/ubiquity/permit3/actions/runs?per_page=30` returned HTTP 200 with `total_count: 0` on December 7, 2026. The costs below estimate Linux runner-minutes per cold run from local timings on four vCPUs plus setup time.

| Workflow | Triggers | Job and runner | Verification | Estimated cost |
| --- | --- | --- | --- | ---: |
| Gas (`gas.yml`) | `pull_request`, push to `main` | `tests`, `ubuntu-latest` | Checks the default-profile gas snapshots with `forge snapshot --check`. | 3.3–4.0 min with dependencies available |
| Integration Tests (`integration-tests.yml`) | `pull_request`, push to `main` | `tests`, `ubuntu-latest` | Installs dependencies, checks contract sizes, and invokes the Ethereum-fork integration profile using `FORK_URL`. | 4.4–5.0 min with the observed profile behavior |
| Lint (`lint.yml`) | `pull_request`, push to `main` | `tests`, `ubuntu-latest` | Checks Solidity formatting with `forge fmt --check`. | 0.2–0.6 min |
| Unit Tests (`unit-tests.yml`) | `pull_request`, push to `main` | `tests`, `ubuntu-latest` | Installs dependencies, checks contract sizes, and runs the full default-profile suite including fuzz and invariant tests. | 4.7–5.5 min |

There was no `AGENTS.md`, separate CI documentation, local composite action, or CI-only script in the baseline. `README.md` documents the Foundry commands. All jobs already use standard Linux runners. There are no matrices, schedules, deployment jobs, or release jobs. Feature-branch pushes already rely on the PR trigger.

## Job gating and runner setup

Each workflow keeps its original name and `tests` job. On every PR, including drafts, a cheap `changes` job gates `tests` through a job-level condition. Pushes to `main` always run the full verification jobs. Each workflow cancels superseded runs independently for each PR or push ref. This keeps full coverage on the newest `main` commit if a documentation push cancels an earlier code push.

The change detector uses a full-history checkout and `git diff --name-only --merge-base` with the PR event's base and head SHAs. It treats renames as a deletion and an addition, recognizes submodule pointer changes, and runs everything when Git cannot compare the revisions. Only the detector needs history. The verification jobs use a shallow checkout with credentials disabled. Gas, Integration Tests, and Unit Tests fetch the exact recursive Git submodule revisions through checkout. Foundry stays on nightly, with the setup action pinned to a commit. The shared setup caches the Solidity compiler downloads using the runner platform and Foundry configuration and lockfile hashes. Fork responses and test results are fetched or generated within each job.

Unit Tests saves build artifacts and Forge's Solidity file cache after `forge build --sizes` succeeds, before the tests run. The three compilation jobs can restore artifacts only for the same Foundry binary, platform, and Git tree, which identifies sources, configuration, lockfiles and dependency revisions. GitHub scopes PR-created entries to that PR's merge ref. Only pushes to `main` populate the separate compiler download cache. Build caches contain only compiler artifacts and metadata. Every verification command runs on a cache hit. A cross-revision probe found that Forge could leave an artifact for deleted source on disk, so the final configuration requires an exact cache key and has no fallback restore keys.

Both size checks compile the full project. Forge's path selector limits test contracts without determining which tests exercise a changed dependency and still needs a discovery compile. Shared contracts, helpers, and test inheritance span the suites, so this change applies no additional test selector.

| Changed paths on a PR | Gas `tests` | Integration Tests `tests` | Lint `tests` | Unit Tests `tests` |
| --- | --- | --- | --- | --- |
| `README.md` only | Skip | Skip | Skip | Skip |
| `src/Permit3.sol` only | Run | Run | Run | Run |
| `.github/workflows/lint.yml` only | Run | Run | Run | Run |
| `.gas-snapshot` only | Run | Skip | Skip | Skip |
| `.forge-snapshots/batchTransferFrom.snap` only | Run | Run | Skip | Run |

The four `changes` jobs run in every example. Each uses `ubuntu-latest` with an estimated 5–15 seconds of runner time and a 3-minute timeout. The verification job ceilings are 4 minutes for Lint, 15 minutes each for Gas and Unit Tests, and 20 minutes for Integration Tests to allow for fork RPC calls. The detector also treats `LICENSE`, audit PDFs under `audits/`, and this report as documentation. Any path outside the listed exceptions triggers every check, including dependency, toolchain, shared configuration, and CI action changes.

## Validation

- Ran `actionlint .github/workflows/*.yml` with the official v1.7.12 release. It exited 0 with no diagnostics. PyYAML parsed all four workflows and both composite actions. The workflow comparison confirmed that their names, `tests` job IDs, triggers, verification commands, and verification environments match the baseline. ShellCheck passed for `detect.sh`.
- Ran the actual detector against 18 local Git fixtures. These covered every example in the table, a base branch that had advanced, a missing commit, a rename into documentation, a deletion, a submodule pointer change, and a filename containing a newline. All expected outputs matched. The PR job conditions leave all four `changes` jobs eligible even when all four `tests` jobs skip. A push to `main` runs all four `tests` jobs.
- A shallow checkout plus `git submodule update --init --recursive --depth=1` resolved all eight pinned top-level and nested revisions. The cache key command produced a key for the actual runner platform, Forge binary and Git tree. The restored build archive was about 456 KiB.
- `forge build --sizes` passed with Foundry nightly `5e88010` and Solidity 0.8.17. It took 249 seconds cold and under a second with the same-tree artifacts restored. Both runs reported Permit3 at 12,203 bytes of runtime code.
- `forge test` and `forge snapshot --check` each ran 131 tests on the baseline sources. Each had 130 passes and one failure in `DeployPermit2Test.testDeployPermit2()`. The gas job took 190 seconds cold and 24 seconds with a matching build cache, and reproduced the same test failure. The test failure prevented the snapshot comparison from completing. `forge fmt --check` reported differences in 14 existing Solidity files.
- `FOUNDRY_PROFILE=integration forge test` exited 0 with `No tests found in project!` under the existing profile. A local discovery probe with explicit path filters listed 11 integration test files. The nightly also warned that the existing `fuzz_runs` key is unknown. These findings predate the workflow changes. The local checks used no repository credentials. Hosted check reporting and cache hit rates were not measured.

## Estimated savings and owner actions

A full cold verification pass costs an estimated 13–15 Linux runner-minutes. A documentation-only PR should save about **12–14 runner-minutes** after the four detectors. An uncached code PR still runs every check and adds about **0.3–1 minute** for detection. A code PR with one full same-tree rerun that hits the cache in all three compilation jobs should save about **9–10 minutes across the two runs**. Two 249-second builds and roughly 166 seconds of gas-job compilation are reusable in that scenario. The estimate allows for the additional detectors and cache transfers. Cancellation can save more when a newer run supersedes a compiling run, and that benefit is excluded from the estimate.

Public PR history showed nine code PRs opened in the previous six months, or roughly 1.5 per month. An illustrative estimate with one cache-assisted full rerun for every two code PRs is **4–5 minutes per PR on average, or about 6–7 minutes per month**. With only cold first runs and the same mix of code PRs, expect roughly 0.5–1.5 extra runner-minutes per month. Public Actions history supplied no retry or cancellation rate.

No owner action is required for branch protection, secrets, or Actions settings. All four existing workflow and check names are retained.

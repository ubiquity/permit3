# Permit3 CI optimization

## Checklist

- [x] Read the repository guidance, all four workflows, and their inputs. Record the baseline.
- [x] Implement and commit change detection, job gating, and runner-minute reductions.
- [ ] Validate workflows, exercise the change detector, and run Foundry checks locally.
- [ ] Record results, estimated savings, and any owner actions.

## Baseline

The unauthenticated GitHub Actions runs API returned HTTP 200 with `total_count: 0` on December 7, 2026. The costs below are provisional estimates in Linux runner-minutes for one run. They include setup and cold compilation where applicable.

| Workflow | Triggers | Job and runner | Verification | Estimated cost |
| --- | --- | --- | --- | ---: |
| Gas (`gas.yml`) | `pull_request`, push to `main` | `tests`, `ubuntu-latest` | Checks the default-profile gas snapshots with `forge snapshot --check`. | 2–4 min |
| Integration Tests (`integration-tests.yml`) | `pull_request`, push to `main` | `tests`, `ubuntu-latest` | Installs dependencies, checks contract sizes, and runs the integration profile against an Ethereum fork using `FORK_URL`. | 2–5 min |
| Lint (`lint.yml`) | `pull_request`, push to `main` | `tests`, `ubuntu-latest` | Checks Solidity formatting with `forge fmt --check`. | 0.3–0.7 min |
| Unit Tests (`unit-tests.yml`) | `pull_request`, push to `main` | `tests`, `ubuntu-latest` | Installs dependencies, checks contract sizes, and runs the full default-profile suite including fuzz and invariant tests. | 2–4 min |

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

The four `changes` jobs run in every example. The detector also treats `LICENSE`, audit PDFs under `audits/`, and this report as documentation. Any path outside the listed exceptions triggers every check, including dependency, toolchain, shared configuration, and CI action changes.

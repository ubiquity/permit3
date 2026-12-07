# Permit3 CI optimization

## Checklist

- [x] Read the repository guidance, all four workflows, and their inputs. Record the baseline.
- [ ] Implement and commit change detection, job gating, and runner-minute reductions.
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

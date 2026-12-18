# CI job graph

```mermaid
flowchart TD
    PR([Pull request / push])

    subgraph "Always skipped on chore/release-* branches"
        changes["changes\n(ubuntu)\ndetect file groups"]
    end

    subgraph "Skipped when no nix files changed"
        eval-hosts["eval-hosts\n(ubuntu)\nflake check --no-build --all-systems\nevaluate both hosts"]
        check-flake["check-flake matrix\n(macos-26 × 2)\nbuild serenity | build concinnity\nsame-repo PR or push to main:\nsign + push closure to S3 cache"]
    end

    label(["label ci:build added"]) -->|ci-build-label.yml\nreruns CI| PR

    subgraph "Only on chore/release-* branches"
        validate-release["validate-release\n(ubuntu)\ncheck tag + changelog"]
    end

    ci-passed["ci-passed\n(ubuntu)\nfan-in aggregator\n★ required status check"]

    PR --> changes
    PR --> validate-release
    changes -->|nix == true| eval-hosts
    changes -->|nix == true and macos == true| check-flake
    changes -->|nix == false| ci-passed
    eval-hosts --> ci-passed
    check-flake --> ci-passed
    validate-release --> ci-passed
```

**When the macOS build runs (roadmap #88).** GitHub has too few macOS arm64 runners: jobs often wait 5–10 min, and GitHub cancels a job that gets no runner in about 15 min. So `check-flake` runs only on pushes to `main`, on PRs that change `flake.nix` or `flake.lock`, and on PRs with the label `ci:build`. Every run with Nix changes gets `eval-hosts` on Linux instead (about a minute): it catches evaluation errors, not build errors. Adding `ci:build` to a PR reruns its latest CI run (`.github/workflows/ci-build-label.yml`); the `changes` job reads the labels live, so the rerun builds on macOS.

`ci-passed` is the single required branch-protection status check. Skipped jobs count as passing, so a docs-only PR is never blocked waiting for `check-flake` to run.

The cache push runs in the same `check-flake` leg as the build, so each closure is built once. A failed cache step does not fail the leg (`continue-on-error`). Dependabot PRs get no repository secrets or OIDC role, so they only build and never push. A new push to a PR cancels the PR's running CI (`concurrency`); runs on `main` are not cancelled. Dependabot (`.github/dependabot.yml`) opens one grouped PR per week for action updates.

See [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) for the full workflow definition.

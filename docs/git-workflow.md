# Git workflow

## Branches

`main` is always deployable. Nobody commits directly to `main`.

| Member | Working branch |
|--------|----------------|
| Member 1 (lead / DevOps) | `member1/infra-devops` |
| Member 2 (backend / IDPS) | `member2/backend-idps` |
| Member 3 (crypto / testing) | `member3/crypto-testing` |

Short-lived topic branches (e.g. `feat/detection-r1`) are fine; branch off your
member branch or `main`, and open a PR back.

## Daily habit

Pull `main` into your branch every day to avoid painful merges:

```bash
git switch member2/backend-idps     # your branch
git pull origin main                # bring in the latest main
```

## Pull requests

1. Push your branch and open a PR into `main`.
2. Fill in the [PR template](../.github/pull_request_template.md): what changed,
   validation (commands run + results), and security/deployment impact.
3. CI (GitHub Actions) must be green: `check`, migration-drift check, `pytest`.
4. Request review from the relevant module owner; **1 approval** before merge.
5. Merge with **squash**, then delete the branch.

See also [.github/CONTRIBUTING.md](../.github/CONTRIBUTING.md).

## Commit messages — Conventional Commits

Format: `type(scope): short imperative summary`. Common types: `feat`, `fix`,
`chore`, `docs`, `test`, `ci`, `refactor`. Examples:

```
feat(detection): implement R1 failed-login brute-force rule
fix(core): validate X-Real-IP before trusting it
docs: document the deployment rollback procedure
```

## Never commit secrets

- No `SECRET_KEY`, passwords, API keys, `.env` files, or private keys (`*.pem`,
  `*.key`). These are gitignored — keep it that way.
- Secrets live in the environment: a local `.env` (ignored) or, in production,
  systemd's `EnvironmentFile`. Use AWS instance roles instead of stored keys.
- If a secret is ever committed, rotate it immediately and tell the team.

## Branch protection on `main`

The intent is to require a PR, 1 approval, and passing CI before merging to
`main`. Whether this is enforced by GitHub rules depends on the repository plan
(private repos on the free plan may not allow server-side protection). If it
cannot be enforced in GitHub settings, **it is enforced by team convention** and
everyone follows the PR rules above regardless.

<!-- PROTECTION-STATUS -->

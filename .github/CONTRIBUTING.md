# Contributing

## Branches and commits

- Keep `main` releasable. Create short-lived branches from the latest `main`:
  `feature/<topic>`, `fix/<topic>`, or `docs/<topic>`.
- Use focused commits with descriptive imperative messages. Do not include
  secrets, generated environments, or unrelated formatting changes.
- Keep your branch current with `main` using your team's agreed merge/rebase
  method. Do not force-push shared branches.

## Pull requests

1. Open a pull request into `main`; do not push directly to `main`.
2. Explain the problem and change, list tests/checks, and note deployment or
   security impact.
3. Request review from the affected module owner and at least one teammate.
4. Resolve review threads and ensure tests pass before merge.
5. Keep application interfaces and deployment assumptions explicit; mark
   undecided details as pending rather than silently inventing them.

## Checks

Run the narrowest applicable checks before requesting review. For shell script
changes, run `bash -n` on each changed script. For Django changes, the backend
owner should document and run the project's test and deployment-check commands.
Do not run infrastructure scripts against AWS without explicit team approval.

## Security

Never commit credentials, `.env` files with real values, private keys, or
production data. If a secret is exposed, notify the team and revoke/rotate it
immediately; removing it from Git history is not sufficient.

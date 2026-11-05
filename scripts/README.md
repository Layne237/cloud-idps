# Repository scripts

This directory is reserved for repository-level helper scripts. No helper
scripts are currently required here; Ubuntu host preparation and application
deployment templates live in [infrastructure/deployment](../infrastructure/deployment/README.md).

Do not place AWS credentials, private keys, or production secrets in this
directory. Any future script should document its working directory,
prerequisites, side effects, and validation command, and must not provision
chargeable AWS resources without an explicit approval step.

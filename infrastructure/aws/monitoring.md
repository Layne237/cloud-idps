# CloudWatch monitoring and CloudTrail auditing

Monitoring and auditing should be enabled deliberately and costed before
deployment. CloudWatch and CloudTrail are complementary: CloudWatch monitors
host/application health; CloudTrail records AWS API activity.

## CloudWatch

1. Enable EC2 detailed monitoring only if its one-minute metrics justify the
   additional cost; basic monitoring is usually adequate for a small demo.
2. Install the CloudWatch Agent on EC2 using the current AWS-supported Ubuntu
   instructions/package for the chosen architecture. Configure only needed
   host metrics (for example memory and disk) and approved application/system
   logs. The agent is not installed by repository scripts.
3. Use the instance profile described in [iam.md](iam.md), scoped to the log
   groups and metric namespace. Do not put an AWS key in the agent config.
4. Choose log group retention explicitly; avoid indefinite retention by
   default. Restrict log-group access and avoid logging credentials, keys,
   tokens, cookies, or sensitive payloads.
5. Create basic alarms for instance status checks, sustained CPU/disk/memory
   pressure where those metrics are available, and application health. Send
   alarm notifications to an approved SNS destination. Test alarms and account
   for SNS, log ingestion/retention, custom metrics, and detailed monitoring
   costs.

Read-only CLI checks after approved setup:

```bash
aws cloudwatch describe-alarms --profile cloud-idps --region REPLACE_WITH_REGION
aws logs describe-log-groups --profile cloud-idps --region REPLACE_WITH_REGION
```

## CloudTrail

- Ensure a multi-region trail is enabled for the account (or organization,
  when governed centrally), with log-file validation and an S3 bucket protected
  by a restrictive bucket policy and encryption.
- Use a separate security/audit owner for trail administration and log access.
  Avoid making the application instance role able to alter or delete audit
  logs.
- Management events are the baseline. Enable data events only for resources
  and use cases that need them; event volume can increase charges.
- Set S3 lifecycle/retention and access controls according to the team's
  retention requirements. Review CloudTrail delivery status and alert on
  logging configuration changes.

Read-only CLI check:

```bash
aws cloudtrail describe-trails \
  --include-shadow-trails \
  --profile cloud-idps \
  --region REPLACE_WITH_REGION
```

Trail creation, S3 storage, data events, CloudWatch integrations, and retention
changes are account-level changes that may incur charges. Have the account
administrator approve and implement them; this repository does not enable
CloudTrail. Protect log content as security-sensitive and do not copy it into
GitHub issues.

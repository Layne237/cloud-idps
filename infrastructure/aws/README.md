# AWS infrastructure

This directory documents a proposed, minimal AWS deployment. It does not
provision resources. Confirm the AWS account, region, budget, application
requirements, and team access before following provisioning steps.

## Suggested MVP

- One Ubuntu Server 24.04 LTS EC2 instance in a VPC public subnet for the
  internet-facing Nginx endpoint.
- An EC2 security group allowing only HTTPS (and optionally HTTP for redirect)
  from the internet; SSH only from an approved administrator CIDR, or use
  Systems Manager Session Manager instead.
- Gunicorn bound to loopback. Do not expose its port in the security group.
- An instance profile for Systems Manager and narrowly scoped monitoring
  access. Do not store AWS access keys on the host.
- Keep any database private. Its engine, location, and access rules are pending
  confirmation with the backend owner.

This single-instance design is not highly available. Add private subnets,
load balancing, managed databases, or autoscaling only if requirements justify
the cost and operational complexity.

## Guides

- [EC2 and VPC setup](ec2-setup.md)
- [Security groups](security-groups.md)
- [IAM instance roles](iam.md)
- [CloudWatch and CloudTrail](monitoring.md)

## AWS CLI profile

Prefer IAM Identity Center (SSO) for human administration:

```bash
aws configure sso --profile cloud-idps
aws sso login --profile cloud-idps
aws sts get-caller-identity --profile cloud-idps
```

Run these commands in the **Codespace terminal** only after your organization
has provided an approved SSO start URL, SSO region, and permission set. Select
the project AWS region separately; the SSO region and resource region may
differ.

```bash
export AWS_PROFILE=cloud-idps
export AWS_REGION=REPLACE_WITH_APPROVED_REGION
aws configure set region "$AWS_REGION" --profile "$AWS_PROFILE"
aws configure get region --profile "$AWS_PROFILE"
```

Do not paste credentials into chat or commit AWS config files. If SSO is not
available, ask the account administrator for the approved short-term
credential approach; do not create long-lived access keys as a workaround.

## Costs and cleanup

EC2 runtime, EBS, public IPv4 addresses, data transfer, CloudWatch logs/metrics,
CloudTrail storage/data events, and NAT gateways can incur charges. Create an
AWS Budget alert before provisioning; alerts are not hard spending limits.
Delete test resources only after confirming ownership and retention needs.

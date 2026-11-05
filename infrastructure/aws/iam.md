# IAM roles and permissions

Use IAM Identity Center/SSO for humans and an EC2 instance profile for the
application host. Never put access keys in source code, `.env`, EC2 user-data,
the deployment script, or a home-directory credentials file on the server.

## Human access

- Assign team members individual SSO identities and the smallest permission set
  needed for their work.
- Separate read-only inspection from resource provisioning. Require an
  authorized reviewer before granting provisioning permissions.
- Use MFA and short-lived sessions. Do not share identities or tokens.
- In the Codespace, use an approved named SSO profile; do not run
  `aws configure` with long-lived IAM user keys as the default workflow.

## EC2 instance profile

Create an IAM role trusted by `ec2.amazonaws.com`, then associate it with the
instance as an instance profile. Scope its permissions to what the host must
do:

- Systems Manager: use the AWS-managed `AmazonSSMManagedInstanceCore` policy
  only if Session Manager/managed-instance capabilities are required.
- CloudWatch Agent: prefer a customer-managed policy restricted to the exact
  log groups and metric namespace required. The AWS-managed
  `CloudWatchAgentServerPolicy` is a convenient starting point but broader than
  a resource-scoped policy; review it against current AWS documentation.
- Application AWS API access: grant only the specific actions and resource
  ARNs required by an agreed feature. If the application does not call AWS APIs,
  do not add application permissions.

Do not attach administrator or broad `PowerUser` permissions to the EC2 role.
Avoid wildcard actions/resources where AWS supports resource-level scoping.
Review trust policy, permission policy, and role usage before deployment.

## Verification

After an approved role is attached, verify the instance profile in EC2 and
confirm SSM/CloudWatch connectivity without retrieving or displaying
credentials. From the host, `aws sts get-caller-identity` can confirm the
effective identity only if the AWS CLI is installed; never print credential
environment variables or query instance metadata for secret values.

Permissions and managed policy contents change over time. Check current AWS
IAM and Systems Manager documentation in the target account/region before
approving the role.

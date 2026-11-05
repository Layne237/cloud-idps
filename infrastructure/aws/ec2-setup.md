# EC2 and network setup

These are operator instructions, not a provisioning script. Running the
console/CLI provisioning actions can create chargeable resources. Obtain
explicit project approval, set a budget alert, and check current regional
pricing before proceeding. No AWS resources have been created by this
repository work.

## 1. Confirm account and region

In the Codespace, use the approved SSO profile and verify the identity before
any write operation:

```bash
aws sso login --profile cloud-idps
aws sts get-caller-identity --profile cloud-idps
aws ec2 describe-regions --profile cloud-idps --region REPLACE_WITH_REGION
```

Choose a region near intended users and teammates, subject to account policy,
service availability, and cost. Set `AWS_PROFILE` and `AWS_REGION` in the
terminal session, or pass `--profile` and `--region` to each command. Never
assume the default CLI region is correct.

## 2. Create or select networking

For a student MVP, use the default VPC only if the account administrator
confirms it is suitable and its existing routes/security groups are understood.
Otherwise create a dedicated VPC using the VPC console:

1. Select the approved region and create one VPC (for example a private
   RFC1918 range such as `10.20.0.0/16`; check for overlap first).
2. Create a public subnet in one Availability Zone (for example
   `10.20.1.0/24`). Enable auto-assignment of public IPv4 only if the instance
   must be directly reachable and the team accepts the address cost.
3. Attach an Internet Gateway to the VPC; create a route table with a default
   route to that gateway and associate it with the public subnet.
4. Do not add a database to the public subnet. If an external private database
   is selected, create private subnets and restrict database ingress to the
   application security group. RDS/NAT and multi-AZ choices may add significant
   cost.
5. Enable VPC Flow Logs only if required; log delivery and retention can incur
   charges.

One public application subnet and one instance are not highly available. A NAT
Gateway is not required for a directly reachable public EC2 host and typically
adds hourly and data-processing charges. Private-subnet designs require an
intentional egress plan (for example VPC endpoints or NAT).

## 3. Prepare administration access

Prefer Systems Manager Session Manager. Attach an instance profile with the
required SSM permissions and ensure the instance can reach Systems Manager
endpoints over HTTPS (through public egress, NAT, or VPC endpoints).

If SSH is necessary:

- Create/select an EC2 key pair in the region. Download the private key once
  and store it outside the repository in a protected local location.
- Restrict the security-group SSH source to the current approved administrator
  public address as a single `/32`; update it when that address changes.
- Disable password authentication and root SSH login; use the Ubuntu
  `ubuntu` account and the key. Do not permit `0.0.0.0/0` or `::/0` on TCP 22.

## 4. Launch Ubuntu 24.04 LTS

In the EC2 console, select the current Canonical **Ubuntu Server 24.04 LTS**
image for the instance architecture you intend to use. Confirm the image owner
is Canonical. Select an instance size based on measured needs; a small burstable
instance may suit a demo, but check memory and CPU needs with the backend team.

Configure:

- The dedicated VPC and public subnet described above.
- Auto-assigned or Elastic IP only if required; public IPv4 and Elastic IP
  allocations may be billable.
- The reviewed security group from [security-groups.md](security-groups.md).
- An instance profile from [iam.md](iam.md); never embed credentials in
  user-data.
- Encrypted EBS volume, deletion-on-termination according to the data-retention
  decision, and a size appropriate to application/logging needs.
- No extra inbound ports. Keep the key pair out of Git.

The EC2 console and CLI launch actions create chargeable resources. Do not run
`run-instances` or select **Launch instance** until the team lead explicitly
approves the account, region, instance size, storage, and budget.

## 5. Verify after approved launch

From the Codespace, replace placeholders with approved identifiers:

```bash
aws ec2 describe-instances \
  --instance-ids REPLACE_WITH_INSTANCE_ID \
  --query 'Reservations[].Instances[].{State:State.Name,Image:ImageId,Subnet:SubnetId,PublicIp:PublicIpAddress,Profile:IamInstanceProfile.Arn}' \
  --output table \
  --profile cloud-idps \
  --region REPLACE_WITH_REGION
```

Verify the SSM managed-node status in Systems Manager. For SSH, use the
restricted key and address only:

```bash
ssh -i /secure/path/REPLACE_WITH_KEY.pem ubuntu@REPLACE_WITH_PUBLIC_DNS_OR_IP
```

Never put the real private-key path/value, IP, account identifiers, or
credentials in a public issue or commit. Apply host preparation only after
reviewing [the deployment guide](../deployment/README.md).

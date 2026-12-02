# AWS SOC 2 Compliance Lab

A single AWS account whose security baseline is defined in Terraform and continuously checked
against SOC 2 Trust Services Criteria with AWS Config, Prowler and Vanta.

## Account types

Defaults target an AWS "new experience" Free plan project account (Sign up for AWS, new). That
account type pins you to one Region (us-east-2 for US addresses), blocks IAM identity providers,
and does not offer GuardDuty, Security Hub, IAM Access Analyzer or multi-region features.

| Flag (envs/lab/variables.tf) | Free plan project default | Classic account (Sign up for AWS, advanced) |
| --- | --- | --- |
| `enable_guardduty` | false | true |
| `enable_securityhub` | false | true |
| `enable_access_analyzer` | false | true |
| `multi_region_trail` | false | true |
| `check_root_mfa` | false | true |
| `enable_github_oidc` (bootstrap) | false | true |

## What it deploys

| Module | Resources | SOC 2 |
| --- | --- | --- |
| `modules/logging` | KMS CMK (rotation on), encrypted and versioned log bucket, CloudTrail with log file validation (multi-region optional), CloudWatch Logs, S3 data events | CC6.1, CC7.2 |
| `modules/detection` | AWS Config recorder and 19 managed rules (23 with all flags on), optional GuardDuty and Security Hub CSPM, EventBridge alert routing, metric alarms, SNS | CC4.1, CC7.1 to CC7.3 |
| `modules/governance` | Password policy, account S3 public access block, EBS default encryption, optional IAM Access Analyzer, read-only auditor role, cost budget | CC6.1 to CC6.3 |
| `modules/network` | 2-AZ VPC, public and private subnets, VPC Flow Logs, locked default SG, no NAT | CC6.6, CC7.2 |
| `modules/workload` | Confidential data bucket, AWS Backup daily plan, optional SSM-only EC2 host | CC6.1, A1.2, C1.1 |
| `modules/vanta-access` | External-ID cross-account read-only role for Vanta | CC9.2 |
| `bootstrap/` | Remote state bucket with native S3 locking, optional GitHub OIDC with plan and apply roles | CC8.1 |

Full mapping: [docs/control-matrix.md](docs/control-matrix.md)

## Pipeline

Every pull request runs `terraform fmt`, `validate` and Checkov, and `main` is protected so nothing
merges without them passing. In a Free plan project account the merged change is applied from a
laptop with `aws login` (short-lived credentials). With `AWS_OIDC_ENABLED = true` (classic accounts),
GitHub also runs `plan` with a read-only OIDC role and `apply` after approval of the `lab` environment.
No AWS access keys are stored anywhere.

## Quick start

```bash
# 1. Bootstrap (local state, run once)
cd bootstrap
terraform init
aws login --profile soc2lab && export AWS_PROFILE=soc2lab
terraform apply -var="github_repo=<you>/aws-soc2-compliance-lab"

# 2. Main environment
cd ../envs/lab
cp backend.hcl.example backend.hcl          # put the state bucket name in it
cp terraform.tfvars.example terraform.tfvars
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
```

Confirm the SNS subscription email after the first apply.

## Evidence

```bash
pip install prowler
prowler aws --compliance soc2_aws --output-formats html csv --output-directory docs/evidence/prowler
```

## Cost

Estimated $4 to $8 a month in Free plan mode with `enable_ec2_workload = false`, mostly AWS Config,
plus $1 a month for the KMS key. On the Free plan this draws down the $100 credit, with no card charges. Budget alerts fire at 50, 80
and 100 percent of `monthly_budget_usd`.

## Teardown

```bash
cd envs/lab
terraform apply -var="teardown_mode=true"
terraform destroy
cd ../../bootstrap
terraform apply -var="github_repo=<you>/aws-soc2-compliance-lab" -var="allow_state_bucket_destroy=true"
terraform destroy -var="github_repo=<you>/aws-soc2-compliance-lab"
```

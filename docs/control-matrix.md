# SOC 2 Control Matrix

Maps each Terraform-managed control to the 2017 Trust Services Criteria (revised points of focus, 2022).
"Evidence" lists where an auditor would look. Prowler maps its own checks to the same criteria with
`prowler aws --compliance soc2_aws`.

| TSC | Control objective | Implementation (Terraform) | Automated check | Evidence |
| --- | --- | --- | --- | --- |
| CC6.1 | Logical access is restricted and authenticated | `governance`: password policy (14 chars, 90 days, 24 reuse), MFA-only auditor role. Root MFA set manually in Phase 1 | Config `iam-password-policy`, `iam-user-console-mfa`, `iam-root-access-key` (`root-account-mfa` in classic accounts) | Config compliance export, IAM credential report |
| CC6.1 | Data encrypted at rest | `logging`: KMS CMK with rotation (Config `kms-key-rotation`). S3 SSE-KMS on log and data buckets. EBS default encryption. Encrypted log groups | Config `s3-sse-enabled`, `ebs-encryption-by-default`, `encrypted-volumes`, `cloudwatch-log-group-encrypted`, `cloudtrail-encryption` | KMS key rotation status, Config results |
| CC6.2 | Access is provisioned and reviewed | Roles defined in code. Every change goes through PR review | Config `access-keys-rotated`. IAM Access Analyzer (classic accounts) | Git history, PR approvals, Access Analyzer findings |
| CC6.3 | Least privilege | Plan role is ReadOnly. Apply role gated by environment approval. Vendor role is SecurityAudit only | Access Analyzer, Prowler IAM checks | Role policies in repo, Prowler report |
| CC6.6 | Boundary protection | `network`: segmented VPC, no NAT, default SG stripped. S3 account-level public access block. App host has no inbound rules, IMDSv2 required | Config `vpc-default-sg-closed`, `restricted-ssh`, `s3-public-read-prohibited`, `s3-public-write-prohibited`, `ec2-imdsv2` | Security group exports, Config results |
| CC6.7 | Data encrypted in transit | Bucket policies deny `aws:SecureTransport = false` | Prowler `s3_bucket_secure_transport_policy` | Bucket policy JSON |
| CC7.1 | Configuration monitoring and vulnerability detection | `detection`: AWS Config recorder (all resources), 19 managed rules. Security Hub CSPM with FSBP and CIS 3.0 in classic accounts | Prowler SOC 2 pass rate (Security Hub score in classic accounts) | Prowler report, Config dashboard |
| CC7.2 | Anomalies and security events are monitored | CloudTrail with log file validation (multi-region in classic accounts), CloudWatch integration, S3 data events. VPC Flow Logs. GuardDuty in classic accounts | Config `cloudtrail-enabled`, `multi-region-cloudtrail`, `cloudtrail-log-file-validation`, `vpc-flow-logs-enabled`, `guardduty-enabled` | CloudTrail digest validation output, GuardDuty findings |
| CC7.3 | Security events are evaluated and escalated | EventBridge routes Config NON_COMPLIANT (plus GuardDuty 7+ and Security Hub CRITICAL/HIGH in classic accounts) to SNS email. Metric alarms on root use, unauthorized calls, console login without MFA | Alarm state history | SNS email screenshots, alarm history |
| CC8.1 | Changes are authorized, tested and approved | GitHub Actions: fmt, validate, Checkov on every PR, protected main. Apply from a laptop with short-lived `aws login` credentials (OIDC plan and gated apply in classic accounts) | Checkov (CI) | PR records, workflow run logs, Checkov JUnit artifact, plan artifacts |
| CC9.2 | Vendor access is controlled | `vanta-access`: external-ID protected, read-only, revocable by one variable | Access Analyzer external access finding | Role trust policy |
| A1.2 | Backup and recovery | `workload`: AWS Backup daily plan, 35-day retention, versioned buckets | Config `s3-versioning-enabled` | Backup job history, restore test record |
| C1.1 | Confidential data is identified and protected | `DataClassification = confidential` tag, KMS, CloudTrail data events on the data bucket | Prowler S3 checks | Tag inventory, CloudTrail data events |

## Controls outside Terraform (document these in the repo as policies)

| TSC | What to write | File |
| --- | --- | --- |
| CC1.1 to CC1.5 | Code of conduct, roles and responsibilities (you play every role) | `docs/policies/governance.md` |
| CC2.2, CC2.3 | Information security policy, incident communication plan | `docs/policies/infosec-policy.md` |
| CC3.1 to CC3.4 | Risk register with likelihood, impact and treatment for at least 8 risks | `docs/risk-register.md` |
| CC7.4, CC7.5 | Incident response runbook, tested with one GuardDuty sample finding | `docs/runbooks/incident-response.md` |
| CC9.1 | Business continuity notes and a restore test record | `docs/runbooks/restore-test.md` |

## Accepted risks

Every `#checkov:skip` in the code carries its justification. Run
`grep -rn "checkov:skip" modules bootstrap` to list them for the risk register.

## Account-type limits (Free plan project account)

GuardDuty, Security Hub CSPM, IAM Access Analyzer, multi-region trails and IAM identity providers
are unavailable in AWS "new experience" project accounts. Record each as a risk-register entry with
the compensating control: Prowler for posture checks, Config rules plus metric alarms for detection,
protected branches plus short-lived `aws login` credentials for change management.

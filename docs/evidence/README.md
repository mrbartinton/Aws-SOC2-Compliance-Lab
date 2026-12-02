# Evidence folder

Store dated evidence here (redact account IDs and emails before committing).
Name files `YYYY-MM-DD_<source>_<what>.<ext>`.

| Folder | What goes in it |
| --- | --- |
| `prowler/` | `prowler aws --compliance soc2_aws` HTML and CSV output, one run per week |
| `securityhub/` | Security score screenshots, before and after remediation |
| `config/` | Conformance export: `aws configservice describe-compliance-by-config-rule` JSON |
| `vanta/` | SOC 2 framework dashboard, failing test, remediated test |
| `drills/` | Drift drill write-ups: what broke, which tool alerted, time to detect, fix PR link |
| `ci/` | Checkov JUnit results and plan artifacts from GitHub Actions |

# Read-only cross-account role for Vanta (or any GRC scanner that uses the same pattern).
# Copy the account ID, external ID and extra policy JSON from Vanta's
# "Connect AWS > Terraform" screen into terraform.tfvars. Never hardcode them here.
# SOC 2: CC9.2 (vendor access is scoped, reviewable and revocable)

data "aws_partition" "current" {}

data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${var.vanta_aws_account_id}:root"]
    }
    condition {
      test     = "StringEquals"
      variable = "sts:ExternalId"
      values   = [var.external_id]
    }
  }
}

resource "aws_iam_role" "vanta" {
  name                 = var.role_name
  description          = "Vanta read-only auditor (third-party GRC platform)"
  assume_role_policy   = data.aws_iam_policy_document.trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "security_audit" {
  role       = aws_iam_role.vanta.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/SecurityAudit"
}

resource "aws_iam_role_policy" "additional" {
  count  = var.additional_policy_json == "" ? 0 : 1
  name   = "vanta-additional-permissions"
  role   = aws_iam_role.vanta.id
  policy = var.additional_policy_json
}

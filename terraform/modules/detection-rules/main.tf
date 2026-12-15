data "aws_caller_identity" "current" {}

locals {
  rule_files = fileset(var.rules_dir, "*.xml")
  rules_hash = sha256(join("", [for f in sort(local.rule_files) : "${f}:${filesha256("${var.rules_dir}/${f}")}"]))
}

resource "aws_s3_bucket" "rules" {
  bucket        = "wazuh-siem-rules-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

resource "aws_s3_object" "rules" {
  for_each    = local.rule_files
  bucket      = aws_s3_bucket.rules.id
  key         = "rules/${each.value}"
  source      = "${var.rules_dir}/${each.value}"
  source_hash = filemd5("${var.rules_dir}/${each.value}")
}

resource "aws_iam_role_policy" "rules" {
  name = "wazuh-detection-rules"
  role = var.server_role
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "ReadDetectionRules", Effect = "Allow", Action = ["s3:GetObject", "s3:ListBucket"], Resource = [aws_s3_bucket.rules.arn, "${aws_s3_bucket.rules.arn}/*"] },
    ]
  })
}

resource "aws_ssm_association" "rules" {
  name             = "AWS-RunShellScript"
  association_name = "wazuh-detection-rules"

  targets {
    key    = "tag:Name"
    values = [var.server_name]
  }

  parameters = {
    executionTimeout = "3600"
    commands = templatefile("${path.module}/templates/sync-rules.sh.tftpl", {
      bucket     = aws_s3_bucket.rules.id
      region     = var.region
      rules_hash = local.rules_hash
      script     = file("${path.module}/files/sync-rules.py")
    })
  }

  depends_on = [aws_s3_object.rules, aws_iam_role_policy.rules]
}

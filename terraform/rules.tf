locals {
  rules_dir  = "${path.module}/../wazuh/rules"
  rule_files = fileset(local.rules_dir, "*.xml")
  # Any added, changed or removed rule file changes this hash, which re-runs the association
  rules_hash = sha256(join("", [for f in sort(local.rule_files) : "${f}:${filesha256("${local.rules_dir}/${f}")}"]))
}

resource "aws_s3_bucket" "rules" {
  bucket        = "wazuh-siem-rules-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

resource "aws_s3_object" "rules" {
  for_each    = local.rule_files
  bucket      = aws_s3_bucket.rules.id
  key         = "rules/${each.value}"
  source      = "${local.rules_dir}/${each.value}"
  source_hash = filemd5("${local.rules_dir}/${each.value}")
}

# Targets the tag, not the instance ID: it also covers a rebuilt server once it comes online
resource "aws_ssm_association" "rules" {
  name             = "AWS-RunShellScript"
  association_name = "wazuh-detection-rules"

  targets {
    key    = "tag:Name"
    values = [aws_instance.wazuh.tags["Name"]]
  }

  parameters = {
    executionTimeout = "3600"
    commands = templatefile("${path.module}/templates/sync-rules.sh.tftpl", {
      bucket     = aws_s3_bucket.rules.id
      region     = var.region
      rules_hash = local.rules_hash
      script     = file("${path.module}/../wazuh/scripts/sync-rules.py")
    })
  }

  depends_on = [aws_s3_object.rules]
}

data "aws_caller_identity" "current" {}

data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

locals {
  accounts = merge({ management = data.aws_caller_identity.current.account_id }, var.accounts)
}

resource "aws_sns_topic" "alerts" {
  name = "wazuh-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_ssm_parameter" "admin_password" {
  name             = "/wazuh/admin-password"
  type             = "SecureString"
  value_wo         = "pending"
  value_wo_version = 1
}

resource "aws_iam_role" "wazuh" {
  name = "wazuh-manager"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "ec2.amazonaws.com" } }]
  })
}

resource "aws_iam_role_policy_attachment" "wazuh_ssm" {
  role       = aws_iam_role.wazuh.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "wazuh" {
  name = "wazuh-manager"
  role = aws_iam_role.wazuh.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "ReadCloudTrail", Effect = "Allow", Action = ["s3:GetObject", "s3:ListBucket"], Resource = ["arn:aws:s3:::${var.trail_bucket}", "arn:aws:s3:::${var.trail_bucket}/*"] },
      { Sid = "PublishAlerts", Effect = "Allow", Action = "sns:Publish", Resource = aws_sns_topic.alerts.arn },
      { Sid = "StoreAdminPassword", Effect = "Allow", Action = "ssm:PutParameter", Resource = aws_ssm_parameter.admin_password.arn },
    ]
  })
}

resource "aws_iam_instance_profile" "wazuh" {
  name = "wazuh-manager"
  role = aws_iam_role.wazuh.name
}

resource "aws_security_group" "wazuh" {
  name        = "wazuh-manager"
  description = "Agent traffic from the monitored VPCs only"
  vpc_id      = var.vpc_id

  ingress {
    description = "Wazuh agent events (1514) and enrollment (1515)"
    from_port   = 1514
    to_port     = 1515
    protocol    = "tcp"
    cidr_blocks = var.agent_cidrs
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "wazuh" {
  ami                    = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type          = "t3.xlarge"
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.wazuh.id]
  iam_instance_profile   = aws_iam_instance_profile.wazuh.name

  user_data_replace_on_change = true
  user_data = templatefile("${path.module}/templates/user-data.sh.tftpl", {
    wazuh_minor        = join(".", slice(split(".", var.wazuh_version), 0, 2))
    region             = var.region
    trail_bucket       = var.trail_bucket
    organization_id    = var.organization_id
    password_parameter = aws_ssm_parameter.admin_password.name
    alert_group        = "custom_detections"
    sns_script         = file("${path.module}/files/custom-sns.py")
    sns_config = jsonencode({
      topic_arn = aws_sns_topic.alerts.arn
      region    = var.region
      accounts  = [for name, id in local.accounts : { id = id, name = name }]
    })
  })

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_size = 50
    volume_type = "gp3"
    encrypted   = true
  }

  lifecycle {
    ignore_changes = [ami]
  }

  tags = { Name = "wazuh-manager" }
}

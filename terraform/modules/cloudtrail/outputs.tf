output "bucket" {
  value = aws_s3_bucket.trail.id
}

output "organization_id" {
  value = data.aws_organizations_organization.current.id
}

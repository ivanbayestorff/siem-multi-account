output "name" {
  value = var.name
}

output "vpc_id" {
  value = aws_vpc.this.id
}

output "cidr" {
  value = var.cidr
}

output "private_subnet_id" {
  value      = aws_subnet.private.id
  depends_on = [aws_route.private_nat, aws_route_table_association.private]
}

output "private_route_table_id" {
  value = aws_route_table.private.id
}

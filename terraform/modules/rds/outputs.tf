output "endpoint" {
  description = "Hostname:port of the DB instance"
  value       = module.db.db_instance_endpoint
}

output "address" {
  description = "Hostname only"
  value       = module.db.db_instance_address
}

output "port" {
  value = module.db.db_instance_port
}

output "identifier" {
  value = module.db.db_instance_identifier
}

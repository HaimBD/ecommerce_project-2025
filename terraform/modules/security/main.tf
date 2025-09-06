resource "aws_security_group" "app" { name="${var.project}-app-sg" description="App SG (egress all)" vpc_id=var.vpc_id egress { from_port=0 to_port=0 protocol="-1" cidr_blocks=["0.0.0.0/0"] } }
resource "aws_security_group" "db" { name="${var.project}-db-sg" description="DB SG (5432 from VPC CIDR)" vpc_id=var.vpc_id ingress { from_port=5432 to_port=5432 protocol="tcp" cidr_blocks=[var.vpc_cidr] } egress { from_port=0 to_port=0 protocol="-1" cidr_blocks=["0.0.0.0/0"] } }
resource "aws_security_group" "search" { name="${var.project}-search-sg" description="Search SG (443 from trusted CIDR)" vpc_id=var.vpc_id ingress { from_port=443 to_port=443 protocol="tcp" cidr_blocks=[var.trusted_cidr] } egress { from_port=0 to_port=0 protocol="-1" cidr_blocks=["0.0.0.0/0"] } }
output "app_sg_id" { value=aws_security_group.app.id }
output "db_sg_id" { value=aws_security_group.db.id }
output "search_sg_id" { value=aws_security_group.search.id }

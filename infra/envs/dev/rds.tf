# PostgreSQL on RDS, in the private data subnets.

resource "aws_db_subnet_group" "main" {
  name       = local.name
  subnet_ids = aws_subnet.data[*].id
}

resource "aws_db_instance" "main" {
  identifier     = local.name
  engine         = "postgres"
  engine_version = "16"
  instance_class = var.db_instance_class

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true # encryption at rest

  db_name  = "retire"
  username = "retire"
  # RDS generates the password and stores it in Secrets Manager. It never
  # appears in our code, our state file, or our pipeline logs.
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false

  multi_az                   = var.db_multi_az # standby copy in a second AZ (prod: true)
  backup_retention_period    = 7               # daily automated backups, kept 7 days
  auto_minor_version_upgrade = true

  # Dev can be thrown away; prod is protected and snapshotted before deletion.
  deletion_protection       = var.environment == "prod"
  skip_final_snapshot       = var.environment != "prod"
  final_snapshot_identifier = var.environment == "prod" ? "${local.name}-final" : null
  apply_immediately         = var.environment != "prod"
}

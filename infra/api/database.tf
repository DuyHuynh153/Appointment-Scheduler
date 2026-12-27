# ---------------------------------------------------------------
# RDS PostgreSQL, reachable only from the API tasks
# ---------------------------------------------------------------

# No special characters: the password becomes part of a URL.
resource "random_password" "db" {
  length  = 32
  special = false
}

resource "aws_db_subnet_group" "main" {
  name       = "${var.name_prefix}-db"
  subnet_ids = aws_subnet.private[*].id
}

resource "aws_db_instance" "main" {
  identifier     = "${var.name_prefix}-db"
  engine         = "postgres"
  engine_version = "16" # same major version as docker-compose.yml
  instance_class = "db.t4g.micro"

  allocated_storage = 20 # GB, the minimum for gp3
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = "appointments"
  username = "postgres"
  password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  multi_az               = false

  # Test database: keep nothing after destroy.
  backup_retention_period = 0
  skip_final_snapshot     = true
  apply_immediately       = true
}

# ---------------------------------------------------------------
# DATABASE_URL, read by the ECS tasks at startup
# ---------------------------------------------------------------

resource "aws_secretsmanager_secret" "database_url" {
  name = "${var.name_prefix}-database-url"

  # Delete at once; otherwise the name stays reserved and the next apply fails.
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "database_url" {
  secret_id = aws_secretsmanager_secret.database_url.id

  secret_string = format(
    "postgresql+psycopg://%s:%s@%s:%d/%s?sslmode=require",
    aws_db_instance.main.username,
    random_password.db.result,
    aws_db_instance.main.address,
    aws_db_instance.main.port,
    aws_db_instance.main.db_name,
  )
}
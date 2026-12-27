resource "aws_cloudwatch_log_group" "api" {
  name              = "/ecs/${var.name_prefix}-api"
  retention_in_days = 7
}

resource "aws_ecs_cluster" "main" {
  name = "${var.name_prefix}-cluster"
}

# ---------------------------------------------------------------
# Role that ECS uses to start a task: write logs, read the secret
# ---------------------------------------------------------------

data "aws_iam_policy_document" "ecs_tasks_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "${var.name_prefix}-ecs-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_trust.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

data "aws_iam_policy_document" "read_database_url" {
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.database_url.arn]
  }
}

resource "aws_iam_role_policy" "read_database_url" {
  name   = "read-database-url"
  role   = aws_iam_role.execution.id
  policy = data.aws_iam_policy_document.read_database_url.json
}

# ---------------------------------------------------------------
# Role of the running container: only what an SSM tunnel needs
# ---------------------------------------------------------------

data "aws_iam_policy_document" "ssm_tunnel" {
  statement {
    actions = [
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel",
    ]
    resources = ["*"] # these actions cannot be limited to a resource
  }
}

resource "aws_iam_role" "task" {
  name               = "${var.name_prefix}-ecs-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_trust.json
}

resource "aws_iam_role_policy" "ssm_tunnel" {
  name   = "ssm-tunnel"
  role   = aws_iam_role.task.id
  policy = data.aws_iam_policy_document.ssm_tunnel.json
}

# ---------------------------------------------------------------
# Task definition: a template, api-deploy.yml sets the real image
# ---------------------------------------------------------------

resource "aws_ecs_task_definition" "api" {
  family                   = "${var.name_prefix}-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256 # 0.25 vCPU
  memory                   = 512 # MB
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64" # release.yml builds linux/amd64
  }

  container_definitions = jsonencode([
    {
      name      = "api"
      image     = "set-by-api-deploy"
      essential = true

      # The image's default command also runs migrations; api-deploy.yml runs
      # them once, before the service is updated.
      command = ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]

      portMappings = [{ containerPort = 8000, protocol = "tcp" }]

      environment = [{ name = "ENVIRONMENT", value = "dev" }]

      secrets = [
        { name = "DATABASE_URL", valueFrom = aws_secretsmanager_secret.database_url.arn },
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.api.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "api"
        }
      }
    },
  ])
}

# ---------------------------------------------------------------
# Service: keeps the wanted number of tasks running
# ---------------------------------------------------------------

resource "aws_ecs_service" "api" {
  name            = "${var.name_prefix}-api"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.api.arn
  launch_type     = "FARGATE"
  desired_count   = 0 # the first deploy raises it, after the migrations

  # Time to start before a failed health check counts.
  health_check_grace_period_seconds = 60

  # If the new tasks never become healthy, go back to the previous version.
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = aws_subnet.public[*].id
    security_groups  = [aws_security_group.api.id]
    assign_public_ip = true # to reach Docker Hub without a NAT Gateway
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.api.arn
    container_name   = "api"
    container_port   = 8000
  }

  # api-deploy.yml owns these two; without this, "apply" would undo a deploy.
  lifecycle {
    ignore_changes = [task_definition, desired_count, enable_execute_command]
  }

  # ECS rejects a target group that no load balancer uses yet.
  depends_on = [aws_lb_listener.http]
}

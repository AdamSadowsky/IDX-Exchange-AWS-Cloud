provider "aws" { region = "us-east-1" }
module "vpc" {
 source = "terraform-aws-modules/vpc/aws"
 version = "5.8.1"
 name = "training-vpc-tf"
 cidr = "10.1.0.0/16"
 azs = ["us-east-1a", "us-east-1b"]
 public_subnets = ["10.1.1.0/24", "10.1.2.0/24"]
 private_subnets = ["10.1.101.0/24", "10.1.102.0/24"]
 enable_nat_gateway = true
 single_nat_gateway = true
}

resource "aws_dynamodb_table" "properties" {
  name         = "Properties"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "L_ListingID"

  attribute {
    name = "L_ListingID"
    type = "S"
  }
}

resource "aws_lb" "alb" {
  name               = "alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = module.vpc.public_subnets
  enable_deletion_protection = false
}

resource "aws_lb_target_group" "alb_target" {
  name     = "alb-target"
  port     = 8080
  protocol = "HTTP"
  target_type = "ip"
  vpc_id   = module.vpc.vpc_id

  health_check {
    path = "/health"
  }
}

resource "aws_lb_target_group" "green" {
  name        = "alb-target-green"
  port        = 8080
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = module.vpc.vpc_id

  health_check {
    path = "/health"
  }
}

resource "aws_lb_listener" "alb_listener" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"
  
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.alb_target.arn
  }
}

resource "aws_lb_listener_rule" "property_api_production" {
  listener_arn = aws_lb_listener.alb_listener.arn
  priority     = 100

  condition {
    path_pattern {
      values = ["/*"]
    }
  }

  action {
    type = "forward"

    forward {
      target_group {
        arn    = aws_lb_target_group.alb_target.arn
        weight = 100
      }

      target_group {
        arn    = aws_lb_target_group.green.arn
        weight = 0
      }
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}

resource "aws_security_group" "alb" {
  name   = "alb_sg"
  vpc_id = module.vpc.vpc_id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = module.vpc.private_subnets_cidr_blocks
  }
}

resource "aws_security_group" "ecs_task" {
  name   = "property-api-ecs-sg"
  vpc_id = module.vpc.vpc_id

  ingress {
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_ecs_cluster" "training" {
 name = "training-cluster"
}

resource "aws_iam_role" "ecs_load_balancer_deployment" {
  name = "propertylite-week12-ecs-deploy-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ecs.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_load_balancer_deployment" {
  role       = aws_iam_role.ecs_load_balancer_deployment.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonECSInfrastructureRolePolicyForLoadBalancers"
}

resource "aws_iam_role" "ecs_execution" {
 name = "ecs-task-execution-role"
 assume_role_policy = jsonencode({
 Version = "2012-10-17"
 Statement = [{
 Action = "sts:AssumeRole"
 Effect = "Allow"
 Principal = { Service = "ecs-tasks.amazonaws.com" }
 }]
 })
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
 role = aws_iam_role.ecs_execution.name
 policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_ecs_task_definition" "property_api" {
 family = "property-api"
 requires_compatibilities = ["FARGATE"]
 network_mode = "awsvpc"
 cpu = "256"
 memory = "512"
 execution_role_arn = aws_iam_role.ecs_execution.arn
 task_role_arn = aws_iam_role.property_api_task.arn
 container_definitions = jsonencode([{
 name = "property-api"
 image = "567556654315.dkr.ecr.us-east-1.amazonaws.com/property-api:latest"
 essential = true
 portMappings = [{ containerPort = 8080, hostPort = 8080 }]
 environment = [{ name  = "PROPERTIES_TABLE", value = aws_dynamodb_table.properties.name }]
 }])
}

resource "aws_ecs_service" "property_api" {
 name = "property-api-service"
 cluster = aws_ecs_cluster.training.id
 task_definition = aws_ecs_task_definition.property_api.arn
 desired_count = 2
 launch_type = "FARGATE"
 
    network_configuration {
     subnets          = module.vpc.private_subnets
     security_groups  = [aws_security_group.ecs_task.id]
     assign_public_ip = false
    }

   deployment_configuration {
     strategy             = "BLUE_GREEN"
     bake_time_in_minutes = 5
    }
   
   load_balancer {
     target_group_arn = aws_lb_target_group.alb_target.arn
     container_name   = "property-api"
     container_port   = 8080

    advanced_configuration {
     alternate_target_group_arn = aws_lb_target_group.green.arn
     production_listener_rule  = aws_lb_listener_rule.property_api_production.arn
     role_arn                  = aws_iam_role.ecs_load_balancer_deployment.arn
    }

   }
   
   depends_on = [
     aws_lb_listener.alb_listener,
     aws_iam_role_policy_attachment.ecs_execution,
     aws_iam_role_policy.property_api_dynamodb,
     aws_iam_role_policy_attachment.ecs_load_balancer_deployment,
    ]
}

resource "aws_iam_role" "property_api_task" {
  name               = "propertylite-week12-task-role"
  assume_role_policy = aws_iam_role.ecs_execution.assume_role_policy
}

resource "aws_iam_role_policy" "property_api_dynamodb" {
  name = "read-properties"
  role = aws_iam_role.property_api_task.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["dynamodb:Scan", "dynamodb:GetItem"]
      Resource = aws_dynamodb_table.properties.arn
    }]
  })
}

resource "aws_cloudwatch_dashboard" "property_api" {
  dashboard_name = "propertylite-week12"
  dashboard_body = file("${path.module}/../week-11/dashboard.json")
}

resource "aws_cloudwatch_metric_alarm" "property_api_cpu" {
  alarm_name          = "propertylite-week12-high-cpu"
  namespace           = "AWS/ECS"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 70
  comparison_operator = "GreaterThanThreshold"

  dimensions = {
    ClusterName = aws_ecs_cluster.training.name
    ServiceName = aws_ecs_service.property_api.name
  }

  alarm_actions = [data.aws_sns_topic.training_alerts.arn]
}

data "aws_sns_topic" "training_alerts" {
  name = "training-alerts"
}
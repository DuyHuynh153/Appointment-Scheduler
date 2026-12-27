output "cluster" {
  description = "ECS cluster, used by api-deploy.yml"
  value       = aws_ecs_cluster.main.name
}

output "service" {
  description = "ECS service, used by api-deploy.yml"
  value       = aws_ecs_service.api.name
}

output "target_group_arn" {
  description = "Target group, used by api-deploy.yml to check health"
  value       = aws_lb_target_group.api.arn
}

output "alb_dns_name" {
  description = "Address of the load balancer, used by CloudFront"
  value       = aws_lb.main.dns_name
}

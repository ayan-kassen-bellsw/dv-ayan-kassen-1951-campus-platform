# Central pod logs (logging_stack = cloud-logging-fluentbit).
# Fluent Bit on every node ships container logs to this group through a private
# interface endpoint, so the nodes still need no Internet route.

variable "log_retention_days" {
  description = "Days CloudWatch Logs keeps pod logs. 14 covers two weekly incident reviews and the 7-day backup window."
  type        = number
  default     = 14

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30], var.log_retention_days)
    error_message = "Use a CloudWatch retention of 1, 3, 5, 7, 14 or 30 days to keep the Learner Lab budget small."
  }
}

resource "aws_cloudwatch_log_group" "pods" {
  name              = "/${var.resource_prefix}/k3s/pods"
  retention_in_days = var.log_retention_days

  tags = { Name = "${var.resource_prefix}-pod-logs" }
}

locals {
  log_shipping_permissions = {
    Sid      = "ShipPodLogs"
    Effect   = "Allow"
    Action   = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]
    Resource = ["${aws_cloudwatch_log_group.pods.arn}:*"]
  }
}

resource "aws_vpc_endpoint" "logs" {
  vpc_id              = aws_vpc.project.id
  service_name        = "com.amazonaws.${var.aws_region}.logs"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = [aws_subnet.project["private"].id]
  # The registry group already admits HTTPS from the cluster nodes only.
  security_group_ids = [aws_security_group.workload["registry"].id]

  # Through this endpoint nodes may only write to the project's pod log group.
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [merge(local.log_shipping_permissions, { Principal = "*" })]
  })

  tags = { Name = "${var.resource_prefix}-logs" }
}

# Standard accounts: the node roles may write pod logs. Learner Lab uses LabRole.
resource "aws_iam_role_policy" "logs" {
  for_each = local.custom_iam_roles

  name = "${var.resource_prefix}-${each.key}-pod-logs"
  role = aws_iam_role.node[each.key].id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [local.log_shipping_permissions]
  })
}

output "pod_log_group" {
  description = "CloudWatch Logs group that receives every pod's stdout/stderr from Fluent Bit."
  value       = aws_cloudwatch_log_group.pods.name
}

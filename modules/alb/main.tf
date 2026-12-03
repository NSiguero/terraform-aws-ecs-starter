# AWS publishes the CloudFront origin-facing IP ranges as a managed prefix list.
# Using it means the ALB security group follows CloudFront IP changes by itself.
data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

resource "aws_security_group" "alb" {
  name        = "${var.name}-alb"
  description = "ALB: only CloudFront"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name}-alb" }
}

# Note: this prefix list counts as ~55 rules against the security group quota.
resource "aws_vpc_security_group_ingress_rule" "http_from_cloudfront" {
  security_group_id = aws_security_group.alb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront.id
  description       = "HTTP from CloudFront origin-facing IPs"
}

# No egress rule here on purpose: the ALB only needs to reach the tasks, and that
# rule lives in modules/ecs-service (it needs the tasks security group id).

resource "aws_lb" "this" {
  name                       = "${var.name}-alb"
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb.id]
  subnets                    = var.public_subnet_ids
  drop_invalid_header_fields = true
}

resource "aws_lb_target_group" "app" {
  # name_prefix, not name: with create_before_destroy a fixed name makes the
  # replacement collide with the old group (DuplicateTargetGroupName). The prefix
  # is limited to 6 characters; AWS adds a random suffix.
  name_prefix = substr(var.name, 0, 6)
  tags        = { Name = "${var.name}-app" }
  vpc_id      = var.vpc_id
  port        = var.container_port
  protocol    = "HTTP"
  target_type = "ip" # required for Fargate (awsvpc)

  deregistration_delay = 30

  health_check {
    path                = var.health_check_path
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Anything that does not carry the secret header (someone who found the ALB DNS
# name and bypasses CloudFront and its WAF) gets a flat 403.
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "Forbidden"
      status_code  = "403"
    }
  }
}

# LESSON: a listener rule can be replaced (in current provider versions only a change
# of listener_arn forces that; priority and conditions update in place), and by default
# Terraform destroys the old rule BEFORE creating the new one. That left a route down for
# minutes. create_before_destroy flips the order, but two rules cannot share a
# priority. So when a change forces a replace, bump rule_priority to a free
# number in the same apply (or do it in two steps: add the new rule, then remove
# the old one). Read the plan: "must be replaced" on this resource means a gap.
resource "aws_lb_listener_rule" "app" {
  listener_arn = aws_lb_listener.http.arn
  priority     = var.rule_priority

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }

  condition {
    http_header {
      http_header_name = var.origin_header_name
      values           = [var.origin_secret]
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

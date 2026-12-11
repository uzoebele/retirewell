output "controller_instance_id" {
  description = "The Jenkins controller's EC2 instance ID."
  value       = aws_instance.controller.id
}

output "open_jenkins_ui" {
  description = "Run this on your laptop, then browse to http://localhost:8080."
  value       = "aws ssm start-session --region ${var.aws_region} --target ${aws_instance.controller.id} --document-name AWS-StartPortForwardingSession --parameters portNumber=8080,localPortNumber=8080"
}

output "agent_instance_id" {
  description = "The Jenkins agent's EC2 instance ID."
  value       = aws_instance.agent.id
}

output "open_agent_shell" {
  description = "Open a shell on the agent to check Docker, Terraform, etc."
  value       = "aws ssm start-session --region ${var.aws_region} --target ${aws_instance.agent.id}"
}

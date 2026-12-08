mock_provider "aws" {
  mock_resource "aws_vpc" {
    defaults = { id = "vpc-0123456789abcdef0" }
  }
  mock_resource "aws_internet_gateway" {
    defaults = { id = "igw-0123456789abcdef0" }
  }
  mock_resource "aws_subnet" {
    defaults = { id = "subnet-0123456789abcdef0" }
  }
  mock_resource "aws_route_table" {
    defaults = { id = "rtb-0123456789abcdef0" }
  }
  mock_resource "aws_security_group" {
    defaults = { id = "sg-0123456789abcdef0" }
  }
  mock_data "aws_availability_zones" {
    defaults = { names = ["us-east-1a", "us-east-1b"] }
  }
  mock_data "aws_ami" {
    defaults = { id = "ami-0123456789abcdef0" }
  }
}

run "public_ec2_plan" {
  command = plan
  variables {
    aws_region = "us-east-1"
    ssh_cidrs  = ["0.0.0.0/0"]
    app_cidrs  = ["0.0.0.0/0"]
  }
  assert {
    condition     = aws_instance.app.associate_public_ip_address
    error_message = "EC2 must have a public IPv4 address for SSH deployment."
  }
  assert {
    condition     = aws_instance.app.key_name == var.key_name
    error_message = "EC2 must use the configured key pair."
  }
  assert {
    condition     = aws_vpc_security_group_ingress_rule.ssh["0.0.0.0/0"].from_port == 22 && aws_vpc_security_group_ingress_rule.ssh["0.0.0.0/0"].to_port == 22
    error_message = "The SSH rule must allow TCP port 22."
  }
  assert {
    condition     = aws_vpc_security_group_ingress_rule.app["0.0.0.0/0"].from_port == 3000 && aws_vpc_security_group_ingress_rule.app["0.0.0.0/0"].to_port == 3000
    error_message = "The application rule must allow TCP port 3000."
  }
  assert {
    condition     = aws_instance.app.root_block_device[0].encrypted && aws_instance.app.metadata_options[0].http_tokens == "required"
    error_message = "Require encrypted storage and IMDSv2."
  }
  assert {
    condition     = aws_instance.app.user_data_replace_on_change
    error_message = "Bootstrap changes must recreate the EC2 instance."
  }
}

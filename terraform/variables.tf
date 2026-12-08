variable "aws_region" {
  description = "AWS region containing the existing EC2 key pair."
  type        = string
  default     = "us-east-1"
}

variable "ami_id" {
  description = "Optional AL2023 x86_64 AMI in aws_region; null selects the latest Amazon image."
  type        = string
  default     = null
  validation {
    condition     = var.ami_id == null ? true : can(regex("^ami-([0-9a-f]{8}|[0-9a-f]{17})$", var.ami_id))
    error_message = "ami_id must be null or an AWS AMI identifier."
  }
}

variable "instance_type" {
  description = "An x86_64 EC2 instance type (for example t3.micro)."
  type        = string
  default     = "t3.micro"
  validation {
    condition     = contains(["t3.micro", "t3.small", "t3.medium", "t2.micro"], var.instance_type)
    error_message = "Choose t3.micro, t3.small, t3.medium or t2.micro to match the x86_64 image."
  }
}

variable "key_name" {
  description = "Name of an EXISTING EC2 Key Pair in aws_region, without the .pem extension."
  type        = string
  default     = "practice12-key"
  validation {
    condition     = can(regex("^[a-zA-Z0-9._-]{1,255}$", var.key_name)) && !endswith(var.key_name, ".pem")
    error_message = "Use the existing key pair name, without a file path or .pem extension."
  }
}

variable "private_key_path" {
  description = "LOCAL path used only in the suggested SSH command. Terraform does not upload this file."
  type        = string
  default     = "./practice12-key.pem"
}

variable "ssh_cidrs" {
  description = "IPv4 networks allowed to reach SSH. Shared GitHub runners have changing outbound IPs."
  type        = list(string)
  default     = ["0.0.0.0/0"]
  validation {
    condition     = length(var.ssh_cidrs) > 0 && alltrue([for cidr in var.ssh_cidrs : can(cidrnetmask(cidr))])
    error_message = "Provide one or more IPv4 CIDR networks."
  }
}

variable "app_cidrs" {
  description = "IPv4 networks allowed to reach port 3000."
  type        = list(string)
  default     = ["0.0.0.0/0"]
  validation {
    condition     = length(var.app_cidrs) > 0 && alltrue([for cidr in var.app_cidrs : can(cidrnetmask(cidr))])
    error_message = "Provide one or more IPv4 CIDR networks."
  }
}

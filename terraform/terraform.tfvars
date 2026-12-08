# Public, non-secret lab defaults required by the assignment.
# Create practice12-key in EC2 > Key Pairs before a real terraform apply.
# Put local overrides in terraform.auto.tfvars (ignored by Git).
aws_region       = "us-east-1"
instance_type    = "t3.micro"
key_name         = "practice12-key"
private_key_path = "./practice12-key.pem"
ami_id           = null
ssh_cidrs        = ["0.0.0.0/0"]
app_cidrs        = ["0.0.0.0/0"]

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 5.0" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
  backend "s3" {
    key          = "platform/terraform.tfstate"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" { region = var.region }

variable "region" { default = "ap-south-1" }
variable "ssh_public_key" { type = string }
variable "instance_type" { default = "t3.small" }
variable "worker_count" { default = 2 }

data "aws_availability_zones" "az" { state = "available" }
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  tags                 = { Name = "platform" }
}
resource "aws_internet_gateway" "igw" { vpc_id = aws_vpc.main.id }
resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(aws_vpc.main.cidr_block, 8, count.index)
  availability_zone       = data.aws_availability_zones.az.names[count.index]
  map_public_ip_on_launch = true
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
}
resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Rules are separate resources so CI can add a temporary SSH rule
resource "aws_security_group" "nodes" {
  name   = "platform-nodes"
  vpc_id = aws_vpc.main.id
}
resource "aws_vpc_security_group_ingress_rule" "web" {
  for_each          = toset(["80", "443"])
  security_group_id = aws_security_group.nodes.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = tonumber(each.key)
  to_port           = tonumber(each.key)
}
resource "aws_vpc_security_group_ingress_rule" "internal" {
  security_group_id            = aws_security_group.nodes.id
  referenced_security_group_id = aws_security_group.nodes.id
  ip_protocol                  = "-1"
}
resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.nodes.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_key_pair" "ci" {
  key_name   = "platform-ci"
  public_key = var.ssh_public_key
}
resource "random_password" "k3s" {
  length  = 40
  special = false
}

resource "aws_instance" "node" {
  count                  = 1 + var.worker_count # index 0 = control plane
  ami                    = data.aws_ssm_parameter.ubuntu.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public[count.index % 2].id
  private_ip             = count.index == 0 ? "10.0.0.10" : null
  vpc_security_group_ids = [aws_security_group.nodes.id]
  key_name               = aws_key_pair.ci.key_name
  user_data = <<-EOT
    #!/bin/bash
    curl -sfL https://get.k3s.io | K3S_TOKEN=${random_password.k3s.result} INSTALL_K3S_CHANNEL=stable %{if count.index > 0}K3S_URL=https://10.0.0.10:6443%{endif} sh -
  EOT
  root_block_device {
    volume_size = 30
    encrypted   = true
  }
  metadata_options { http_tokens = "required" }
  lifecycle { ignore_changes = [ami] }
  tags       = { Name = count.index == 0 ? "k3s-server" : "k3s-worker-${count.index}" }
  depends_on = [aws_route_table_association.public]
}

output "server_ip" { value = aws_instance.node[0].public_ip }
output "sg_id" { value = aws_security_group.nodes.id }

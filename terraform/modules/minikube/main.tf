data "aws_ssm_parameter" "ubuntu_ami" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

resource "aws_security_group" "this" {
  name_prefix = "${var.name}-"
  description = "TaskList SSH and frontend"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "operator" {
  for_each = {
    ssh      = 22
    frontend = var.node_port
  }

  security_group_id = aws_security_group.this.id
  cidr_ipv4         = var.operator_cidr
  description       = each.key
  from_port         = each.value
  to_port           = each.value
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "internet" {
  security_group_id = aws_security_group.this.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_key_pair" "operator" {
  key_name   = var.name
  public_key = trimspace(var.ssh_public_key)
}

resource "aws_instance" "this" {
  ami                         = data.aws_ssm_parameter.ubuntu_ami.insecure_value
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.this.id]
  key_name                    = aws_key_pair.operator.key_name
  iam_instance_profile        = var.iam_instance_profile
  user_data_replace_on_change = true

  user_data = templatefile("${path.module}/user-data.sh.tftpl", {
    node_port   = var.node_port
    app_version = var.app_version
    chart_ref   = var.chart_ref
  })

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted             = true
    volume_type           = "gp3"
    volume_size           = 24
    delete_on_termination = true
  }

  tags       = { Name = var.name }
  depends_on = [aws_vpc_security_group_egress_rule.internet]
}

output "public_ip" {
  value = aws_instance.this.public_ip
}

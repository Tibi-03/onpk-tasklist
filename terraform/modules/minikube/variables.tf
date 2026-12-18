variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "operator_cidr" {
  type = string

  validation {
    condition     = can(cidrnetmask(var.operator_cidr)) && endswith(var.operator_cidr, "/32") && var.operator_cidr != "0.0.0.0/32"
    error_message = "Use one operator IPv4 address with a /32 prefix."
  }
}

variable "ssh_public_key" {
  type = string

  validation {
    condition     = can(regex("^ssh-(ed25519|rsa) [A-Za-z0-9+/=]+( [^\r\n]*)?$", trimspace(var.ssh_public_key)))
    error_message = "Provide an OpenSSH ed25519 or RSA public key."
  }
}

variable "instance_type" {
  type = string
}

variable "iam_instance_profile" {
  type     = string
  default  = null
  nullable = true
}

variable "node_port" {
  type = number

  validation {
    condition     = var.node_port >= 30000 && var.node_port <= 32767 && floor(var.node_port) == var.node_port
    error_message = "The NodePort must be an integer between 30000 and 32767."
  }
}

variable "app_version" {
  type = string

  validation {
    condition     = can(regex("^[0-9]+[.][0-9]+[.][0-9]+$", var.app_version))
    error_message = "Use a published TaskList version such as 1.0.4."
  }
}

variable "chart_ref" {
  type = string

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9._/-]*$", var.chart_ref))
    error_message = "Use a Git commit SHA, branch, or tag."
  }
}

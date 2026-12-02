variable "name_prefix" {
  type = string
}

variable "kms_key_arn" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_id" {
  type = string
}

variable "enable_ec2" {
  description = "Create the optional t4g.micro app host (adds roughly $6 to $10 a month)"
  type        = bool
  default     = false
}

variable "force_destroy" {
  type    = bool
  default = false
}

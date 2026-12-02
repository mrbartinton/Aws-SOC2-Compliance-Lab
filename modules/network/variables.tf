variable "name_prefix" {
  type = string
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "kms_key_arn" {
  description = "KMS key used to encrypt the flow log group"
  type        = string
}

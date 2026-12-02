module "logging" {
  source                    = "../../modules/logging"
  name_prefix               = var.name_prefix
  log_retention_days        = var.log_retention_days
  multi_region_trail        = var.multi_region_trail
  s3_data_event_bucket_arns = [module.workload.data_bucket_arn]
  force_destroy             = var.teardown_mode
}

module "governance" {
  source                 = "../../modules/governance"
  name_prefix            = var.name_prefix
  alert_email            = var.alert_email
  monthly_budget_usd     = var.monthly_budget_usd
  enable_access_analyzer = var.enable_access_analyzer
  auditor_require_mfa    = var.check_root_mfa
}

module "network" {
  source      = "../../modules/network"
  name_prefix = var.name_prefix
  vpc_cidr    = var.vpc_cidr
  kms_key_arn = module.logging.kms_key_arn
}

module "detection" {
  source                     = "../../modules/detection"
  name_prefix                = var.name_prefix
  kms_key_arn                = module.logging.kms_key_arn
  log_bucket_name            = module.logging.log_bucket_name
  log_bucket_arn             = module.logging.log_bucket_arn
  cloudtrail_log_group_name  = module.logging.cloudtrail_log_group_name
  alert_email                = var.alert_email
  config_recording_frequency = var.config_recording_frequency
  enable_guardduty           = var.enable_guardduty
  enable_securityhub         = var.enable_securityhub
  multi_region_trail         = var.multi_region_trail
  check_root_mfa             = var.check_root_mfa
}

module "workload" {
  source           = "../../modules/workload"
  name_prefix      = var.name_prefix
  kms_key_arn      = module.logging.kms_key_arn
  vpc_id           = module.network.vpc_id
  public_subnet_id = module.network.public_subnet_ids[0]
  enable_ec2       = var.enable_ec2_workload
  force_destroy    = var.teardown_mode
}

module "vanta_access" {
  source = "../../modules/vanta-access"
  count  = var.enable_vanta_role ? 1 : 0

  vanta_aws_account_id   = var.vanta_aws_account_id
  external_id            = var.vanta_external_id
  role_name              = var.vanta_role_name
  additional_policy_json = var.vanta_additional_policy_json
}

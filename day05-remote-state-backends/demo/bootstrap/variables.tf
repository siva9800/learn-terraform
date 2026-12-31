variable "region" {
  type        = string
  description = "Region for the state bucket. Use the same region in every backend block."
  default     = "us-east-1"
}

variable "project" {
  type        = string
  description = "Project name, the first part of the bucket name"
  default     = "te-kart"
}

variable "force_destroy" {
  type        = bool
  description = "Let destroy delete the bucket even when it still holds state files. Only for cleaning up this class demo; keep false for a real state bucket."
  default     = false
}

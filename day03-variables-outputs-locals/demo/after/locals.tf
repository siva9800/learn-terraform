# LOCALS = WORKED OUT INSIDE THE CODE. Nobody passes these in.
# Ask: "Is this built from other values?"  Yes -> it is a local.
# Use one in code as: local.<name>   (the block is "locals", the use is "local.")

locals {
  # Built from two variables. Written once here, used 6 times in main.tf.
  # Change the naming rule here and every resource follows.
  name_prefix = "${var.project}-${var.environment}" # "te-kart-dev" or "te-kart-prod"
}

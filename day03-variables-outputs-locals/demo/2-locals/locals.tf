# LOCALS = WORKED OUT INSIDE THE CODE. Nobody passes these in.
# Ask: "Is this built from other values, or a fixed value used in many places?"
#   Yes -> it is a local.
# Use one in code as: local.<name>   (the block is "locals", the use is "local.")

locals {
  # Built from two variables. Written once here, used 6 times in main.tf.
  name_prefix = "${var.project}-${var.environment}" # "te-kart-dev" or "te-kart-prod"

  # A fixed value used in more than one place. Not a variable, because nobody
  # should change it per run: the website listens on port 80 in every environment.
  web_port = 80
}

# Day 2 demo: your first Terraform code

[`main.tf`](main.tf) creates one EC2 instance and one S3 bucket. It uses the four blocks from the notes in the order you write them: `terraform`, `provider`, `data`, `resource`.

```bash
cd day02-hcl-resources/demo
terraform fmt        # tidy the formatting
terraform init       # download the AWS provider into .terraform/ and write .terraform.lock.hcl
terraform validate   # check arguments and references
terraform plan       # preview: "Plan: 2 to add, 0 to change, 0 to destroy."
terraform apply      # type yes to create
terraform destroy    # type yes to delete both
```

Change the number at the end of the bucket name to your own first. S3 bucket names are unique across every AWS account.

## Errors you may hit, and what they mean

| Error | Cause | Fix |
|---|---|---|
| `Failed to query available provider packages` ... `does not have a provider named registry.terraform.io/harshicorp/aws` (during `init`) | A typo in `source` | Spell it `hashicorp/aws` |
| `Missing required provider` ... `that provider isn't available` (during `validate`) | You ran `validate` before `init` | Run `terraform init` first |
| ``Missing required argument ... "ami": one of `ami,launch_template` must be specified`` | `aws_instance` needs an image | Use the `data "aws_ami"` lookup in this file |
| `Unsupported argument ... An argument named "name" is not expected here` on `aws_s3_bucket` | The S3 argument is `bucket`, not `name` | Write `bucket = "..."`. The argument list for every resource is on the AWS provider docs page under "Argument Reference". |
| `AccessDenied ... with an explicit deny in a service control policy` (during `apply`) | The AWS account's own rules block this action. Your code is fine. | Use an account where your IAM user has the permission |

Read the whole error before changing anything. It almost always names the file, the line and the argument.

Next, [Day 3](../../day03-variables-outputs-locals/demo/) takes this same code and fixes what goes wrong when a team uses it.

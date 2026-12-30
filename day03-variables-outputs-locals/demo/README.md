# Day 3 demo: variables, locals and outputs, one step at a time

You already know what Terraform is, how to write a resource, and how to run `init`, `plan` and `apply`. That code works, but it has problems as soon as a team uses it. This demo fixes them one concept at a time. Each folder is complete on its own and changes **one thing** from the folder before it.

| Folder | Adds | The question it answers |
|---|---|---|
| [`0-before/`](0-before/main.tf) | Nothing: every value typed in | What goes wrong with typed-in values? |
| [`1-variables/`](1-variables/) | `variables.tf`, `dev.tfvars`, `prod.tfvars` | How do I give different values for dev and prod? |
| [`2-locals/`](2-locals/) | `locals.tf` | How do I stop typing the same thing again and again? |
| [`3-outputs/`](3-outputs/) | `outputs.tf` | How do I see the IDs and the IP after apply, without the console? |
| [`practice-no-aws/`](practice-no-aws/) | No AWS at all | Every variable type, which value wins, validation, `sensitive`, the console. Runs in a second, costs nothing. |

## Class plan (about 90 minutes)

| Time | Folder | What to show |
|---|---|---|
| 5 min | `0-before/` | Open `main.tf`. Ask: "Your manager wants the same setup for prod. What do you change?" Count the `te-kart-dev`s together (6). |
| 20 min | `1-variables/` | `plan` with no values (the prompt), then `dev.tfvars` vs `prod.tfvars`, then the `g5.xlarge` validation error. |
| 15 min | `practice-no-aws/` sections 1 to 5 | The other types (number, bool, list, map), type errors, and which value wins. Students follow along: nothing to pay for, nothing to break. |
| 10 min | `2-locals/` | `git diff --no-index 1-variables 2-locals`. Change the naming rule in one line of `locals.tf` and run `plan` again. |
| 5 min | `practice-no-aws/` section 6 | `terraform console`: check `local.name_prefix` before you use it. |
| 15 min | `3-outputs/` | `apply` with `dev.tfvars`, `terraform output`, click `instance_console_url`, then `destroy`. |
| 5 min | `practice-no-aws/` section 7 | A sensitive output, and why `sensitive` does not mean encrypted. |
| 15 min | | Questions, practice tasks below, and "where did `terraform output` read that from?", which leads into the next class on state. |

The EC2 instance is the slowest part of the `3-outputs` apply; talk through `outputs.tf` while it runs.

## What every folder builds

Five resources, all following one naming rule, `<project>-<environment>-<what it is>`:

| Resource | Name in dev |
|---|---|
| `aws_vpc` (`10.0.0.0/16`) | `te-kart-dev-vpc` |
| `aws_subnet` public (`10.0.1.0/24`) | `te-kart-dev-public-subnet` |
| `aws_subnet` private (`10.0.2.0/24`) | `te-kart-dev-private-subnet` |
| `aws_security_group` | `te-kart-dev-sg` |
| `aws_instance` in the private subnet | `te-kart-dev-ec2` |

The instance gets a private IP only. Only the `t3.micro` instance costs money; the VPC, subnets and security group are free.

## Variable, local, output: who decides?

| | Variable | Local | Output |
|---|---|---|---|
| Who decides the value | The person running Terraform | The code itself | Terraform, after apply |
| Ask yourself | Is it different for dev and prod? | Is it built from other values? | What do I need after apply? |
| Written as | `variable "environment" {}` | `locals { name_prefix = ... }` | `output "vpc_id" {}` |
| Used as | `var.environment` | `local.name_prefix` | `terraform output vpc_id` |
| In this demo | `environment`, `instance_type` | `name_prefix` | `vpc_id`, `instance_id`, `instance_private_ip` |

`name_prefix` is a local, not a variable: nobody types it. The code builds it from two variables, `"${var.project}-${var.environment}"`.

## Step by step

Run the commands inside the folder for that step. See exactly what changed between two steps with `git diff --no-index 1-variables 2-locals`.

### Step 0: before

Read [`0-before/main.tf`](0-before/main.tf). `te-kart-dev` is typed 6 times. For prod you copy the file and change every `dev` to `prod`, and miss one.

### Step 1: variables

```bash
cd 1-variables
terraform init
terraform plan
```

`environment` has no default, so Terraform asks:

```text
var.environment
  Which environment to build: dev or prod

  Enter a value:
```

Press Ctrl+C, then give the values from a file:

```bash
terraform plan -var-file="dev.tfvars"
terraform plan -var-file="prod.tfvars"    # same code: names say prod, size is t3.small
```

Validation stops a costly mistake before anything is created:

```bash
terraform plan -var-file="dev.tfvars" -var="instance_type=g5.xlarge"
```

```text
Error: Invalid value for variable
...
Only t3.micro or t3.small are allowed in this course, to keep the bill small.
```

The command line wins over a file:

```bash
terraform plan -var-file="dev.tfvars" -var="instance_type=t3.small"   # plan shows t3.small
```

Now open [`1-variables/main.tf`](1-variables/main.tf): `"${var.project}-${var.environment}"` is typed 6 times. Imagine 100 resources.

### Step 2: locals

[`2-locals/locals.tf`](2-locals/locals.tf):

```hcl
locals {
  name_prefix = "${var.project}-${var.environment}" # "te-kart-dev" or "te-kart-prod"
}
```

In `main.tf`, all 6 copies became `local.name_prefix`:

```hcl
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"

  tags = {
    Name = "${local.name_prefix}-vpc"
  }
}
```

`variables.tf` did not change: locals do not replace variables, they are built from them.

```bash
cd ../2-locals
terraform init
terraform plan -var-file="dev.tfvars"
```

The plan is the same as step 1. Locals change how the code reads, not what it builds. Want names like `dev-te-kart-vpc`? Change one line in `locals.tf`, and every resource follows.

### Step 3: outputs

`main.tf` is the same as step 2. The new file is [`3-outputs/outputs.tf`](3-outputs/outputs.tf).

```bash
cd ../3-outputs
terraform init
terraform apply -var-file="dev.tfvars"
terraform output
terraform output -raw instance_private_ip
```

Before `apply`, the plan already shows outputs built only from variables, such as `name_prefix = "te-kart-dev"`. Values AWS gives out, such as the VPC ID, show `(known after apply)`.

Two outputs in this folder are worth pointing at:

- `instance_console_url` is built from a variable and a resource attribute: `"https://${var.region}.console.aws.amazon.com/ec2/home?region=${var.region}#InstanceDetails:instanceId=${aws_instance.app.id}"`. Click it after apply and the server's page opens in the console. An output does not have to be one attribute copied out.
- `name_prefix` is a local. Any value Terraform knows can be an output.

Check the console: every resource has its `te-kart-dev-...` name and the `Project`, `Environment` and `ManagedBy` tags from `default_tags`.

Clean up with the same var file:

```bash
terraform destroy -var-file="dev.tfvars"
```

## If plan fails with "UnauthorizedOperation ... ec2:DescribeImages"

The `data "aws_ami"` block asks AWS to list images. Some practice accounts block that with a service control policy (`explicit deny in a service control policy` in the error). No code change fixes that: use an account where your IAM user is allowed `ec2:DescribeImages`.

## Practice

1. Add a variable `owner` with no default and add it to `default_tags` as an `Owner` tag. Variable or local? Why?
2. Add a second private subnet, `10.0.3.0/24`, named `<prefix>-private-subnet-2`. Use the local.
3. Make a `staging.tfvars`. What does the plan say, and which block do you change to allow it?
4. Add an output `vpc_cidr` with the value `aws_vpc.main.cidr_block`.
5. Do the "Try on your own" tasks in [`practice-no-aws/README.md`](practice-no-aws/README.md).

State (the `terraform.tfstate` file that `apply` creates, and where `terraform output` reads from) has its own day next.

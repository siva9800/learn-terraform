# Day 3 demo: before and after variables, locals and outputs

You already know what Terraform is, how to write a resource, and how to run `init`, `plan` and `apply`. That code works, but it has problems as soon as a team uses it. This demo shows the same infrastructure written two ways:

| Folder | What it is |
|---|---|
| [`before/`](before/main.tf) | One `main.tf` with every value typed in, the way we wrote it on Day 2 |
| [`after/`](after/) | The same resources using variables, locals and outputs together |
| [`practice-no-aws/`](practice-no-aws/) | Extra practice with no AWS at all: every variable type, which value wins, `sensitive`, the console. Runs in a second, costs nothing. |

## What both folders build

Five resources, all following one naming rule, `<project>-<environment>-<what it is>`:

| Resource | Name in dev |
|---|---|
| `aws_vpc` (`10.0.0.0/16`) | `te-kart-dev-vpc` |
| `aws_subnet` public (`10.0.1.0/24`) | `te-kart-dev-public-subnet` |
| `aws_subnet` private (`10.0.2.0/24`) | `te-kart-dev-private-subnet` |
| `aws_security_group` | `te-kart-dev-sg` |
| `aws_instance` in the private subnet | `te-kart-dev-ec2` |

The instance gets a private IP only. Only the `t3.micro` instance costs money; the VPC, subnets and security group are free.

## Before: what goes wrong

Open [`before/main.tf`](before/main.tf).

| Problem | Where you see it |
|---|---|
| For prod you copy the file and change every `dev` to `prod` | `te-kart-dev` is typed 6 times, and `"dev"` once more in the tags. Miss one and a prod resource is named dev. |
| Nothing stops a costly typo | `instance_type = "t3.micro"` can be changed to `g5.xlarge`, a GPU machine billed every hour. |
| After apply you open the console | The code never prints the VPC ID or the server's IP. |

## After: the same resources, fixed

```text
after/
  versions.tf     terraform {} block (same as before)
  providers.tf    region and default_tags from variables
  variables.tf    INPUTS: region, project, environment, instance_type, with validation
  dev.tfvars      the values for dev
  prod.tfvars     the values for prod
  main.tf         WORKED OUT: a locals block with name_prefix, right above
                  the same five resources, which use var. and local.
  outputs.tf      WHAT YOU GET BACK: vpc_id, instance_id, instance_private_ip,
                  instance_console_url, name_prefix
```

Terraform reads every `.tf` file in the folder as one configuration, so the split is only for people.

| | Variable | Local | Output |
|---|---|---|---|
| Who decides the value | The person running Terraform | The code itself | Terraform, after apply |
| Ask yourself | Is it different for dev and prod? | Is it built from other values? | What do I need after apply? |
| Written as | `variable "environment" {}` | `locals { name_prefix = ... }` | `output "vpc_id" {}` |
| Used as | `var.environment` | `local.name_prefix` | `terraform output vpc_id` |
| In this demo | `environment`, `instance_type` | `name_prefix` | `vpc_id`, `instance_console_url`, ... |

`name_prefix` is a local, not a variable: nobody types it. The code builds it from two variables.

The same resource, before and after:

```hcl
# before/main.tf
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
  tags = {
    Name = "te-kart-dev-vpc"
  }
}

# after/main.tf
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
  tags = {
    Name = "${local.name_prefix}-vpc"
  }
}
```

See every change at once:

```bash
git diff --no-index before/main.tf after/main.tf
```

## Run the after folder

```bash
cd after
terraform init
```

### 1. Variables: Terraform asks for a required value

```bash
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

### 2. Validation stops a costly mistake before anything is created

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

### 3. Locals: change the naming rule in one place

In the `locals` block at the top of [`after/main.tf`](after/main.tf), change

```hcl
name_prefix = "${var.project}-${var.environment}"
```

to

```hcl
name_prefix = "${var.environment}-${var.project}"
```

and run `terraform plan -var-file="dev.tfvars"` again. All five names become `dev-te-kart-...`. In `before/` you would edit 6 lines. Put the line back.

### 4. Outputs: apply and read what was built

```bash
terraform apply -var-file="dev.tfvars"
terraform output
terraform output -raw instance_private_ip
```

Before `apply`, the plan already shows outputs built only from variables, such as `name_prefix = "te-kart-dev"`. Values AWS gives out, such as the VPC ID, show `(known after apply)`.

Two outputs are worth pointing at:

- `instance_console_url` is built from a variable and a resource attribute. Click it after apply and the server's page opens in the console. An output does not have to be one attribute copied out.
- `name_prefix` is a local. Any value Terraform knows can be an output.

Check the console: every resource has its `te-kart-dev-...` name and the `Project`, `Environment` and `ManagedBy` tags from `default_tags`.

Clean up with the same var file:

```bash
terraform destroy -var-file="dev.tfvars"
```

## Class plan (about 90 minutes)

| Time | Where | What to show |
|---|---|---|
| 10 min | `before/` | Ask: "Your manager wants the same setup for prod. What do you change?" Count the `te-kart-dev`s together, and point at `t3.micro` and the missing IDs. |
| 10 min | `after/` file list | Walk through the files: inputs, then `main.tf` (the `locals` block, then the resources that use it), then what you get back. Show `git diff --no-index before/main.tf after/main.tf`. |
| 20 min | `after/` sections 1 and 2 | The prompt, `dev.tfvars` vs `prod.tfvars`, the `g5.xlarge` error, `-var` wins. |
| 15 min | `practice-no-aws/` sections 1 to 5 | The other types (number, bool, list, map), type errors, and which value wins. Students follow along with nothing to pay for. |
| 5 min | `after/` section 3 | Change the naming rule in one line. |
| 15 min | `after/` section 4 | `apply`, `terraform output`, click `instance_console_url`, `destroy`. Talk through `outputs.tf` while the EC2 instance starts. |
| 15 min | | Questions, practice tasks below, and "where did `terraform output` read that from?", which leads into the next class on state. |

## If plan fails with "UnauthorizedOperation ... ec2:DescribeImages"

The `data "aws_ami"` block asks AWS to list images. Some practice accounts block that with a service control policy (`explicit deny in a service control policy` in the error). No code change fixes that: use an account where your IAM user is allowed `ec2:DescribeImages`.

## Practice

1. Add a variable `owner` with no default and add it to `default_tags` as an `Owner` tag. Variable or local? Why?
2. Add a second private subnet, `10.0.3.0/24`, named `<prefix>-private-subnet-2`. Use the local.
3. Make a `staging.tfvars`. What does the plan say, and which block do you change to allow it?
4. Add an output `vpc_cidr` with the value `aws_vpc.main.cidr_block`.
5. Do the "Try on your own" tasks in [`practice-no-aws/README.md`](practice-no-aws/README.md).

State (the `terraform.tfstate` file that `apply` creates, and where `terraform output` reads from) has its own day next.

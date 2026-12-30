# Day 3 demo: variables, locals and outputs, one step at a time

You already know what Terraform is, how to write a resource, and how to run `init`, `plan` and `apply`. That code works, but it has problems as soon as a team uses it. This demo fixes them one concept at a time. Each folder is complete on its own and changes **one thing** from the folder before it.

| Folder | Adds | The question it answers |
|---|---|---|
| [`0-before/`](0-before/main.tf) | Nothing: every value typed in | What goes wrong with typed-in values? |
| [`1-variables/`](1-variables/) | `variables.tf`, `dev.tfvars`, `prod.tfvars` | How do I give different values for dev and prod? |
| [`2-locals/`](2-locals/) | `locals.tf` | How do I stop typing the same thing again and again? |
| [`3-outputs/`](3-outputs/) | `outputs.tf` | How do I see the IDs and the server's IP after apply, without the console? |

## What every folder builds

The te-kart network and one app server, with a name for every piece:

```mermaid
flowchart TB
    NET["Internet"] <--> IGW["te-kart-dev-igw<br/>internet gateway"]
    subgraph VPC["te-kart-dev-vpc  10.0.0.0/16"]
        RT["te-kart-dev-public-rt<br/>0.0.0.0/0 to the gateway"]
        subgraph PUB["te-kart-dev-public-subnet  10.0.1.0/24"]
            P["(empty for now)"]
        end
        subgraph PRIV["te-kart-dev-private-subnet  10.0.2.0/24"]
            EC2["te-kart-dev-ec2<br/>private IP only<br/>security group te-kart-dev-sg"]
        end
    end
    IGW --- RT
    RT --- PUB
```

| Resource | Name in dev | Why it is there |
|---|---|---|
| `aws_vpc` | `te-kart-dev-vpc` | Our own private network |
| `aws_subnet` (public) | `te-kart-dev-public-subnet` | Has a route to the internet gateway |
| `aws_subnet` (private) | `te-kart-dev-private-subnet` | No route to the internet: nothing outside the VPC can reach it |
| `aws_internet_gateway` | `te-kart-dev-igw` | The VPC's door to the internet |
| `aws_route_table` + association | `te-kart-dev-public-rt` | Sends internet traffic from the public subnet to the gateway |
| `aws_security_group` + 2 rules | `te-kart-dev-sg` | Lets port 80 in from inside the VPC only |
| `aws_instance` | `te-kart-dev-ec2` | The app server, in the **private** subnet |

The server has no public IP and no route to the internet, so you cannot open it in a browser or SSH to it from your laptop. That is the point of a private subnet. Ways in, such as a bastion host or AWS Systems Manager, come later in the course. Giving private servers internet access needs a NAT gateway, which is billed by the hour, so this demo leaves it out.

Cost: the VPC, subnets, internet gateway, route table and security group are free. Only the `t3.micro` instance costs money while it exists.

## The three questions

| | Variable | Local | Output |
|---|---|---|---|
| Ask yourself | Would this value be different for dev and prod? | Is it built from other values, or a fixed value used in many places? | What do I need to see after apply? |
| Who decides the value | The person running Terraform | The code itself | Terraform, after apply |
| Written in | `variable "x" {}` | `locals { x = ... }` | `output "x" {}` |
| Used as | `var.x` | `local.x` | `terraform output x` |
| In this demo | `environment`, `instance_type`, `vpc_cidr`, subnet CIDRs | `name_prefix`, `app_port` | `vpc_id`, `instance_private_ip` |
| Coffee shop | The order form you fill in | The label the barista writes once and sticks on everything | The receipt |

Two examples people get wrong:

- **`name_prefix` is a local, not a variable.** Nobody types it. The code builds it from two variables: `"${var.project}-${var.environment}"`.
- **Port 80 is a local, not a variable.** It is the same in dev and prod, and nobody should change it per run. It is typed twice in step 1, so step 2 names it once.

## Step by step

Run the commands inside the folder for that step. See exactly what changed between two steps with:

```bash
git diff --no-index 1-variables 2-locals
```

### Step 0: before

Read [`0-before/main.tf`](0-before/main.tf). `te-kart-dev` is typed 8 times, the network ranges are fixed, and `80` is typed twice. For prod you would copy the file, change every `dev` to `prod` and every `10.0` to `10.1`, and miss one.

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

The `description` you write is what your teammate sees. Press Ctrl+C, then give the values from a file:

```bash
terraform plan -var-file="dev.tfvars"
terraform plan -var-file="prod.tfvars"   # same code: names say prod, VPC is 10.1.0.0/16, size is t3.small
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

Now open [`1-variables/main.tf`](1-variables/main.tf) and count: `"${var.project}-${var.environment}"` is typed 8 times, and `80` twice. The values come from outside now, but the same expression is everywhere. Imagine 100 resources. That is the next problem.

### Step 2: locals

Open [`2-locals/locals.tf`](2-locals/locals.tf):

```hcl
locals {
  name_prefix = "${var.project}-${var.environment}" # "te-kart-dev" or "te-kart-prod"
  app_port    = 80
}
```

In `main.tf`, all 8 copies became `local.name_prefix`, and both `80`s became `local.app_port`:

```hcl
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true

  tags = {
    Name = "${local.name_prefix}-vpc"
  }
}
```

`variables.tf` did not change at all: locals do not replace variables, they are built from them.

```bash
cd ../2-locals
terraform init
terraform plan -var-file="dev.tfvars"
```

The plan is the same as step 1. Locals change how the code reads, not what it builds. The naming rule now lives in one place: want `dev-te-kart-vpc` instead? Change one line in `locals.tf`, and every resource follows.

### Step 3: outputs

`main.tf` is the same as step 2. The new file is [`3-outputs/outputs.tf`](3-outputs/outputs.tf).

```bash
cd ../3-outputs
terraform init
terraform plan -var-file="dev.tfvars"     # outputs show "(known after apply)": AWS has not assigned the IDs yet
terraform apply -var-file="dev.tfvars"
terraform output
terraform output -raw instance_private_ip
```

Check in the console: the VPC, both subnets, the gateway, the route table, the security group and the instance all carry their `te-kart-dev-...` names, and every one has the `Project`, `Environment` and `ManagedBy` tags from `default_tags`. The instance shows a private IP from `10.0.2.0/24` and no public IP.

Clean up with the same var file you applied with:

```bash
terraform destroy -var-file="dev.tfvars"
```

## If plan fails with "UnauthorizedOperation"

The two `data` blocks ask AWS to list images and availability zones. Some practice and sandbox accounts block those calls with a service control policy. Read the error: `explicit deny in a service control policy` means the account's rules forbid it, and no change to your code can fix that. Use an account where your IAM user is allowed `ec2:DescribeImages` and `ec2:DescribeAvailabilityZones`.

## Practice

1. Add a variable `owner` with no default and add it to `default_tags` as an `Owner` tag. Variable or local? Why?
2. Add a second private subnet, `10.0.3.0/24`, named `te-kart-dev-private-subnet-2`. How many places did you type the prefix? (One, if you used the local.)
3. Make a `staging.tfvars`. What does `terraform plan -var-file="staging.tfvars"` say, and which block do you change to allow it?
4. Add an output `vpc_cidr` that shows the VPC's range. Do you read it from `var.vpc_cidr` or from `aws_vpc.main.cidr_block`? Both work; which tells the truth about what was built?

State (the `terraform.tfstate` file that `apply` creates, and where `terraform output` reads from) has its own day next.

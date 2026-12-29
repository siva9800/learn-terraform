# Day 3 demo: variables, locals and outputs, one step at a time

You already know what Terraform is, how to write a resource, and how to run `init`, `plan` and `apply`. That code works, but it has problems as soon as a team uses it. This demo fixes them one concept at a time. Each folder is complete on its own and changes **one thing** from the folder before it.

| Folder | Adds | The question it answers |
|---|---|---|
| [`0-before/`](0-before/main.tf) | Nothing: every value typed in | What goes wrong with typed-in values? |
| [`1-variables/`](1-variables/) | `variables.tf`, `dev.tfvars`, `prod.tfvars` | How do I give different values for dev and prod? |
| [`2-locals/`](2-locals/) | `locals.tf` | How do I stop typing the same thing again and again? |
| [`3-outputs/`](3-outputs/) | `outputs.tf` | How do I see the IP and names after apply, without the console? |

Every folder builds the same small website:

```mermaid
flowchart LR
    U["Browser"] -->|"HTTP, port 80"| SG["Security group<br/>te-kart-dev-web-sg"]
    SG --> EC2["EC2 web server, t3.micro<br/>nginx page: te-kart-dev web server"]
    S3["S3 bucket<br/>te-kart-dev-assets-yourcode"]
```

Five resources: a security group with one inbound rule (port 80) and one outbound rule, an EC2 instance that installs nginx at first boot, and an empty S3 bucket. It needs your region's default VPC, which every AWS account has unless someone deleted it.

## The three questions

| | Variable | Local | Output |
|---|---|---|---|
| Ask yourself | Would this value be different for dev and prod, or for another person? | Is it built from other values, or a fixed value used in many places? | What do I need to see after apply? |
| Who decides the value | The person running Terraform | The code itself | Terraform, after apply |
| Written in | `variable "x" {}` | `locals { x = ... }` | `output "x" {}` |
| Used as | `var.x` | `local.x` | `terraform output x` |
| In this demo | `environment`, `instance_type`, `bucket_suffix` | `name_prefix`, `web_port` | `website_url`, `bucket_name` |
| Coffee shop | The order form you fill in | The label the barista writes once and sticks on everything | The receipt |

Two examples from the demo that people get wrong:

- **Port 80 is a local, not a variable.** It is the same in dev and prod, and nobody should change it per run. It is typed twice in step 1, so step 2 names it once.
- **`name_prefix` is a local, not a variable.** Nobody types it. The code builds it from two variables: `"${var.project}-${var.environment}"`.

## Step by step

Run the commands inside the folder for that step. See exactly what changed between two steps with:

```bash
git diff --no-index 1-variables 2-locals
```

### Step 0: before

Read [`0-before/main.tf`](0-before/main.tf). `te-kart-dev` is typed six times and `80` twice. For prod you would copy the file and change every `dev` to `prod`, and miss one.

### Step 1: variables

```bash
cd 1-variables
terraform init
terraform plan
```

`environment` and `bucket_suffix` have no default, so Terraform asks:

```text
var.bucket_suffix
  Your own short code (your initials and a few digits) so your bucket name does not clash with anyone else's

  Enter a value:
```

The `description` you write is what your teammate sees. Press Ctrl+C, then give the values from a file:

```bash
cp my.auto.tfvars.example my.auto.tfvars   # put your own bucket_suffix in it; it loads automatically
terraform plan -var-file="dev.tfvars"
terraform plan -var-file="prod.tfvars"     # same code: names say prod, size is t3.small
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

Now open [`1-variables/main.tf`](1-variables/main.tf) and count: `"${var.project}-${var.environment}"` is typed six times, and `80` twice. The values come from outside now, but the same expression is still everywhere. That is the next problem.

### Step 2: locals

Open [`2-locals/locals.tf`](2-locals/locals.tf):

```hcl
locals {
  name_prefix = "${var.project}-${var.environment}" # "te-kart-dev" or "te-kart-prod"
  web_port    = 80
}
```

In `main.tf`, all six copies became `local.name_prefix`, and both `80`s became `local.web_port`. `variables.tf` did not change at all: locals do not replace variables, they are built from them.

```bash
cd ../2-locals
terraform init
cp ../1-variables/my.auto.tfvars .
terraform plan -var-file="dev.tfvars"
```

The plan is the same as step 1. Locals change how the code reads, not what it builds. Want names like `dev-te-kart` instead? Change one line in `locals.tf`.

### Step 3: outputs

`main.tf` is the same as step 2. The new file is [`3-outputs/outputs.tf`](3-outputs/outputs.tf).

```bash
cd ../3-outputs
terraform init
cp ../1-variables/my.auto.tfvars .
terraform plan -var-file="dev.tfvars"      # outputs show "(known after apply)": AWS has not assigned them yet
terraform apply -var-file="dev.tfvars"
terraform output
terraform output -raw website_url
```

Give the server a minute or two to install nginx, then open the URL. The page says `te-kart-dev web server`. In the EC2 console, check the tags: `Project`, `Environment` and `ManagedBy` came from `default_tags` in `providers.tf`, and `Name` came from `local.name_prefix`.

Clean up with the same var file you applied with:

```bash
terraform destroy -var-file="dev.tfvars"
```

The EC2 instance and its public IPv4 address cost money for every hour they exist, so destroy when you finish.

## If plan fails with "UnauthorizedOperation ... ec2:DescribeImages"

The `data "aws_ami"` block asks AWS to list images. Some practice and sandbox accounts block that with a service control policy. Read the error: `explicit deny in a service control policy` means the account's rules forbid it, and no change to your code can fix that. Use an account where your IAM user is allowed `ec2:DescribeImages`. For a quick test only, you can replace `data.aws_ami.amazon_linux.id` with an AMI ID copied from the EC2 console for your region. AMI IDs differ per region and go out of date, which is why the data block is the right way.

## Practice

1. In `3-outputs`, add a variable `owner` with no default and add it to `default_tags` as an `Owner` tag. Variable or local? Why?
2. Add a local `bucket_name` for `"${local.name_prefix}-assets-${var.bucket_suffix}"`, use it in the bucket, and add an output for it. Can a local use another local?
3. Make a `staging.tfvars`. What does `terraform plan -var-file="staging.tfvars"` say, and which block do you change to allow it?
4. Change `web_port` to `8080`. The page stops loading. Why? (Hint: which program on the server still listens on 80?)

State (the `terraform.tfstate` file that `apply` creates, and where `terraform output` reads from) has its own day next.

# Day 3 demo: variables, outputs and locals

You already know what Terraform is, how it works, how to write a resource, and how to run `init`, `plan` and `apply`. That code works, but it has problems the moment a team uses it. This demo shows those problems first, then fixes them one by one.

| Folder | What it is |
|---|---|
| [`before/`](before/main.tf) | The Day 2 code with every value typed into the file. The comments at the top list five problems. |
| [`after/`](after/) | The same EC2 instance and S3 bucket, with the fixed values moved into variables, locals and outputs. |

Both folders create the same two things: one `t3.micro` EC2 instance and one empty S3 bucket.

## The five problems and what fixes each

| # | Problem in `before/` | Fix in `after/` | File |
|---|---|---|---|
| 1 | Same code for dev and prod means copying the file | Input variables plus one `.tfvars` file per environment | `variables.tf`, `dev.tfvars`, `prod.tfvars` |
| 2 | Nothing stops a costly typo like a GPU instance | A `validation` block on `instance_type` | `variables.tf` |
| 3 | `te-kart`, `dev` and the tags typed many times | `locals` for the name prefix and the tags, used by `default_tags` | `locals.tf`, `providers.tf` |
| 4 | After apply you open the console to find the IP | `output` blocks | `outputs.tf` |
| 5 | Two people running the same code clash on the bucket name | A required `bucket_suffix` variable with no default | `variables.tf` |

## Files in `after/`

Terraform reads every `.tf` file in the folder as one configuration. The split is only for people.

```
after/
  versions.tf             terraform block (same as Day 2)
  providers.tf            provider "aws", region and default_tags from variables and locals
  variables.tf            the inputs, with descriptions and validation
  locals.tf               name_prefix and common_tags, worked out once
  main.tf                 data "aws_ami", aws_instance, aws_s3_bucket
  outputs.tf              instance_id, public_ip, bucket_name, ami_id
  dev.tfvars              environment = "dev",  instance_type = "t3.micro"
  prod.tfvars             environment = "prod", instance_type = "t3.small"
  my.auto.tfvars.example  copy to my.auto.tfvars and put your own bucket_suffix in it
```

## Run it

Run every command inside the `after/` folder.

```bash
cd day03-variables-outputs-locals/demo/after
terraform init
terraform fmt
terraform validate
```

**1. Required variables: Terraform asks.** `environment` and `bucket_suffix` have no default, so a plain plan stops and asks:

```bash
terraform plan
```

```text
var.bucket_suffix
  Your own short code (your initials and a few digits) so your bucket name does not clash with anyone else's

  Enter a value:
```

The `description` you write is what your teammate sees here. Press Ctrl+C to stop.

**2. Values from a file, per environment.** A custom `.tfvars` file is not loaded on its own, so name it with `-var-file`:

```bash
terraform plan -var-file="dev.tfvars"
terraform plan -var-file="prod.tfvars"
```

Compare the two plans: same code, but the names (`te-kart-dev-web` and `te-kart-prod-web`) and the instance size change.

**3. Stop being asked for your suffix.** Copy the example file. Files ending in `.auto.tfvars` load automatically, and the repo's `.gitignore` keeps them out of Git:

```bash
cp my.auto.tfvars.example my.auto.tfvars   # then edit bucket_suffix to your own
terraform plan -var-file="dev.tfvars"
```

**4. Validation blocks a costly mistake.**

```bash
terraform plan -var-file="dev.tfvars" -var="instance_type=g5.xlarge"
```

```text
Error: Invalid value for variable

  on variables.tf line 33:
  33: variable "instance_type" {
    ├────────────────
    │ var.instance_type is "g5.xlarge"

Only t3.micro or t3.small are allowed in this course, to keep the bill small.
```

Nothing was created: `plan` never creates anything, and this one stopped with an error.

**5. The command line wins.** `-var` beats a value from a `.tfvars` file:

```bash
terraform plan -var-file="dev.tfvars" -var="instance_type=t3.small"
```

The plan shows `t3.small`, even though `dev.tfvars` says `t3.micro`. The full order of who wins is in the [Day 3 notes](../notes.md#providing-values-and-which-one-wins-precedence).

**6. Build dev and read the outputs.**

```bash
terraform apply -var-file="dev.tfvars"
terraform output                 # all outputs
terraform output -raw public_ip  # just the value, handy in scripts
```

Open the EC2 console and check the tags on the instance: `Project`, `Environment` and `ManagedBy` came from `local.common_tags` through `default_tags`, and `Name` came from `local.name_prefix`.

**7. Clean up.** Destroy with the same var file you applied with:

```bash
terraform destroy -var-file="dev.tfvars"
```

## Variable, local or output?

| | Variable | Local | Output |
|---|---|---|---|
| Use it as | `var.name` | `local.name` | `terraform output name` |
| Who sets it | Whoever runs Terraform (tfvars, `-var`, prompt) | The code itself | Terraform, after apply |
| In the coffee shop | The order form you fill in | The label the barista writes once | The receipt |
| In this demo | `environment`, `instance_type`, `bucket_suffix` | `name_prefix`, `common_tags` | `public_ip`, `bucket_name` |

Rule of thumb: if the value comes from outside, make it a variable. If you work it out from other values, make it a local.

## If plan fails with "UnauthorizedOperation ... ec2:DescribeImages"

The `data "aws_ami"` block asks AWS to list images. Some practice and sandbox accounts block that with a service control policy. Read the error: `explicit deny in a service control policy` means the account's rules forbid it, and no change to your code can fix that. Use an account where your IAM user is allowed `ec2:DescribeImages`, or, for a quick test only, replace `data.aws_ami.amazon_linux.id` with an AMI ID copied from the EC2 console for your region. AMI IDs differ per region and go out of date, which is why the data block is the right way.

## Practice

1. Add a variable `owner` (a string with no default) and send it into `local.common_tags` as an `Owner` tag. Run a plan and check that both resources get it.
2. Add an output `instance_arn` with the value `aws_instance.web.arn`.
3. Make a `staging.tfvars`. What does `terraform plan -var-file="staging.tfvars"` say, and which block do you change to allow it?
4. Why is `bucket_suffix` a variable and `name_prefix` a local? Answer in one line each.

State (the `terraform.tfstate` file that `apply` creates, and where outputs are read from) has its own day next.

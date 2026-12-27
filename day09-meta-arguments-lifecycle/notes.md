# Day 9 - Meta-Arguments and Lifecycle

> **Goal:** learn the special "meta-arguments" that work on any resource - `depends_on`, `provider`, and the powerful `lifecycle` block - so you can control exactly HOW Terraform creates, replaces, and protects your infrastructure. This is how you get zero-downtime swaps and how you stop a careless command from deleting your production database.

> **Interactive demo:** [Lifecycle animation](https://siva9800.github.io/devops-animations/terraform/lifecycle.html) - watch create_before_destroy build the new resource before removing the old one.

---

## What problem does this solve?

By default Terraform is smart but stubborn. It works out the order to build things, it insists your real infrastructure match your code exactly, and when it decides a resource must be replaced it destroys the old one first, then creates the new one. That default order means a moment of downtime.

Most of the time the defaults are fine. But sometimes you need to override them:

- "Build the replacement server *before* you kill the old one, so users never see an outage."
- "Whatever you do, do NOT delete this database."
- "Stop trying to reset this tag - a different team manages it, leave it alone."
- "This resource has no obvious link to that one, but it genuinely must be created after it."

**Meta-arguments** are the controls for exactly these situations. They are special arguments that Terraform understands on *any* resource, no matter the type.

---

## Learning Objectives

By the end of Day 9 you will be able to:
- List the meta-arguments that work on any resource and say what each is for.
- Use `depends_on` for explicit ordering - and know why it is a last resort.
- Use every argument in the `lifecycle` block: `create_before_destroy`, `prevent_destroy`, `ignore_changes`, `replace_triggered_by`, `precondition`, and `postcondition`.
- Explain why `prevent_destroy` (and other lifecycle settings) cannot come from a variable, and what `prevent_destroy` does NOT protect against.
- Spot the AMI replacement trap and stop a new AMI from replacing a running server.
- Force one resource to be recreated with `terraform apply -replace=` (the modern replacement for the deprecated `taint`).
- Point a single resource at an aliased provider, or (AWS provider v6) give it its own `region`.
- Run one-off operations with Terraform **actions** (1.14+) instead of `null_resource` hacks.

---

## The meta-arguments at a glance

These arguments are not specific to `aws_instance` or any one type. They are built into Terraform's resource grammar, so you can drop them onto any `resource` block.

| Meta-argument | What it controls | Covered |
|---|---|---|
| `count` | Make N copies of a resource by index | Day 7 (recap) |
| `for_each` | Make one copy per item in a map/set | Day 7 (recap) |
| `depends_on` | Force an explicit ordering Terraform cannot infer | Today (deeper) |
| `provider` | Pick which (aliased) provider builds this resource | Today |
| `lifecycle` | Control how the resource is created, replaced, and protected | Today (main focus) |

We covered `count` and `for_each` on Day 7. Today is about the other three, with the `lifecycle` block as the star.

---

## Real-world analogies

Three quick pictures that will make the whole lesson stick:

- **create_before_destroy = building the new bridge first.** You do not demolish the old bridge and *then* start building the new one - traffic would be stuck for months. You build the new bridge alongside the old one, switch traffic over, and only then tear the old one down. Nobody ever loses their crossing.
- **prevent_destroy = a "DO NOT DELETE" lock on the filing cabinet.** The cabinet holding the tax records has a physical lock and a big red sticker. Even if someone walks past with a "clear out the office" order, they physically cannot throw it away. They have to deliberately remove the lock first.
- **ignore_changes = "do not repaint the wall just because someone hung a picture."** You painted the wall white. A colleague hangs a small picture on it. You do not repaint the entire wall to "fix" the change - the picture is fine, leave it. Terraform, left alone, *would* repaint. `ignore_changes` tells it not to.

---

## depends_on: explicit ordering (a last resort)

We met `depends_on` briefly on Day 2. Here is the deeper story.

Terraform normally works out ordering *implicitly*. If resource B mentions resource A - for example `subnet_id = aws_subnet.a.id` - Terraform sees the reference and knows A must exist first. This is an **implicit dependency**, and it is the way you want ordering to happen 95% of the time. Prefer it.

Sometimes, though, the dependency is real but *hidden* - there is no attribute that links the two resources, so Terraform cannot see it. The classic case is IAM. An instance uses an IAM role through an instance profile, and the role only actually *works* once its policy is attached. But the instance references the profile, not the policy - so Terraform does not know the policy attachment must finish first. The instance can boot before its permissions land, and calls fail.

```hcl
resource "aws_iam_role" "app" {
  name               = "app-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy_attachment" "app_s3" {
  role       = aws_iam_role.app.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

resource "aws_iam_instance_profile" "app" {
  name = "app-profile"
  role = aws_iam_role.app.name
}

resource "aws_instance" "app" {
  ami                  = data.aws_ami.amazon_linux.id
  instance_type        = "t3.micro"
  iam_instance_profile = aws_iam_instance_profile.app.name

  # The instance references the PROFILE, not the policy attachment.
  # Without this line Terraform might launch the instance before the
  # S3 permission is attached, so early code on the box gets AccessDenied.
  depends_on = [aws_iam_role_policy_attachment.app_s3]
}
```

`depends_on` takes a **list of resources** (not attributes) and simply says "finish all of these before you touch me."

> **Rule:** reach for `depends_on` only when there is no attribute you can reference to create an implicit dependency. Overusing it makes graphs slower and hides real relationships. Implicit first, explicit only as a last resort.

---

## The lifecycle block

The `lifecycle` block is a nested block inside a resource. It changes how Terraform creates, replaces, and protects that resource.

```hcl
resource "aws_instance" "example" {
  # ... normal arguments ...

  lifecycle {
    # settings go here
  }
}
```

| Argument | What it does | Value type |
|---|---|---|
| `create_before_destroy` | On replacement, create the new resource before destroying the old one | bool literal |
| `prevent_destroy` | Make any plan that would destroy this resource fail | bool literal |
| `ignore_changes` | Stop noticing drift on the listed attributes (or `all`) | list of attribute names, or `all` |
| `replace_triggered_by` | Force replacement when the referenced resource/attribute changes | list of references |
| `precondition` | Assert a condition BEFORE the resource is used (checked at plan/apply) | block |
| `postcondition` | Assert a condition AFTER the resource is known (checked at plan/apply) | block |
| `action_trigger` | Run a provider action when this resource is created/updated/destroyed (Terraform 1.14+) | block |

> **Critical accuracy - literal values only:** the values for `create_before_destroy`, `prevent_destroy`, and `ignore_changes` must be **literal** values written directly in the code. You **cannot** set them from a variable, a local, or any expression. Terraform processes the lifecycle block very early, before it evaluates expressions, so `prevent_destroy = var.protect` is rejected. This is still true **as of Terraform 1.17**: on 1.17.3, `terraform validate` stops with `Error: Variables not allowed` ... `Variables may not be used here.` Rules like this can change in future releases, so check the lifecycle docs for your version.

### create_before_destroy = true

By default, when Terraform must replace a resource, it **destroys the old one, then creates the new one**. For a server, that is a gap with no server - downtime.

`create_before_destroy = true` flips the order: **create the new one first, then destroy the old one.** This is the "build the new bridge first" behaviour and it is the foundation of zero-downtime replacements.

```mermaid
flowchart TB
    subgraph D["Default (destroy first) - has downtime"]
        d1["Destroy OLD instance"] --> d2["... gap, no server ..."] --> d3["Create NEW instance"]
    end
    subgraph C["create_before_destroy = true - no downtime"]
        c1["Create NEW instance"] --> c2["Old + New both alive"] --> c3["Destroy OLD instance"]
    end
    style d2 fill:#ffebee,stroke:#c62828
    style c2 fill:#e8f5e9,stroke:#2e7d32
```

Use it whenever a replacement would otherwise cause an outage: launch configurations / launch templates behind an autoscaling group, instances behind a load balancer, or anything where "gap with nothing there" is unacceptable.

```hcl
resource "aws_instance" "web" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro"

  lifecycle {
    create_before_destroy = true
  }
}
```

> **Watch-out:** two versions exist at once for a moment, so names and other uniquely-constrained values can collide. That is why AWS launch templates often use a `name_prefix` instead of a fixed `name` - so the new copy can get a unique name while the old one still lives.

### prevent_destroy = true

This is the "DO NOT DELETE" lock. When set, **a plan that would destroy this resource fails** with an error, as long as the resource block (with its `prevent_destroy = true`) is still in your code. That covers `terraform destroy` and any change that would force a replacement. Terraform refuses to proceed.

```hcl
resource "aws_db_instance" "prod" {
  identifier        = "prod-primary"
  engine            = "postgres"
  instance_class    = "db.t3.medium"
  allocated_storage = 100

  username                    = "dbadmin"
  manage_master_user_password = true # RDS creates the password and keeps it in AWS Secrets Manager

  # When this database is finally deleted, AWS takes one last snapshot with this name.
  final_snapshot_identifier = "prod-primary-final"

  lifecycle {
    prevent_destroy = true # a hard safety catch for production data
  }
}
```

The extra lines are what RDS needs to actually build and later delete a database: a master `username`, a password (`manage_master_user_password = true` lets RDS generate one and store it in Secrets Manager, so no password sits in your code), and a `final_snapshot_identifier`. Without that last one, and without `skip_final_snapshot = true`, AWS refuses to delete the database at all. For a throwaway lab database you would write `skip_final_snapshot = true` instead; for production you want the snapshot.

Now `terraform destroy` on this project stops instead of wiping the database. Here is the real error from Terraform 1.17.3 (captured with a mocked AWS provider in `terraform test`, so no database was created; `destroy` and a forced replacement give the same message):

```
Error: Instance cannot be destroyed
...
Resource aws_db_instance.prod has lifecycle.prevent_destroy set, but the plan
calls for this resource to be destroyed. To avoid this error and continue
with the plan, either disable lifecycle.prevent_destroy or reduce the scope
of the plan using the -target option.
```

To delete it on purpose, change the line to `prevent_destroy = false`, apply, and only then destroy: a deliberate two-step, like taking the lock off the cabinet before you throw it away.

> **The big hole in this lock:** `prevent_destroy` lives *inside* the resource block. If someone deletes the **whole resource block** from the code, the lock goes with it. Terraform now sees a resource in state that is no longer in the code, and plans to **destroy** it, with no error. The official docs say it plainly: "This rule doesn't prevent Terraform from destroying a resource if you remove its configuration." So `prevent_destroy` protects against `terraform destroy` and forced replacements, not against someone deleting the block. Protect production further with code review on every plan, backups and snapshots, and the cloud's own deletion protection (for RDS, `deletion_protection = true`, which makes AWS itself refuse the delete).

> Remember the literal-value rule: `prevent_destroy = var.is_prod` will not work. If you need it conditional, the usual pattern is to keep protected production resources in a separate configuration where it is always `true`.

### ignore_changes = [ ... ]

Sometimes something *outside* Terraform legitimately changes an attribute, and you do not want Terraform to keep "correcting" it back on every apply - that is a fight you will lose forever.

Classic examples:
- An autoscaling group's `desired_capacity` is adjusted by AWS autoscaling based on load. Terraform would keep resetting it.
- A `tags` value is managed by a separate governance tool.

```hcl
resource "aws_instance" "web" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro"

  tags = {
    Name = "web"
  }

  lifecycle {
    # "Do not repaint the wall because someone hung a picture."
    ignore_changes = [
      tags["LastPatched"], # a monitoring tool writes this tag
    ]
  }
}
```

You can ignore whole attributes (`ignore_changes = [ami]`) or specific map keys (`tags["LastPatched"]`). To ignore *everything* after creation - "create it once, then never touch it again" - use the special keyword:

```hcl
  lifecycle {
    ignore_changes = all
  }
```

Note `all` is a bare keyword, not a string and not in a list.

### The AMI replacement trap (and two fixes)

Day 1 warned you about this. Every example in this course looks up the AMI with `data "aws_ami"` and `most_recent = true`. That lookup returns whatever image is newest **today**. When Amazon publishes a newer Amazon Linux image, the next `terraform plan` gets a different AMI ID. The `ami` argument of `aws_instance` cannot change in place, so Terraform plans to **replace the server**, even though you did not touch your code.

Analogy: you asked the bakery for "today's bread". Tomorrow "today's bread" is a different loaf, and Terraform, being literal, wants to throw yesterday's loaf away and fetch the new one.

On a lab server that is harmless. On a server with data on its disk, or with users connected, it is an outage you did not plan. Pick one of these fixes:

**Fix 1: ignore AMI changes on a running server.**

```hcl
resource "aws_instance" "web" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro"

  lifecycle {
    ignore_changes = [ami] # a newer AMI alone will not replace this server
  }
}
```

New servers still get the newest image. An existing server keeps the image it was built with until you decide to move it, for example with `terraform apply -replace="aws_instance.web"` (covered below) during a maintenance window.

**Fix 2: pin the AMI ID and change it on purpose.**

```hcl
variable "web_ami_id" {
  type        = string
  description = "AMI for the web servers. Change this on purpose to upgrade."
}

resource "aws_instance" "web" {
  ami           = var.web_ami_id
  instance_type = "t3.micro"
}
```

The AMI only changes when someone edits the value, and that edit goes through code review like any other change. Remember that AMI IDs are per region (Day 1), so each region needs its own value.

Either way, the rule is the same: **an upgrade of the operating system image should be a decision, not a surprise in Monday's plan.**

### replace_triggered_by (Terraform 1.2+)

Force this resource to be **replaced** whenever some other resource or attribute changes - even if this resource's own arguments did not change. Useful when a downstream resource must be rebuilt because an upstream one was.

```hcl
resource "aws_instance" "app" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro"

  lifecycle {
    # Rebuild this instance whenever the launch-config version changes.
    replace_triggered_by = [
      aws_launch_template.app.latest_version,
    ]
  }
}
```

It takes a list of references to resources or their attributes. When any of them change, the resource is scheduled for replacement.

### precondition and postcondition (Terraform 1.2+)

These are custom assertions - guardrails that check your assumptions at plan/apply time and stop with a clear message if they are wrong. Much friendlier than a mysterious API error later.

- **precondition** - checked *before* the resource is used. "Fail fast if my inputs are nonsense."
- **postcondition** - checked *after* the resource's values are known. "Fail if what I got back is not what I assumed."

```hcl
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

resource "aws_instance" "app" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = var.instance_type

  lifecycle {
    precondition {
      condition     = data.aws_ami.amazon_linux.architecture == "x86_64"
      error_message = "The looked-up AMI is not x86_64. Check the aws_ami filter."
    }

    postcondition {
      condition     = self.public_dns != ""
      error_message = "The instance has no public DNS name. Launch it in a subnet that gives public DNS names."
    }
  }
}
```

- The **precondition** checks the AMI *before* Terraform creates the instance. The architecture is an attribute of the AMI (`data.aws_ami.amazon_linux.architecture`), not of the instance, so this is where the check belongs. If the filter ever matched an ARM image, the plan would stop here with your message instead of failing later at AWS.
- The **postcondition** checks the instance *after* it exists. Inside a `postcondition`, `self` refers to the resource itself, so you can assert on values only known once it is built, such as its public DNS name.

A common mistake is writing `self.architecture` in a postcondition on `aws_instance`: `aws_instance` has no `architecture` attribute, and `terraform validate` rejects it. Check the attribute exists on the thing you are testing.

---

## provider meta-argument: choosing an aliased provider

By default every resource uses the provider matching its type (an `aws_instance` uses the `aws` provider). But you can configure the *same* provider more than once - for example one AWS provider per region - by giving extra copies an `alias`. The `provider` meta-argument then points a specific resource at a specific aliased configuration.

```hcl
# Default provider - us-east-1
provider "aws" {
  region = "us-east-1"
}

# A second AWS provider, aliased, pointing at another region
provider "aws" {
  alias  = "west"
  region = "us-west-2"
}

# AMI IDs differ per region, so each region needs its own lookup
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

data "aws_ami" "amazon_linux_west" {
  provider    = aws.west # look up the image in us-west-2
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

resource "aws_instance" "east" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro"
  # no provider line = uses the default us-east-1 provider
}

resource "aws_instance" "west" {
  provider      = aws.west # build this one in us-west-2
  ami           = data.aws_ami.amazon_linux_west.id
  instance_type = "t3.micro"
}
```

The syntax is `provider = <name>.<alias>`. Note that the `data` block needs it too: an AMI lookup through the default provider would search `us-east-1`, and that AMI ID does not exist in `us-west-2`. This is the foundation of multi-region and multi-account deployments - we go deeper when we hit modules and multi-region work later in the course.

### AWS provider v6: a `region` on the resource itself

Since AWS provider 6.0 (Day 2), most resources and data sources accept their own `region` argument. For "same account, another region" you no longer need a second provider block:

```hcl
provider "aws" {
  region = "us-east-1"
}

# Look up the AMI in Ireland...
data "aws_ami" "amazon_linux_eu" {
  region      = "eu-west-1"
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

# ...and launch the server in Ireland, through the same provider
resource "aws_instance" "eu" {
  region        = "eu-west-1"
  ami           = data.aws_ami.amazon_linux_eu.id
  instance_type = "t3.micro"
}
```

Which one to use:

| Situation | Use |
|---|---|
| Same AWS account, a second region | `region = "..."` on the resource (v6+). Fewer provider blocks. |
| A different AWS account (different credentials or role) | A second `provider` block with an `alias`, and `provider = aws.<alias>` on the resource. `region` cannot change *who* you log in as. |
| Existing code with per-region aliases | Leave it. Aliases still work in v6 and are not deprecated. |

Two rules from the provider's Enhanced Region Support guide: changing `region` on an existing resource replaces it, and if you migrate from aliases to `region`, run `terraform apply -refresh-only` on v6 first, then swap the `provider` lines for `region` lines.

---

## Forcing a rebuild: use -replace, not taint

Occasionally a resource is fine on paper but broken in reality (a corrupted server, a botched manual change) and you just want Terraform to recreate that one resource.

The old way was `terraform taint ADDRESS`, which marked a resource for destruction on the next apply. **`taint` is deprecated.** The modern, clearer way is a plan-time flag:

```bash
# Force just this one resource to be destroyed and recreated on the next apply
terraform apply -replace="aws_instance.web"
```

This is better because Terraform shows you the replacement *in the plan* before you approve it, instead of silently marking state. You can also preview it with `terraform plan -replace="aws_instance.web"`.

---

## Actions: one-off operations (Terraform 1.14+)

Everything so far describes **things that exist**: a server, a bucket, a database. Terraform creates them, records them in state, and keeps them matching your code. But some jobs are not things, they are **events**:

- "Clear the CloudFront cache now that the new website files are uploaded."
- "Run this Lambda function once after the database is created."
- "Stop this EC2 instance."
- "Send a message to the ops SNS topic when the server is rebuilt."

Before Terraform 1.14 people faked these with a `null_resource` (or `terraform_data`) plus a `local-exec` provisioner that ran the AWS CLI. That works, but it depends on the CLI being installed on whatever machine runs Terraform, and Terraform has no idea what the script does.

Analogy: a resource is furniture you own; Terraform keeps an inventory of it. An action is a phone call: "please clear the cache now". You make the call at the right moment, and there is no new furniture to keep track of.

Terraform 1.14 added the `action` block. The **provider** defines what each action does, just as it defines resources. The AWS provider (6.75.0, checked 27 December 2026) ships actions including `aws_lambda_invoke`, `aws_cloudfront_create_invalidation`, `aws_ec2_stop_instance`, `aws_sns_publish`, `aws_codebuild_start_build`, and `aws_sfn_start_execution`.

### Declare an action

```hcl
action "aws_ec2_stop_instance" "stop_web" {
  config {
    instance_id = aws_instance.web.id
  }
}
```

Same shape as a resource: a type (`aws_ec2_stop_instance`), your name for it (`stop_web`), and the settings inside `config { }`. Declaring it does **nothing** by itself. You choose when it runs.

### Run it by hand: `-invoke`

```bash
terraform plan  -invoke=action.aws_ec2_stop_instance.stop_web   # preview
terraform apply -invoke=action.aws_ec2_stop_instance.stop_web   # run it
```

The address starts with `action.`, then the type and the name.

### Run it automatically: `action_trigger`

Put an `action_trigger` block inside a resource's `lifecycle` block to run actions when that resource changes:

```hcl
resource "aws_sns_topic" "ops" {
  name = "ops-alerts"
}

action "aws_sns_publish" "server_ready" {
  config {
    topic_arn = aws_sns_topic.ops.arn
    subject   = "New server"
    message   = "Terraform created or updated the web server."
  }
}

resource "aws_instance" "worker" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro"

  lifecycle {
    action_trigger {
      events     = [after_create, after_update]
      actions    = [action.aws_sns_publish.server_ready]
      on_failure = continue # a failed message must not fail the deploy
    }
  }
}
```

| Setting | What it means |
|---|---|
| `events` | When to run. `before_create`, `after_create`, `before_update`, `after_update` (1.14+); `before_destroy`, `after_destroy` (1.16+). Bare keywords, no quotes. |
| `actions` | Which actions to run, in order. |
| `condition` | Optional. An expression; the actions run only when it is `true`. |
| `on_failure` | Optional (1.16+). `halt` (the default: stop the apply with an error), `continue` (log it and carry on), or `taint` (stop, and mark the resource to be replaced on the next apply). |

**When to use actions:** for genuine one-off operations around your resources. If what you want is a thing that should keep existing, it is still a resource. Actions need Terraform 1.14 or newer and a provider version that ships the action you want; check the provider's docs for the list.

Every example in this section passed `terraform validate` on Terraform 1.17.3 with AWS provider 6.75.0. We did not run them against AWS.

---

## A cohesive example

Two resources: a web instance that should swap with zero downtime, ignore a tool-managed tag, and not be replaced just because Amazon published a newer AMI; and a production database that must never be destroyed. No hardcoded AMI - we look it up. (Checked with `terraform validate` on Terraform 1.17.3 and AWS provider 6.75.0.)

```hcl
provider "aws" {
  region = "us-east-1"
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

# Web server: zero-downtime replacement, ignore a tool-managed tag,
# and do not replace the server just because a newer AMI appeared
resource "aws_instance" "web" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro"

  tags = {
    Name = "web-server"
  }

  lifecycle {
    create_before_destroy = true

    ignore_changes = [
      ami,                 # a newer AMI alone must not replace this server
      tags["LastPatched"], # patched by a maintenance tool, not by us
    ]

    precondition {
      condition     = data.aws_ami.amazon_linux.architecture == "x86_64"
      error_message = "AMI is not x86_64. Check the aws_ami filter."
    }
  }
}

# Production database: protected against accidental deletion
resource "aws_db_instance" "prod" {
  identifier        = "prod-primary"
  engine            = "postgres"
  instance_class    = "db.t3.medium"
  allocated_storage = 100

  username                    = "dbadmin"
  manage_master_user_password = true # password generated by RDS, kept in Secrets Manager

  final_snapshot_identifier = "prod-primary-final" # last snapshot when it is finally deleted

  lifecycle {
    prevent_destroy = true # hard stop on destroy/replace while this block exists
  }
}
```

---

## Hands-On Lab: prove each behaviour

Use a throwaway project. We leave the RDS database out of the lab: it takes many minutes to create and is billed while it runs. A small S3 bucket shows `prevent_destroy` just as well.

```bash
# 1. Create main.tf with the provider, the aws_ami data block, and the
#    web instance from the cohesive example (not the database).
terraform init
terraform apply        # note the instance is created

# 2. Prove create_before_destroy: preview a forced replacement.
#    (Do not test this by changing instance_type: the AWS provider changes
#    the size in place by stopping and starting the instance, so the plan
#    shows an update, not a replacement. Changing ami, availability_zone
#    or subnet_id does force a replacement.)
terraform plan -replace="aws_instance.web"
#    Read the symbol legend at the top of the plan. You should see
#      +/- create replacement and then destroy
#    instead of the default  -/+ destroy and then create replacement

# 3. Prove -replace (modern taint) for real:
terraform apply -replace="aws_instance.web"
#    The plan shows this one instance being recreated. Type yes.

# 4. Prove prevent_destroy. Add this block to main.tf:
#
#      resource "aws_s3_bucket" "protected" {
#        bucket_prefix = "lifecycle-lab-"
#        lifecycle {
#          prevent_destroy = true
#        }
#      }
#
terraform apply        # creates the bucket
terraform destroy      # ERRORS: "Instance cannot be destroyed"

# 5. See the hole in prevent_destroy (plan only, do NOT apply):
#    comment out the WHOLE aws_s3_bucket "protected" block, then:
terraform plan
#    The plan now says the bucket "will be destroyed", with no error.
#    Deleting the block deleted the lock. Put the block back before going on.

# 6. Prove ignore_changes:
#    in the AWS console, add a tag LastPatched=today to the web instance, then:
terraform plan
#    Terraform reports "No changes" for that tag - it is ignored.

# 7. Clean up: change prevent_destroy = true to false on the bucket, then:
terraform destroy
```

**Success check:** the `-replace` plan shows `+/- create replacement and then destroy`, `terraform destroy` is blocked while the bucket's block says `prevent_destroy = true`, the plan in step 5 shows the bucket being destroyed once its block is gone, and the manually-added `LastPatched` tag does not show up as drift.

---

## Common Mistakes

1. **Trying to set `prevent_destroy` (or any lifecycle arg) from a variable.** `prevent_destroy = var.protect` is rejected (`Variables not allowed`): as of Terraform 1.17, lifecycle values must be literals. Keep protected resources in a config where it is hardcoded `true`.
2. **Reaching for `depends_on` when an implicit dependency would do.** If you can reference an attribute (`subnet_id = aws_subnet.a.id`), do that instead. Save `depends_on` for hidden dependencies like IAM.
3. **Forgetting the collision risk of `create_before_destroy`.** Two copies exist briefly, so a fixed unique `name` will clash. Use `name_prefix` or let Terraform generate the name.
4. **Using `ignore_changes = all` carelessly.** It means Terraform will never fix drift on the resource again. Ignore specific attributes when you can.
5. **Still using `terraform taint`.** It is deprecated. Use `terraform apply -replace="ADDRESS"` so the recreation shows up in the plan.
6. **Being surprised that `prevent_destroy` also stops a *replacement*.** It blocks anything that would destroy the resource while its block is in the code, including a change that forces replace, so a "small edit" can be refused. That is working as intended.
7. **Believing `prevent_destroy` protects a resource whose block you delete.** It does not. Remove the block and the next apply destroys the resource without any error. Review every plan, and use the cloud's own deletion protection for data you cannot lose.
8. **Letting `most_recent = true` replace servers.** A newer AMI from the `data` lookup forces a replacement. Add `ignore_changes = [ami]` or pin the AMI ID in a variable.
9. **Using `null_resource` + `local-exec` for one-off AWS calls on Terraform 1.14+.** Check whether the provider ships an action for it (`aws_lambda_invoke`, `aws_cloudfront_create_invalidation`, ...) first.

---

## Quick Self-Check

1. What does `create_before_destroy = true` change about the replacement order, and why does it enable zero-downtime swaps?
2. Can you set `prevent_destroy = var.is_prod`? Explain.
3. Give a real situation where `ignore_changes` is the right tool.
4. When should you use `depends_on` instead of relying on Terraform's automatic ordering?
5. What is the modern replacement for the deprecated `terraform taint`, and why is it better?
6. A teammate deletes the whole `aws_db_instance "prod"` block (which had `prevent_destroy = true`) from the code. What does the next `terraform apply` do?
7. Your plan says `aws_instance.web must be replaced`, and the only change is the `ami` value. You did not edit any code. Why, and how do you stop it?
8. You want Terraform to send an SNS message every time a server is created. What do you write, and which Terraform version do you need?
9. Your provider is set to `us-east-1`. You need one server in `eu-west-1`, same AWS account. With AWS provider v6, what is the simplest way? What changes if the server is in a different account?

<details>
<summary>Answers</summary>

1. It creates the new resource first and destroys the old one only afterwards (the default is destroy-then-create). Because there is never a moment with nothing running - both versions overlap briefly - traffic never hits a gap, so no downtime.
2. No. Lifecycle argument values must be literal, because Terraform processes the lifecycle block before it evaluates expressions; on Terraform 1.17 you get `Variables not allowed`. That is the rule as of 1.17. Keep protected resources in a config where it is written as `true`.
3. When something outside Terraform legitimately changes an attribute you do not want reset every apply - for example an autoscaling group's `desired_capacity` adjusted by AWS, or a tag written by a separate monitoring/governance tool.
4. Only when the dependency is real but hidden - there is no attribute you can reference to create an implicit dependency (the classic case is an instance needing an IAM policy attachment that it does not directly reference). Prefer implicit dependencies otherwise.
5. `terraform apply -replace="ADDRESS"` (or `plan -replace=...` to preview). It is better because the recreation appears in the plan for you to approve, instead of silently marking state as `taint` did.
6. It destroys the database, with no error. `prevent_destroy` lives inside the block, so deleting the block removes the protection too. Only code review of the plan, or the cloud's own protection (`deletion_protection = true` on RDS), would have stopped it.
7. The `data "aws_ami"` lookup with `most_recent = true` found a newer image that Amazon published, and `ami` cannot change in place. Add `ignore_changes = [ami]` to the instance's `lifecycle` block, or pin the AMI ID in a variable and change it on purpose.
8. An `action "aws_sns_publish"` block with the topic and message in `config { }`, and in the instance's `lifecycle` block an `action_trigger { events = [after_create], actions = [action.aws_sns_publish.<name>] }`. Actions need Terraform 1.14 or newer.
9. Add `region = "eu-west-1"` to the `aws_instance` (and to the `data "aws_ami"` that finds its image). For a different account you need a second `provider "aws"` block with an `alias` and the other account's credentials or role, and `provider = aws.<alias>` on the resource.
</details>

---

## Summary

- Meta-arguments (`count`, `for_each`, `depends_on`, `provider`, `lifecycle`) work on any resource and control HOW Terraform acts, not just what it builds.
- Prefer implicit dependencies; use `depends_on` only for hidden ones like IAM policy attachments.
- `create_before_destroy` builds the new bridge before demolishing the old - zero-downtime replacement.
- `prevent_destroy` is the "DO NOT DELETE" lock, but only while its resource block exists; delete the block and the resource is destroyed. `ignore_changes` says "do not repaint the wall over a hung picture." As of Terraform 1.17 both need literal values, not variables.
- `most_recent = true` AMI lookups can replace servers when Amazon publishes a new image; use `ignore_changes = [ami]` or a pinned AMI variable.
- `replace_triggered_by`, `precondition`, and `postcondition` (1.2+) add reactive replacement and custom guardrails.
- The `provider` meta-argument points a resource at an aliased provider - the basis of multi-region and multi-account. With AWS provider v6, a resource in the same account can simply set its own `region`.
- Force one rebuild with `terraform apply -replace="ADDRESS"`; `taint` is deprecated.
- Actions (1.14+) run one-off operations such as invoking a Lambda or publishing to SNS, either by hand with `-invoke=action.TYPE.NAME` or from a resource's `lifecycle { action_trigger { ... } }`.

**Next up ->** [Day 10 - Modules](../day10-modules/notes.md)

# Day 3 - Variables, Outputs, and Locals

> **Goal:** learn how to make Terraform code reusable and configurable so the same files can build a small dev server and a big production one, expose useful results, and stop repeating yourself - using input variables, local values, and outputs.

> **Interactive demo:** [Variable Precedence animation](https://siva9800.github.io/devops-animations/terraform/variable-precedence.html) - watch which value wins when the same variable is set in several places.

> **Class demo code:** [demo/](demo/) builds the te-kart network (VPC, public and private subnets, internet gateway, route table, security group) and an EC2 server in the private subnet, in four steps, one concept per step: `0-before/` (every value typed in), `1-variables/`, `2-locals/`, `3-outputs/`. Each folder changes one thing from the one before.

---

## What problem does this solve?

You already know what Terraform is, how to write a resource, and how to run `init`, `plan` and `apply`. On Day 2 every value was typed straight into `main.tf`: the region, the network ranges, the instance size, the names, the tags. That is fine for one person building one server. Now read the same file as a team that has to run it for dev and for prod:

| # | Problem with typed-in values | What goes wrong | Fixed by |
|---|---|---|---|
| 1 | Same code for dev and prod | You copy `main.tf` to `main-prod.tf` and edit it. The two copies drift apart, and a fix made in one is missed in the other. | Input variables and one `.tfvars` file per environment |
| 2 | Nothing stops a costly typo | `g5.xlarge` instead of `t3.micro` launches a GPU machine, billed every hour it runs. | A `validation` block |
| 3 | The same text typed many times | `te-kart`, `dev` and the tags appear on every resource. Rename the project and you hunt for every copy. | Locals |
| 4 | You open the console after apply | Terraform knows the VPC ID and the server's private IP, but the code never prints them. | Outputs |
| 5 | Nothing forces a choice | Run the file and you get dev, whether you meant dev or not. | A required variable with no default |

You can see these in [`demo/0-before/main.tf`](demo/0-before/main.tf). The demo then fixes them in order: variables in `1-variables/`, locals in `2-locals/`, outputs in `3-outputs/`.

**Variables, locals, and outputs** fix this. You write one set of `.tf` files with the changeable bits pulled out into **input variables**, compute repeated values once with **locals**, and print the important results (an IP, an instance ID) with **outputs**. Same code, different inputs, no duplication.

---

## Learning Objectives

By the end of Day 3 you will be able to:
- Declare input variables with `type`, `description`, and `default`, and explain why they matter.
- Use every Terraform type: `string`, `number`, `bool`, `list`, `set`, `map`, `object`, and `tuple`.
- Make object fields optional with `optional()`, and stop `null` sneaking in with `nullable = false`.
- Guard inputs with `validation` blocks using `contains(...)` and `can(regex(...))`, including rules that compare two variables.
- Mark secrets with `sensitive = true` and understand its one big limitation.
- Provide variable values several ways and know exactly which one wins (precedence).
- Use `.tfvars` files, including auto-loaded ones.
- Expose results with `output` blocks and read them with `terraform output`.
- Remove duplication with `locals`, and explain when to use a local versus a variable.

---

## Real-world analogy: a coffee order form

Think about ordering at a coffee shop.

- **Input variables** are the boxes on the order form: *size*, *milk type*, *number of shots*. The recipe (your `.tf` code) never changes; you just fill the boxes differently. One form, endless drinks.
- **Locals** are shorthand the barista computes once: "a large oat latte" becomes a sticker label they write a single time and reuse on the cup, the receipt, and the queue screen. Defined once, referenced everywhere.
- **Outputs** are the receipt printed at the end: your order number and total. They surface the useful results so you (or the next person in line) can act on them.

**Variables are what you put in, locals are what you work out along the way, and outputs are what you get back.**

---

## Input variables: the `variable {}` block

A variable is a named input to your configuration. You declare it once, then reference it as `var.<name>`.

```hcl
variable "instance_type" {
  type        = string
  description = "EC2 instance size to launch"
  default     = "t3.micro"
}

variable "environment" {
  type        = string
  description = "Deployment environment (dev, staging, or prod)"
  # no default - Terraform will prompt if it is not provided
}
```

Reference them in a resource:

```hcl
resource "aws_instance" "web" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = var.instance_type

  tags = {
    Environment = var.environment
  }
}
```

The three fields you should almost always write:

| Field | What it does |
|---|---|
| `type` | Restricts what values are allowed (a `number` cannot be handed a `string`). Catches mistakes early. |
| `description` | Documents the variable for teammates and for `terraform plan` prompts. Free clarity. |
| `default` | An optional fallback value. If present, the variable is optional; if absent, Terraform prompts (or errors in automation). |

> A variable with no `default` is **required**. If nothing supplies it, Terraform stops and asks.

This is the prompt from a real run of the class demo. The `description` you wrote is what your teammate sees:

```text
var.environment
  Which environment to build: dev or prod

  Enter a value:
```

In a pipeline nobody can type, so it runs with `-input=false`, and Terraform stops instead of asking:

```text
Error: No value for required variable

The root module input variable "environment" is not set, and has no default
value. Use a -var or -var-file command line argument to provide a value for
this variable.
```

---

## Variable types

Types are the shape of the data. Terraform has three primitive types and four collection/structural types.

> In class we use `string` almost everywhere. Read this table so you know the others exist; `list`, `map` and `object` come back on Days 6 and 7, when you start looping over them.

| Type | Holds | Example value |
|---|---|---|
| `string` | Text | `"t3.micro"` |
| `number` | Whole or decimal number | `3` or `1.5` |
| `bool` | True or false | `true` |
| `list(...)` | Ordered items, duplicates allowed, indexed by position | `["a", "b", "a"]` |
| `set(...)` | Unordered unique items, no duplicates, no index | `["a", "b"]` |
| `map(...)` | Key-value pairs, all values the same type | `{ dev = "t3.micro" }` |
| `object({...})` | Fixed-shape record, named fields of mixed types | `{ name = "web", size = 2 }` |
| `tuple([...])` | Fixed-length ordered list of mixed types | `["web", 2, true]` |

```hcl
variable "region" {
  type    = string
  default = "us-east-1"
}

variable "instance_count" {
  type    = number
  default = 2
}

variable "enable_monitoring" {
  type    = bool
  default = false
}

variable "availability_zones" {
  type    = list(string)
  default = ["us-east-1a", "us-east-1b"]
}

variable "allowed_ports" {
  type    = set(number)
  default = [22, 80, 443]
}

variable "instance_sizes" {
  type = map(string)
  default = {
    dev  = "t3.micro"
    prod = "t3.large"
  }
}

variable "app_config" {
  type = object({
    name     = string
    replicas = number
    public   = bool
  })
  default = {
    name     = "web"
    replicas = 2
    public   = true
  }
}

variable "server_spec" {
  type    = tuple([string, number, bool])
  default = ["web", 2, true]
}
```

Rules of thumb: use a `list` when order matters or duplicates are allowed, a `set` when items must be unique and order does not matter, a `map` for lookups by key, an `object` for a fixed record of named fields, and a `tuple` only when you truly need mixed types in a fixed order (rare).

### Optional object attributes: `optional()` (read after class)

A plain `object({...})` is strict: the caller must fill in **every** field, every time. That gets tiresome when most fields have a sensible default. Think of a hotel booking form where only your name is required; breakfast, late checkout, and extra pillows are optional boxes with a normal value already ticked.

`optional(type, default)` marks a field as optional and gives the value to use when the caller leaves it out (Terraform 1.3+):

```hcl
variable "server" {
  description = "Settings for one web server"
  type = object({
    name          = string                       # required
    instance_type = optional(string, "t3.micro") # optional, with a default
    monitoring    = optional(bool, false)        # optional, with a default
    extra_tags    = optional(map(string), {})    # optional, empty map if left out
    key_name      = optional(string)             # optional, null if left out
  })
}
```

Now the caller only has to give the name. Here is what Terraform fills in, from a real `terraform console` run with `-var='server={ name = "web" }'`:

```
> var.server
{
  "extra_tags" = tomap({})
  "instance_type" = "t3.micro"
  "key_name" = tostring(null)
  "monitoring" = false
  "name" = "web"
}
```

Every missing field got its default, and `key_name`, which has no default, became `null` (meaning "not set"). Many resource arguments treat `null` as "leave this out", so an optional field with no default is a clean way to say "only set this if the caller asked".

### `nullable = false`: never let a variable be null (read after class)

Normally a caller can pass `null` on purpose, and your code then has to cope with "no value". Add `nullable = false` and Terraform will never hand your code a `null`: if the caller passes `null`, the variable falls back to its `default` instead.

```hcl
variable "environment" {
  type     = string
  default  = "dev"
  nullable = false # passing null gives you "dev", never null
}
```

This matters most in modules (Day 10), where you do not control what the caller passes.

---

## Validation blocks: reject bad input early

A `validation` block runs a `condition` when the value is set. If the condition is `false`, Terraform stops and shows your `error_message`. This turns confusing downstream failures into clear, immediate ones.

```hcl
variable "instance_type" {
  type        = string
  description = "EC2 instance size"
  default     = "t3.micro"

  validation {
    condition     = contains(["t3.micro", "t3.small", "t3.medium"], var.instance_type)
    error_message = "instance_type must be one of: t3.micro, t3.small, t3.medium."
  }
}

variable "environment" {
  type        = string
  description = "Deployment environment"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod."
  }
}

variable "project_name" {
  type        = string
  description = "Lowercase project slug, letters and dashes only"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.project_name))
    error_message = "project_name must be lowercase, start with a letter, and contain only letters, numbers, and dashes."
  }
}
```

Two patterns you will reuse constantly:

- `contains([...], var.x)` - "is this value one of an allowed list?" Perfect for enums like environment or instance size.
- `can(regex("...", var.x))` - `regex(...)` errors if the pattern does not match; wrapping it in `can(...)` turns that error into a clean `true`/`false`, so the pattern becomes a pass/fail test for naming rules.

**Why this matters for money.** Infrastructure costs money the moment it exists. In the class demo, `instance_type` only allows `t3.micro` and `t3.small`. Here is the real output when someone passes a GPU size:

```bash
terraform plan -var-file="dev.tfvars" -var="instance_type=g5.xlarge"
```

```text
Error: Invalid value for variable

  on variables.tf line 46:
  46: variable "instance_type" {
    ├────────────────
    │ var.instance_type is "g5.xlarge"

Only t3.micro or t3.small are allowed in this course, to keep the bill small.
```

Nothing was created: `plan` never creates anything, and this one stopped with an error. Write the `error_message` for the person who will read it: say what is allowed and why.

### Validation that checks two variables together (Terraform 1.9+, read after class)

Some rules involve more than one input. "The maximum number of servers must not be smaller than the minimum" cannot be checked by looking at one value alone. Before Terraform 1.9, a validation block could only look at its own variable. Since 1.9, the `condition` can refer to **other variables** (and other objects in the same module, such as data sources).

```hcl
variable "min_size" {
  type    = number
  default = 1
}

variable "max_size" {
  type    = number
  default = 3

  validation {
    condition     = var.max_size >= var.min_size
    error_message = "max_size (${var.max_size}) must be greater than or equal to min_size (${var.min_size})."
  }
}
```

Run `terraform plan -var="min_size=4" -var="max_size=2"` and Terraform stops before it builds anything. The key lines of the real output:

```
Error: Invalid value for variable
...
max_size (2) must be greater than or equal to min_size (4).
```

Notice the error message itself uses `${...}` to show the actual values. A message that says what was wrong and what was received saves the reader a trip back to the code.

---

## Sensitive variables

Some inputs are secrets - a database password, an API token. Mark them `sensitive` so Terraform stops printing them in plan and apply output.

```hcl
variable "db_password" {
  type        = string
  description = "Master password for the database"
  sensitive   = true
}
```

Now `terraform plan` shows `(sensitive value)` instead of the real password, and outputs derived from it are masked too.

> **Important limitation:** `sensitive = true` only hides the value from *console output*. The value is still written in **plaintext into the state file** (`terraform.tfstate`). Anyone who can read the state file can read the secret. This is why state files must be encrypted and never committed to Git. We tackle real secret handling and state security on **Day 16**.

---

## Providing values, and which one wins (precedence)

You can set a variable in several places. When more than one place sets the same variable, Terraform uses a strict priority order. **Higher on this list beats lower:**

| Priority | Source | Notes |
|---|---|---|
| 1 (highest) | Command line `-var` and `-var-file` | With several on one command line, the **last one wins** |
| 2 | `*.auto.tfvars` / `*.auto.tfvars.json` | Auto-loaded; processed in **alphabetical** filename order |
| 3 | `terraform.tfvars.json` | Auto-loaded |
| 4 | `terraform.tfvars` | Auto-loaded |
| 5 | Environment variables `TF_VAR_<name>` | e.g. `TF_VAR_region=us-west-2` |
| 6 (lowest) | The `default` in the `variable` block | The fallback if nothing else sets it |

```mermaid
flowchart TD
    A["1. CLI: -var / -var-file<br/>(later on the line wins)"] --> B["2. *.auto.tfvars<br/>(alphabetical order)"]
    B --> C["3. terraform.tfvars.json"]
    C --> D["4. terraform.tfvars"]
    D --> E["5. Env vars TF_VAR_name"]
    E --> F["6. default in variable block"]
    style A fill:#e8f5e9,stroke:#2e7d32
    style B fill:#f1f8e9,stroke:#558b2f
    style C fill:#fff8e1,stroke:#f9a825
    style D fill:#fff3e0,stroke:#e65100
    style E fill:#fce4ec,stroke:#c2185b
    style F fill:#ffebee,stroke:#c62828
```

Read the diagram top to bottom as strongest to weakest. If you set `region` on the command line with `-var`, it overrides the same variable set in every file, in the environment, and in the default.

Examples of each source:

```bash
# 1. Command line (highest). Later -var wins over earlier -var:
terraform apply -var="region=us-west-2" -var="environment=prod"

# 1. A custom file, explicitly loaded:
terraform apply -var-file="prod.tfvars"

# 5. Environment variable:
export TF_VAR_region=eu-west-1     # macOS/Linux, Git Bash
$env:TF_VAR_region = "eu-west-1"   # Windows PowerShell
terraform apply
```

Try it with the class demo, in `demo/1-variables/`:

```bash
terraform plan -var-file="dev.tfvars"                            # t3.micro, from dev.tfvars
terraform plan -var-file="dev.tfvars" -var="instance_type=t3.small"   # t3.small: -var wins over the file
```

### Read the warnings too: a misspelled name in a `.tfvars` file

Misspell a variable in a `.tfvars` file and Terraform does **not** stop. It prints a warning, ignores your value, and carries on with the default. This is from a real run with `enviroment = "dev"` in a file:

```text
Warning: Value for undeclared variable

The root module does not declare a variable named "enviroment" but a value
was found in file "typo.tfvars". If you meant to use this value, add a
"variable" block to the configuration.
```

The same typo with `-var="enviroment=dev"` on the command line is an error (`Error: Value for undeclared variable`), so you notice it at once. With files, the only sign is the warning, so read the whole output, not just the last line.

---

## `.tfvars` files

A `.tfvars` file is just a list of `name = value` pairs. It sets values; it does not declare variables (those live in `variable` blocks).

```hcl
# terraform.tfvars  - auto-loaded, no flag needed
region         = "us-east-1"
environment    = "dev"
instance_type  = "t3.micro"
instance_count = 1
```

Three kinds worth knowing:

| File | Auto-loaded? | How it is used |
|---|---|---|
| `terraform.tfvars` (or `.json`) | Yes | Loaded automatically on every `plan`/`apply`. The default place to put values. |
| `*.auto.tfvars` | Yes | Any file ending in `.auto.tfvars` is auto-loaded, alphabetically. Handy for splitting config. |
| `prod.tfvars` (custom name) | No | **Not** auto-loaded. You must pass it: `terraform apply -var-file="prod.tfvars"`. |

A common real-world pattern is one custom file per environment:

```hcl
# dev.tfvars
environment    = "dev"
instance_type  = "t3.micro"
instance_count = 1

# prod.tfvars
environment    = "prod"
instance_type  = "t3.large"
instance_count = 3
```

```bash
terraform apply -var-file="dev.tfvars"    # small dev stack
terraform apply -var-file="prod.tfvars"   # big prod stack, same code
```

> Commit `dev.tfvars` and `prod.tfvars`: they hold sizes, counts and names, and a teammate should review a change like `instance_count = 5` becoming `50`. Never put a password or key in them. Secret values go in a file Git ignores (`secrets.tfvars`, from the Day 1 `.gitignore`) or in `TF_VAR_*` environment variables (Day 16). Day 11 uses this split for environments.

Use a `*.auto.tfvars` file for your own local overrides, for example `my.auto.tfvars` with `instance_type = "t3.small"` while you test. It loads automatically, and the repo's `.gitignore` ignores `*.auto.tfvars`, so a personal value never reaches Git.

---

## Output values: the receipt

An `output` block exposes a value after `apply` - an IP address, an instance ID, a DNS name - so you can read it, or so a parent module can consume it.

```hcl
output "instance_id" {
  description = "ID of the EC2 instance"
  value       = aws_instance.web.id
}

output "public_ip" {
  description = "Public IP address of the web server"
  value       = aws_instance.web.public_ip
}

output "db_connection" {
  description = "Database connection string"
  value       = "postgres://admin:${var.db_password}@db.example.com"
  sensitive   = true # masks it in output; it is still in state
}
```

Reading outputs:

```bash
terraform output              # print all outputs
terraform output public_ip    # print just one
terraform output -raw public_ip   # raw value, no quotes - good for scripts
terraform output -json        # machine-readable, for pipelines
```

Before `apply`, `plan` lists outputs under `Changes to Outputs:`. A value built only from variables and locals, like a name, is shown in full. A value AWS assigns while creating, like an instance ID or a public IP, shows as `(known after apply)`.

`terraform output` does not ask AWS. It reads the values that `apply` saved in the state file, `terraform.tfstate`. State has its own day next ([Day 4](../day04-state-fundamentals/notes.md)).

> `public_ip` is empty for an instance in a subnet that does not hand out public IPs. The class demo puts its server in a private subnet on purpose, so it outputs `instance_private_ip` instead.

**Why outputs matter:** they surface the values you actually need after building (no digging in the AWS console), and they are how one Terraform **module** hands data to another - a networking module outputs a subnet ID that a server module takes as input. Modules are Day 10; outputs are the plumbing that connects them.

---

## Local values: work it out once, use it everywhere

Variables and locals both give a name to a value, which is why they get mixed up. The difference is **who decides the value**.

| | Variable | Local |
|---|---|---|
| Who decides the value | The person running Terraform | The code itself |
| Ask yourself | Would this be different for dev and prod, or for another person? | Is it built from other values, or a fixed value used in many places? |
| Written as | `variable "environment" {}` | `locals { name_prefix = ... }` |
| Used as | `var.environment` | `local.name_prefix` (the block is `locals`, the use is `local.`) |
| Can you set it with `-var` or a `.tfvars` file? | Yes | No, never |

**Locals do not replace variables. They are built from them.** In the class demo, `variables.tf` is exactly the same in step 1 and step 2. Step 2 only adds a `locals.tf`.

### The problem locals solve

We build the te-kart network with a standard naming rule, `<project>-<environment>-<what it is>`:

```text
te-kart-dev-vpc
te-kart-dev-public-subnet
te-kart-dev-private-subnet
te-kart-dev-igw
te-kart-dev-public-rt
te-kart-dev-sg
te-kart-dev-ec2
```

After step 1 (variables), the demo's `main.tf` works for dev and prod, but look at it:

```hcl
resource "aws_vpc" "main" {
  cidr_block = var.vpc_cidr

  tags = {
    Name = "${var.project}-${var.environment}-vpc"
  }
}

resource "aws_subnet" "public" {
  vpc_id     = aws_vpc.main.id
  cidr_block = var.public_subnet_cidr

  tags = {
    Name = "${var.project}-${var.environment}-public-subnet"
  }
}

resource "aws_subnet" "private" {
  vpc_id     = aws_vpc.main.id
  cidr_block = var.private_subnet_cidr

  tags = {
    Name = "${var.project}-${var.environment}-private-subnet"
  }
}

resource "aws_vpc_security_group_ingress_rule" "app" {
  from_port = 80
  to_port   = 80
  ...
}
```

`"${var.project}-${var.environment}"` is typed 8 times in the file, and `80` twice. Now imagine 100 resources. If the team decides names should read `dev-te-kart-vpc`, someone edits 100 lines and misses one.

### The fix: name it once

```hcl
# locals.tf
locals {
  # Built from two variables. Nobody types it in.
  name_prefix = "${var.project}-${var.environment}" # "te-kart-dev" or "te-kart-prod"

  # A fixed value used in more than one place. Not a variable: the app listens
  # on port 80 in every environment, so nobody should change it per run.
  app_port = 80
}
```

```hcl
# main.tf, step 2
resource "aws_vpc" "main" {
  cidr_block = var.vpc_cidr

  tags = {
    Name = "${local.name_prefix}-vpc"
  }
}

resource "aws_subnet" "public" {
  vpc_id     = aws_vpc.main.id
  cidr_block = var.public_subnet_cidr

  tags = {
    Name = "${local.name_prefix}-public-subnet"
  }
}

resource "aws_vpc_security_group_ingress_rule" "app" {
  from_port = local.app_port
  to_port   = local.app_port
  ...
}
```

Run `terraform plan` in step 1 and in step 2 with the same values: the plans are the same. Locals change how the code reads, not what it builds. The naming rule now lives on one line: change it there and every resource follows.

Notice the CIDR ranges stay variables (`var.vpc_cidr`). Dev uses `10.0.0.0/16` and prod uses `10.1.0.0/16`, so they are inputs, not locals.

### Variable or local? Five quick ones

| Value | Answer | Why |
|---|---|---|
| `environment` (dev or prod) | Variable | The person running Terraform chooses it |
| `vpc_cidr` (`10.0.0.0/16` in dev, `10.1.0.0/16` in prod) | Variable | Different per environment, so it comes from the `.tfvars` file |
| `name_prefix` (`te-kart-dev`) | Local | Built from `project` and `environment` |
| `app_port` (80) | Local | Fixed, the same everywhere, used twice |
| A value used only once, never changes | Neither | Just write it where it is used. A local for one use only adds a jump for the reader. |

### Locals and tags

The demo puts the common tags in the provider's `default_tags`, which you met on Day 2. Those tags are written once already, so they do not need a local:

```hcl
provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}
```

Each resource then sets only its own `Name` tag, built from `local.name_prefix`. If a resource sets a tag key that `default_tags` also sets, the resource's value wins. When tags must go somewhere `default_tags` does not cover, for example the instances an Auto Scaling group launches, a `common_tags` local is the clean way to write them once.

---

## Putting it all together

The class demo ends in [`demo/3-outputs/`](demo/3-outputs/). Every file has one job:

| File | Holds | Concept |
|---|---|---|
| `versions.tf` | `terraform {}` block | Day 2 |
| `providers.tf` | `provider "aws"` with region and `default_tags` from variables | Day 2 + variables |
| `variables.tf` | `region`, `project`, `environment`, `vpc_cidr`, `public_subnet_cidr`, `private_subnet_cidr`, `instance_type`, with validation | Inputs |
| `dev.tfvars`, `prod.tfvars` | The values for each environment | Inputs |
| `locals.tf` | `name_prefix`, `app_port` | Worked out once |
| `main.tf` | AMI and availability zone lookups, VPC, public and private subnets, internet gateway, public route table, security group and its two rules, EC2 server in the private subnet | Resources |
| `outputs.tf` | `vpc_id`, `public_subnet_id`, `private_subnet_id`, `instance_id`, `instance_private_ip` | What you get back |

Terraform reads every `.tf` file in the folder as one configuration, so the split is only for people.

```mermaid
flowchart LR
    T["dev.tfvars<br/>environment = dev<br/>instance_type = t3.micro"] --> V["Variables<br/>var.environment<br/>var.vpc_cidr<br/>var.instance_type"]
    V --> L["Locals<br/>local.name_prefix<br/>local.app_port"]
    V --> R["Resources<br/>VPC, subnets, gateway,<br/>route table, SG, EC2"]
    L --> R
    D["data.aws_ami"] --> R
    R --> O["Outputs<br/>vpc_id<br/>instance_private_ip"]
    style T fill:#e3f2fd,stroke:#1565c0
    style V fill:#e3f2fd,stroke:#1565c0
    style L fill:#fff3e0,stroke:#e65100
    style D fill:#f3e5f5,stroke:#6a1b9a
    style R fill:#e8f5e9,stroke:#2e7d32
    style O fill:#fce4ec,stroke:#c2185b
```

Read it left to right: values come in through variables, locals are worked out from them, resources use both, and outputs report back what was built.

---

## Common Mistakes

1. **Confusing a variable with a local.** If it comes from outside, it is a `variable` (`var.x`). If you compute it inside, it is a `local` (`local.x`). You cannot set a local from the command line.
2. **Expecting `sensitive = true` to secure a value.** It only masks console output. The value is still plaintext in the state file. Encrypt and protect state (Day 16).
3. **Assuming a custom `.tfvars` file auto-loads.** Only `terraform.tfvars` and `*.auto.tfvars` are automatic. A file like `prod.tfvars` needs `-var-file="prod.tfvars"`.
4. **Getting precedence backwards.** A `-var` on the command line overrides everything, including files. The `default` in the block is the weakest source, used only when nothing else sets the value.
5. **Putting secrets in a committed `.tfvars` file.** Per-environment files like `prod.tfvars` are committed so they can be reviewed, so a password in one ends up in Git history. Keep secret values in an ignored `secrets.tfvars` or in `TF_VAR_*` environment variables.
6. **Skipping `type` and `description`.** Untyped variables accept anything and fail confusingly later. A one-line type and description saves hours.
7. **Using a variable inside the `terraform {}` block.** `required_version`, `required_providers` and `backend` are read before any variable has a value. Terraform 1.17 refuses with `Error: Variables not allowed ... Variables may not be used here.` Write those values directly.
8. **Ignoring the "Value for undeclared variable" warning.** A misspelled name in a `.tfvars` file is only a warning, and the value is silently dropped. Read warnings as well as errors.
9. **Destroying with different values than you applied with.** Values such as `region` tell Terraform where to look. Apply and destroy with the same `-var-file`.

---

## Hands-On Lab: one config, two environments

Use the class demo. Steps 1 to 3 each have their own folder; this lab uses the last one, [`demo/3-outputs/`](demo/3-outputs/), which has all three concepts.

```bash
# 1. Go to the demo and get ready
cd day03-variables-outputs-locals/demo/3-outputs
terraform init
terraform fmt
terraform validate

# 2. Plan with no values: Terraform asks for environment. Press Ctrl+C.
terraform plan

# 3. Compare dev and prod: same code, different values
terraform plan -var-file="dev.tfvars"
terraform plan -var-file="prod.tfvars"

# 4. Break validation on purpose (both must be rejected)
terraform plan -var-file="dev.tfvars" -var="instance_type=g5.xlarge"
terraform plan -var-file="dev.tfvars" -var="environment=staging"

# 5. Override on the command line: it wins over the file
terraform plan -var-file="dev.tfvars" -var="instance_type=t3.small"

# 6. Build dev and read the outputs
terraform apply -var-file="dev.tfvars"
terraform output
terraform output -raw instance_private_ip

# 7. Clean up, with the same var file
terraform destroy -var-file="dev.tfvars"
```

**Success check:** dev builds `te-kart-dev-vpc` (`10.0.0.0/16`), both subnets, the gateway, the route table, `te-kart-dev-sg` and a `t3.micro` named `te-kart-dev-ec2` with a private IP from `10.0.2.0/24` and no public IP; the prod plan shows `te-kart-prod` names, `10.1.0.0/16` and `t3.small`; both commands in step 4 fail with your error messages; in step 5 the plan shows `t3.small`; every resource in the console has the `Project`, `Environment` and `ManagedBy` tags from `default_tags`.

**Extend it:** add an `owner` variable with no default and add it to `default_tags` as an `Owner` tag; add a second private subnet `10.0.3.0/24` named with `local.name_prefix`.

---

## Quick Self-Check

1. What are the three fields you should almost always give a `variable`, and what does each do?
2. Which wins if `region` is set both by `-var` on the command line and in `terraform.tfvars`? Why?
3. What does `sensitive = true` actually protect - and what does it not protect?
4. When do you need `-var-file`, and when is a `.tfvars` file loaded automatically?
5. Give one clear difference between a variable and a local.
6. A variable has type `object({ name = string, instance_type = optional(string, "t3.micro") })`. The caller passes `{ name = "api" }`. What value does `instance_type` get, and what would it be with `optional(string)` and no default?
7. You want to reject a plan where `max_size` is smaller than `min_size`. Where do you write that check, and which Terraform version made it possible?
8. You wrote `instnce_type = "t3.small"` in `dev.tfvars`, and the plan still shows `t3.micro`. What happened, and where did Terraform tell you?
9. Why is `vpc_cidr` in the demo a variable, while `name_prefix` is a local?
10. Port 80 is the same in dev and prod and is used twice. Variable or local, and why?

<details>
<summary>Answers</summary>

1. `type` (restricts allowed values and catches wrong shapes), `description` (documents it for teammates and prompts), and `default` (an optional fallback; without it the variable is required).
2. The command-line `-var` wins. CLI is the highest-priority source; auto-loaded files like `terraform.tfvars` sit lower, and the block `default` is lowest.
3. It masks the value in `plan`/`apply` console output (and in outputs derived from it). It does **not** encrypt or hide the value in the state file, where it stays plaintext.
4. A custom-named file such as `prod.tfvars` needs `-var-file`. Files named `terraform.tfvars`/`terraform.tfvars.json` and any `*.auto.tfvars` are loaded automatically.
5. A variable is an external input you can set from CLI, files, or env (`var.x`); a local is computed internally and cannot be set from outside (`local.x`).
6. `"t3.micro"`, the default given inside `optional()`. With `optional(string)` and no default it would be `null`.
7. In a `validation` block on one of the two variables (for example on `max_size`), with `condition = var.max_size >= var.min_size`. Validation rules that refer to other variables work from Terraform 1.9.
8. The misspelled name does not match any `variable` block, so Terraform ignored it and used the default `t3.micro`. It said so in a `Warning: Value for undeclared variable` in the plan output.
9. `vpc_cidr` differs between dev (`10.0.0.0/16`) and prod (`10.1.0.0/16`), so it comes from outside: a variable. `name_prefix` is worked out inside the code from `project` and `environment`, so it is a local.
10. A local. Nobody should change it per run, so it is not an input; it is used in two places, so naming it once avoids typing it twice.
</details>

---

## Summary

- Input variables (`variable {}`) pull the changeable bits out of your code so the same files serve dev and prod - your coffee order form.
- Terraform types run from primitives (`string`, `number`, `bool`) to collections and structures (`list`, `set`, `map`, `object`, `tuple`).
- `optional(type, default)` makes object fields optional with a default; `nullable = false` means a variable is never `null`.
- `validation` blocks reject bad input early using `contains([...], var.x)` and `can(regex(...))`; since 1.9 a rule can compare several variables.
- `sensitive = true` masks console output only; the value still lands in state (Day 16).
- Precedence, strongest to weakest: CLI `-var`/`-var-file` > `*.auto.tfvars` > `terraform.tfvars.json` > `terraform.tfvars` > `TF_VAR_` env > block `default`.
- `terraform.tfvars` and `*.auto.tfvars` auto-load; custom files need `-var-file`.
- Outputs (`output {}`) surface results and pass data between modules; locals (`locals {}`) compute repeated values once for DRY code.
- Variable or local: ask who decides the value. The person running Terraform means a variable; the code itself means a local. Locals are built from variables and never replace them.
- Variables cannot be used inside the `terraform {}` block, and a misspelled name in a `.tfvars` file is only a warning.

**Next up ->** [Day 4 - State Fundamentals](../day04-state-fundamentals/notes.md)

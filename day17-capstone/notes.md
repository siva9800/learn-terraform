# Day 17 - Capstone Project

> **Goal:** bring every skill from the whole course together and build one complete, production-style AWS environment with Terraform - a real multi-tier architecture using modules, remote state, variables, safe secret handling, and clean practices, from empty folder to `apply` to `destroy`.

> **Interactive demo:** [Capstone Architecture walkthrough](https://siva9800.github.io/devops-animations/terraform/capstone-architecture.html) - hover each tier to see which lesson built it.

---

## Why this lesson exists

Every day so far taught one idea in isolation: variables on Day 3, remote state on Day 5, modules on Day 10, secrets on Day 16. That is like learning individual chords. Today you play the whole song.

You will build a **3-tier architecture**: a public frontend tier, a private backend tier, and a private database tier - all wired together with least-privilege security groups, all described in reusable modules, all backed by remote state. This is the shape of a real starter environment a platform team would hand a new project.

The code lives in the sibling folder [`project/`](project/). It has a root module (`main.tf`, `backend.tf`, `variables.tf`, `outputs.tf`, `terraform.tfvars`), two user data scripts, and four child modules: `vpc`, `security_groups`, `ec2` (used twice, once for the frontend and once for the backend) and `rds`. Every code block in this lesson is copied from those files, so what you read is what you run. The project passes `terraform init -backend=false`, `terraform validate` and `terraform fmt -check` on Terraform 1.17.3 with AWS provider 6.75.0.

---

## Learning Objectives

By the end of Day 17 you will be able to:
- Design a multi-tier AWS network (VPC, public and private subnets, IGW, NAT) as code.
- Compose a root configuration from child modules with clean inputs and outputs, and reuse one module twice.
- Wire tiers together with least-privilege security groups, including a `dynamic` block.
- Give RDS a master password that never appears in code, tfvars or state (`manage_master_user_password`).
- Look up a fresh AMI with `data.aws_ami` and pass a user data script with `file()`.
- Store state remotely in S3 with native locking (`use_lockfile`, no DynamoDB) and encryption.
- Run a full quality gate: `fmt` -> `validate` -> lint/scan -> `init` -> `plan` -> `apply` -> verify -> `destroy`.
- Speak confidently about the whole Terraform workflow in an interview.

---

## The architecture we are building

```mermaid
flowchart TB
    subgraph Internet
        U["Users / Browser"]
    end
    U -->|HTTP 80 / HTTPS 443| IGW["Internet Gateway"]

    subgraph VPC["VPC 10.0.0.0/16"]
        IGW --> PUBRT["Public Route Table<br/>0.0.0.0/0 -> IGW"]

        subgraph AZ_A["Availability Zone A"]
            PUBA["Public subnet 10.0.0.0/24"]
            PRIVA["Private subnet 10.0.10.0/24"]
        end
        subgraph AZ_B["Availability Zone B"]
            PUBB["Public subnet 10.0.1.0/24"]
            PRIVB["Private subnet 10.0.11.0/24"]
        end

        PUBRT --> PUBA
        PUBRT --> PUBB

        WEB["Frontend EC2 (nginx)<br/>frontend SG: 80, 443 from internet; 22 from your IP"]
        PUBA --- WEB

        NAT["NAT Gateway<br/>(in public subnet)"]
        PUBA --- NAT
        PRIVRT["Private Route Table<br/>0.0.0.0/0 -> NAT"]
        NAT --> PRIVRT
        PRIVRT --> PRIVA
        PRIVRT --> PRIVB

        APP["Backend EC2<br/>backend SG: 8080 from frontend SG; 22 from your IP"]
        PRIVA --- APP

        DB["RDS MySQL (encrypted, private)<br/>database SG: 3306 from backend SG only"]
        PRIVA --- DB
        PRIVB --- DB
    end

    WEB -->|8080| APP
    APP -->|3306| DB
```

Read the traffic path top to bottom: the internet reaches only the **frontend tier** in a public subnet. The frontend talks to the **backend tier** on port 8080. The backend talks to the **database** on 3306 (MySQL). The database accepts connections only from the backend security group, sits in private subnets, is encrypted, and is not publicly accessible. Private tiers reach the internet (for package updates) only outbound through the NAT gateway.

The backend security group also allows SSH from your IP, but the backend has no public address, so in practice you reach it by first connecting to the frontend.

---

## The whole course, on one map

Here is where each earlier lesson shows up in this single project. This is the payoff of the course.

```mermaid
flowchart LR
    D1["Day 1-2<br/>HCL, workflow,<br/>data.aws_ami"] --> CAP
    D3["Day 3<br/>variables, outputs,<br/>tfvars"] --> CAP
    D5["Day 5<br/>remote S3 state<br/>use_lockfile"] --> CAP
    D7["Day 7<br/>count"] --> CAP
    D8["Day 8<br/>dynamic blocks"] --> CAP
    D10["Day 10<br/>modules"] --> CAP
    D16["Day 16<br/>secrets out of state"] --> CAP
    CAP["Day 17<br/>CAPSTONE"]
    CAP --> D11["Day 11 environments<br/>(extension)"]
    CAP --> D13["Day 13 terraform test<br/>(extension)"]
    CAP --> D14["Day 14 CI/CD<br/>(extension)"]
```

| Course piece | Lesson | Where it appears in the capstone |
|---|---|---|
| Providers, workflow, `data.aws_ami` | Day 1-2 | Provider block and AMI lookup in the root `main.tf` |
| Variables, `terraform.tfvars` | Day 3 | `variables.tf` with defaults, `terraform.tfvars` with this environment's values |
| Outputs | Day 3 | `outputs.tf` surfaces the frontend IP, the RDS endpoint and the password secret's ARN |
| Remote state (S3 + `use_lockfile` + `encrypt`) | Day 5 | `backend.tf` |
| `count` | Day 7 | One public and one private subnet per availability zone |
| `dynamic` blocks | Day 8 | Frontend ingress rules generated from the `public_ports` map |
| Modules | Day 10 | `modules/vpc`, `modules/security_groups`, `modules/ec2` (called twice), `modules/rds` |
| Secrets out of code and state | Day 16 | `manage_master_user_password = true` on the database |
| Provider and Terraform version pinning | Day 2 and Day 10 | `required_version = ">= 1.11"`, AWS provider `~> 6.0` |
| Multiple environments | Day 11 | Extension idea |
| `terraform test` | Day 13 | Extension idea |
| CI/CD pipeline | Day 14 | Runs this exact workflow |

---

## Project structure

A root that only wires modules together, and one folder per module.

```
day17-capstone/project/
├── backend.tf              # remote S3 state: encrypt + native locking
├── main.tf                 # terraform block, provider, AMI lookup, 5 module calls
├── variables.tf            # all root inputs, with defaults
├── outputs.tf              # frontend IP/DNS, backend IP, RDS endpoint, secret ARN
├── terraform.tfvars        # this environment's values (no secrets, so it is committed)
├── .gitattributes          # keeps the .sh files with Unix line endings
├── scripts/
│   ├── frontend_userdata.sh   # installs nginx and a test page
│   └── backend_userdata.sh    # installs the MySQL client and git
└── modules/
    ├── vpc/                # vpc, subnets, igw, nat, route tables
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── security_groups/    # frontend, backend, database SGs
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── ec2/                # one instance: encrypted disk, IMDSv2
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    └── rds/                # db subnet group + encrypted MySQL instance
        ├── main.tf
        ├── variables.tf
        └── outputs.tf
```

**Rule of thumb:** the root should read like a table of contents. The only thing in the root besides module calls is the AMI lookup, because both EC2 module calls share it.

---

## The remote state backend (Day 5, the modern way)

State lives in S3. Locking is native - a lock file object next to the state - so **no DynamoDB table is required**. S3 native locking was added in Terraform 1.10 and became generally available in 1.11, which also deprecated the DynamoDB arguments. That is one reason the project needs Terraform 1.11 or newer.

```hcl
# backend.tf
# Remote state in S3 with native locking (Day 5).
# The bucket name is left out on purpose, so this file works for anyone.
# Pass your own bucket when you run init:
#   terraform init -backend-config="bucket=YOUR-STATE-BUCKET"
terraform {
  backend "s3" {
    key          = "capstone/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true # encrypt the state object at rest
    use_lockfile = true # S3 native locking, no DynamoDB table
  }
}
```

Leaving `bucket` out is called a **partial backend configuration**: the missing value comes from `-backend-config` at `init` time (the same trick you saw on Day 11). The S3 bucket must exist before `init` - create it once by hand or with a small bootstrap config, and turn on versioning. `use_lockfile = true` makes Terraform write a `capstone/terraform.tfstate.tflock` object while it works, so a second `plan` or `apply` started at the same time fails with `Error acquiring the state lock` instead of corrupting state.

---

## The root configuration

The root wires everything together. Note that `ec2` is called twice with different inputs, and that the database module gets **no password at all**.

```hcl
# main.tf
terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  # Every resource this provider creates gets these tags automatically.
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

# Look up the latest Amazon Linux 2023 image - never hardcode an AMI ID
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

# VPC Module
module "vpc" {
  source = "./modules/vpc"

  vpc_cidr           = var.vpc_cidr
  availability_zones = var.availability_zones
  project_name       = var.project_name
  environment        = var.environment
}

# Security Groups Module
module "security_groups" {
  source = "./modules/security_groups"

  vpc_id       = module.vpc.vpc_id
  project_name = var.project_name
  environment  = var.environment
  your_ip      = var.your_ip
}

# EC2 Module for Frontend
module "frontend" {
  source = "./modules/ec2"

  instance_name     = "${var.project_name}-${var.environment}-frontend"
  instance_type     = var.frontend_instance_type
  ami_id            = data.aws_ami.amazon_linux.id
  subnet_id         = module.vpc.public_subnet_ids[0]
  security_group_id = module.security_groups.frontend_sg_id
  key_name          = var.key_name
  user_data         = file("${path.module}/scripts/frontend_userdata.sh")
}

# EC2 Module for Backend
module "backend" {
  source = "./modules/ec2"

  instance_name     = "${var.project_name}-${var.environment}-backend"
  instance_type     = var.backend_instance_type
  ami_id            = data.aws_ami.amazon_linux.id
  subnet_id         = module.vpc.private_subnet_ids[0]
  security_group_id = module.security_groups.backend_sg_id
  key_name          = var.key_name
  user_data         = file("${path.module}/scripts/backend_userdata.sh")
}

# RDS Module
# No password variable: RDS creates the master password and keeps it in
# AWS Secrets Manager, so it never appears in code, tfvars or state (Day 16).
module "rds" {
  source = "./modules/rds"

  db_name             = var.db_name
  db_username         = var.db_username
  instance_class      = var.db_instance_class
  allocated_storage   = var.db_allocated_storage
  engine              = var.db_engine
  engine_version      = var.db_engine_version
  subnet_ids          = module.vpc.private_subnet_ids
  security_group_id   = module.security_groups.database_sg_id
  project_name        = var.project_name
  environment         = var.environment
  multi_az            = var.db_multi_az
  skip_final_snapshot = true
}
```

Three things to notice:

- **`default_tags`** in the provider block stamps `Project`, `Environment` and `ManagedBy` on every AWS resource, so the modules only add a `Name` tag. One place to change, every resource covered.
- **`file("${path.module}/scripts/...")`** reads the user data script from disk. `path.module` is the folder of this `.tf` file, so the path works no matter which folder you run Terraform from.
- **The frontend and backend are the same module** with different inputs: different name, subnet, security group and script. That is Day 10's "function" idea in practice.

The defaults in `variables.tf` keep the lab small: `t3.micro` for both EC2 instances, MySQL `8.4` on `db.t3.micro` (the committed `terraform.tfvars` picks `db.t4g.micro`), 20 GB of storage, single-AZ.

> **Why MySQL 8.4 and not 8.0 or 9.7?** On 27 Dec 2026 the AWS RDS docs show MySQL 8.0 past its end of standard support (31 Jul 2026), so new 8.0 databases run under paid RDS Extended Support. The newest RDS MySQL version is 9.7 (9.7.4, on RDS since 18 Nov 2026), but the AWS instance-class table lists only MySQL 8.4 and 8.0 for `db.t4g.micro`. MySQL 8.4 has standard support until 31 Jul 2029. Check the "MySQL on Amazon RDS versions" page before you change it.

---

## Module 1: the VPC (network)

Two public and two private subnets across two AZs, an internet gateway, one NAT gateway, and route tables. Subnets are created with `count` (Day 7) and their CIDRs are carved out of the VPC range with `cidrsubnet` (Day 6). Excerpt from `modules/vpc/main.tf`:

```hcl
resource "aws_subnet" "public" {
  count                   = length(var.availability_zones)
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name        = "${var.project_name}-${var.environment}-public-subnet-${count.index + 1}"
    Environment = var.environment
    Type        = "Public"
  }
}

resource "aws_subnet" "private" {
  count             = length(var.availability_zones)
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index + 10)
  availability_zone = var.availability_zones[count.index]

  tags = {
    Name        = "${var.project_name}-${var.environment}-private-subnet-${count.index + 1}"
    Environment = var.environment
    Type        = "Private"
  }
}

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name        = "${var.project_name}-${var.environment}-nat-eip"
    Environment = var.environment
  }
}

resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id

  tags = {
    Name        = "${var.project_name}-${var.environment}-nat"
    Environment = var.environment
  }

  depends_on = [aws_internet_gateway.main]
}
```

`cidrsubnet("10.0.0.0/16", 8, 0)` gives `10.0.0.0/24`, index 1 gives `10.0.1.0/24`, and `count.index + 10` puts the private subnets at `10.0.10.0/24` and `10.0.11.0/24`. The file also has the VPC, the internet gateway, a public route table (`0.0.0.0/0` to the IGW), a private route table (`0.0.0.0/0` to the NAT gateway) and the route table associations.

The module exposes `vpc_id`, `public_subnet_ids`, `private_subnet_ids`, `internet_gateway_id` and `nat_gateway_id` in `modules/vpc/outputs.tf`, so the other modules can consume them.

> The NAT gateway is the expensive part of this lab: AWS charges for it by the hour for as long as it exists. Run `terraform destroy` as soon as you have finished checking your work.

---

## Module 2: security groups (least privilege, with one dynamic block)

Three groups. The frontend group takes its public ports from a map and builds the ingress rules with a `dynamic` block (Day 8). The backend and database groups reference other security groups by ID rather than opening CIDR ranges - that is the least-privilege trick.

```hcl
# modules/security_groups/main.tf (frontend group)
resource "aws_security_group" "frontend" {
  name        = "${var.project_name}-${var.environment}-frontend-sg"
  description = "Security group for frontend EC2"
  vpc_id      = var.vpc_id

  # One ingress rule per entry in var.public_ports (Day 8 dynamic blocks)
  dynamic "ingress" {
    for_each = var.public_ports
    content {
      description = "${upper(ingress.key)} from internet"
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }

  ingress {
    description = "SSH from your IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.your_ip]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.project_name}-${var.environment}-frontend-sg"
    Environment = var.environment
  }
}
```

```hcl
# modules/security_groups/variables.tf (excerpt)
variable "public_ports" {
  description = "Ports the frontend accepts from the internet, keyed by name"
  type        = map(number)
  default = {
    http  = 80
    https = 443
  }
}
```

The two private groups, in short (same file):

| Group | Ingress | Source |
|---|---|---|
| `backend` | TCP 8080 ("API from frontend") | `security_groups = [aws_security_group.frontend.id]` |
| `backend` | TCP 22 | `[var.your_ip]` |
| `database` | TCP 3306 ("MySQL from backend") | `security_groups = [aws_security_group.backend.id]` |

All three groups allow all outbound traffic. The database group has **no CIDR ingress at all**: nothing on the internet, and nothing in the VPC except instances in the backend group, can open a connection to it. That is exactly what an auditor wants to see.

---

## Module 3: the EC2 tier (one module, used twice)

The instance module does not look up an AMI itself; the root looks it up once and passes the ID in as `ami_id`, so both instances boot the same image. The disk is encrypted and the instance requires IMDSv2.

```hcl
# modules/ec2/main.tf
resource "aws_instance" "main" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [var.security_group_id]
  key_name               = var.key_name
  user_data              = var.user_data

  root_block_device {
    volume_size           = var.root_volume_size
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  # Require IMDSv2 tokens for the instance metadata service
  metadata_options {
    http_tokens = "required"
  }

  tags = {
    Name = var.instance_name
  }
}
```

Its outputs (`modules/ec2/outputs.tf`) are `instance_id`, `public_ip`, `private_ip` and `public_dns`. The frontend gets a public IP because its subnet has `map_public_ip_on_launch = true`; the backend's `public_ip` output is empty.

The user data scripts are plain shell that runs once, as root, on first boot. The frontend script:

```bash
#!/bin/bash
# scripts/frontend_userdata.sh
# Frontend EC2 initialization script (runs once, as root, at first boot)

# Update system
dnf update -y

# Install nginx
dnf install -y nginx

# Start and enable nginx
systemctl start nginx
systemctl enable nginx

# Create a simple index page
cat > /usr/share/nginx/html/index.html <<HTML
<!DOCTYPE html>
<html>
<head>
    <title>Frontend Server</title>
</head>
<body>
    <h1>Frontend Server Running</h1>
    <p>This is the frontend tier of your 3-tier application</p>
</body>
</html>
HTML
```

The backend script installs the MySQL command-line client (`dnf install -y mariadb105`, the package the AWS RDS docs give for Amazon Linux 2023) and `git`, and creates a small `/opt/backend/health.sh`. Nothing listens on port 8080 yet; that is where your application goes.

> **Windows users:** a shell script saved with Windows line endings (CRLF) will not run as user data, because Linux reads the first line as `#!/bin/bash\r`. The project's `.gitattributes` tells Git to keep `*.sh` files with Unix (LF) endings, even on a Windows checkout.

---

## Module 4: RDS (private, encrypted, password owned by AWS)

The database sits in a subnet group made from the private subnets, is encrypted at rest, is not publicly accessible, and **Terraform never handles its password**.

```hcl
# modules/rds/main.tf
resource "aws_db_subnet_group" "main" {
  name       = "${var.project_name}-${var.environment}-db-subnet-group"
  subnet_ids = var.subnet_ids

  tags = {
    Name        = "${var.project_name}-${var.environment}-db-subnet-group"
    Environment = var.environment
  }
}

resource "aws_db_instance" "main" {
  identifier        = "${var.project_name}-${var.environment}-db"
  engine            = var.engine
  engine_version    = var.engine_version
  instance_class    = var.instance_class
  allocated_storage = var.allocated_storage
  storage_type      = "gp2"
  db_name           = var.db_name
  username          = var.db_username

  # RDS generates the master password and stores it in AWS Secrets Manager.
  # Terraform never sees the password, so it is not in code, tfvars or state.
  manage_master_user_password = true

  db_subnet_group_name    = aws_db_subnet_group.main.name
  vpc_security_group_ids  = [var.security_group_id]
  storage_encrypted       = true # encryption at rest
  multi_az                = var.multi_az
  skip_final_snapshot     = var.skip_final_snapshot
  backup_retention_period = 0 # no automated backups, keeps the lab cheap; use 7 or more for real data
  publicly_accessible     = false

  tags = {
    Name        = "${var.project_name}-${var.environment}-db"
    Environment = var.environment
  }
}
```

**How the password works (Day 16).** With `manage_master_user_password = true`, RDS creates a strong master password and stores it in AWS Secrets Manager. Terraform only learns the secret's ARN, which the module returns:

```hcl
# modules/rds/outputs.tf (excerpt)
output "master_user_secret_arn" {
  description = "ARN of the Secrets Manager secret that holds the master password"
  value       = one(aws_db_instance.main.master_user_secret[*].secret_arn)
}
```

`one(...[*].secret_arn)` returns the ARN when the block exists and `null` when it does not (for example in a `mock_provider` test), instead of failing on `[0]`. Your application reads the password from Secrets Manager at runtime, using its own IAM permissions. To see it yourself after `apply`:

```bash
aws secretsmanager get-secret-value \
  --secret-id "$(terraform output -raw rds_master_password_secret_arn)" \
  --query SecretString --output text
```

Compare this with the older approach of a `db_password` variable marked `sensitive = true`: that hides the value from the terminal, but the password still lands in `terraform.tfstate` and someone has to type it in. Here there is nothing to type and nothing in state. If you need to choose the password yourself, use the `password_wo` write-only argument with an ephemeral value instead (Day 16).

`skip_final_snapshot = true` (set in the root) lets `terraform destroy` delete the database without a final snapshot. That is right for a lab and wrong for real data.

---

## The deployment workflow

Same heartbeat as Day 1, now with a quality gate in front. In a real team the whole sequence runs in the Day 14 CI pipeline on every pull request (plan) and on merge (apply).

```mermaid
flowchart LR
    F["fmt"] --> V["validate"]
    V --> L["tflint / trivy scan"]
    L --> I["init"]
    I --> P["plan"]
    P --> A["apply"]
    A --> VER["verify in console"]
    VER --> D["destroy"]
    style A fill:#e8f5e9,stroke:#2e7d32
    style D fill:#ffebee,stroke:#c62828
```

```bash
# 1. format and static-check (no AWS needed yet)
terraform fmt -check -recursive
terraform init -backend=false     # download providers only, skip the S3 backend
terraform validate

# 2. lint and security scan (optional but recommended)
tflint --init && tflint
trivy config .

# 3. wire up the remote backend (your bucket) and download providers
terraform init -reconfigure -backend-config="bucket=YOUR-STATE-BUCKET"

# 4. preview - read every created/changed/destroyed line
terraform plan -out=tfplan

# 5. build it
terraform apply tfplan

# 6. verify (below), then tear it down when done
terraform destroy
```

---

## Hands-On Lab: build the whole environment

**Prereqs:** `aws configure` done, Terraform 1.11 or newer (the notes were checked with 1.17.3), a versioned S3 bucket for state, and an EC2 key pair in `us-east-1` (EC2 console -> Key Pairs).

> **Cost warning:** this lab creates a NAT gateway, two EC2 instances and an RDS database. They cost money for every hour they exist. Do the whole lab in one sitting and finish with `terraform destroy`.

```bash
# 1. Go to the project
cd day17-capstone/project

# 2. Edit terraform.tfvars (it holds no secrets, so it is committed):
#      your_ip  = "<your public IP>/32"     e.g. from: curl ifconfig.me
#      key_name = "<your key pair name>"
#    There is no password to set: RDS creates it (Module 4).

# 3. Quality gate
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
trivy config .

# 4. Init against YOUR state bucket and preview
terraform init -reconfigure -backend-config="bucket=YOUR-STATE-BUCKET"
terraform plan -out=tfplan

# 5. Build - roughly 5-10 minutes, RDS is the slow part
terraform apply tfplan

# 6. Verify (see below)
terraform output

# 7. Clean up so you stop paying
terraform destroy
```

**Success check:**
- `terraform output frontend_public_ip` returns an address; open `http://<that address>` in a browser and you see "Frontend Server Running" (give the user data script a couple of minutes after the apply).
- In the console, the VPC has 2 public + 2 private subnets across 2 AZs, one IGW, one NAT.
- The RDS instance shows "Publicly accessible: No" and "Encryption: Enabled", and `terraform output rds_master_password_secret_arn` returns a Secrets Manager ARN.
- The database security group's inbound rule lists the backend security group as the source, not a CIDR.
- Every resource carries the `Project`, `Environment` and `ManagedBy` tags from `default_tags`.
- Read the password with the `aws secretsmanager get-secret-value` command from Module 4, then search `terraform state pull` for it: it is not there, because Terraform never received it.
- After `destroy`, the VPC, instances, and RDS are all gone. The S3 state bucket remains, because it was created outside this config.

---

## Good-practices checklist (all applied here)

| Practice | How the capstone does it |
|---|---|
| Consistent tags | `default_tags` in the provider block, plus a `Name` tag on each resource |
| Encryption everywhere | EBS `encrypted = true`, RDS `storage_encrypted = true`, S3 state `encrypt = true` |
| Least-privilege SGs | Backend and database accept traffic from a source SG, not `0.0.0.0/0` |
| No secrets in code, tfvars or state | `manage_master_user_password = true`; the password lives only in Secrets Manager |
| No hardcoded AMIs | `data.aws_ami` lookup in the root, passed to both EC2 module calls |
| Pinned versions | `required_version = ">= 1.11"`, provider `~> 6.0`, committed `.terraform.lock.hcl` |
| Remote, locked state | S3 backend with `use_lockfile = true` |
| Private data tier | RDS `publicly_accessible = false`, private subnets only |
| IMDSv2 enforced | `metadata_options { http_tokens = "required" }` |
| State and plans out of Git | The repo `.gitignore` covers state, `.terraform/`, plan files and secret tfvars |

The relevant part of the course repo's `.gitignore`:

```
.terraform/
*.tfstate
*.tfstate.*
tfplan
*.tfplan
secret.tfvars
secrets.tfvars
*.secret.tfvars
*.auto.tfvars
```

`terraform.tfvars` is not on that list on purpose: it holds only sizes, names and your IP, and reviewers should see changes to it (Day 11). `.terraform.lock.hcl` is not on it either: commit it (Day 2).

---

## Extension ideas (where to go next)

- **Add an ALB + Auto Scaling Group.** Replace the single frontend instance with a launch template + `aws_autoscaling_group` behind an `aws_lb`, so the frontend self-heals and scales. The SGs barely change.
- **Template the frontend page.** Rename the script to `frontend_userdata.sh.tftpl` and use `templatefile()` (Day 6) to write the backend's private IP into the page, so you can see the two tiers are connected.
- **Multi-environment (Day 11).** Add `environments/dev` and `environments/prod` folders that call these same modules with their own tfvars and their own state key.
- **Automated tests (Day 13).** Add a `tests/` folder with `mock_provider "aws" {}` and assert that the database is never publicly accessible and the frontend SG opens exactly 80 and 443. It runs offline, with no AWS account.
- **CI/CD (Day 14).** Wire fmt -> validate -> plan -> apply into the Day 14 workflow: plan on pull request, save the plan on merge, apply it after approval.
- **Tighten egress.** All three security groups allow all outbound traffic. Try limiting the database group's egress and check that nothing breaks.

---

## Common Mistakes

1. **Using DynamoDB for state locking.** S3 native locking (`use_lockfile = true`) was added in Terraform 1.10 and became generally available in 1.11, which also deprecated the DynamoDB arguments. You do not need a DynamoDB table; remove it if you copied an old backend block.
2. **Putting the DB password in `.tf` or `.tfvars`.** A password in Git history is a breach, and even a `sensitive` variable ends up in state. Use `manage_master_user_password = true` (or `password_wo` with an ephemeral value).
3. **Opening the database security group to a CIDR.** The database SG should list the backend SG as its only source. If you see `cidr_blocks` on a database rule, tighten it.
4. **Putting the RDS in public subnets or `publicly_accessible = true`.** Databases belong in private subnets, unreachable from the internet.
5. **Leaking resources into the root module.** The root should only call modules and wire outputs to inputs. Raw `aws_instance`/`aws_vpc` blocks in the root defeat the point of modules.
6. **Forgetting the state bucket must exist before `init`.** The S3 backend cannot create its own bucket; bootstrap it once, and pass its name with `-backend-config`.
7. **Leaving the lab running.** The NAT gateway and RDS bill by the hour. `terraform destroy` when you are done.

---

## Quick Self-Check

1. In this architecture, which tier is the only one reachable from the internet, and how do the private tiers reach the internet outbound?
2. How does the database security group stay least-privilege without listing any CIDR block?
3. What replaced DynamoDB for state locking, and which Terraform versions introduced it and made it generally available?
4. Where does the database password come from, and why is that better than a `db_password` variable in `terraform.tfvars`?
5. Why does the root look up the AMI with `data.aws_ami` and pass it to the EC2 module, instead of hardcoding an AMI ID?
6. `backend.tf` has no `bucket` argument. How does Terraform learn which bucket to use?

<details>
<summary>Answers</summary>

1. Only the frontend tier in the public subnet is reachable from the internet (via the IGW). The private backend and database tiers reach the internet outbound only through the NAT gateway, and nothing can initiate a connection to them from outside.
2. Its ingress rule sets `security_groups = [aws_security_group.backend.id]` instead of `cidr_blocks`. Only instances attached to the backend security group can connect - no IP range is opened.
3. Native S3 state locking via `use_lockfile = true`. It was added in Terraform 1.10 and became generally available in 1.11, which also deprecated the DynamoDB arguments. It writes a `.tflock` object next to the state in the same bucket.
4. RDS generates it and stores it in AWS Secrets Manager because of `manage_master_user_password = true`. Terraform never sees it, so it is not in code, not in tfvars, not in Git and not in state. A `db_password` variable would have to be typed or stored somewhere, and its value would be written to state even if marked `sensitive`.
5. AMI IDs are region-specific and get retired over time. `data.aws_ami` finds the newest matching Amazon Linux 2023 image in the current region, and doing it once in the root means the frontend and backend boot the same image.
6. It is a partial backend configuration: you pass the bucket at init time with `terraform init -backend-config="bucket=YOUR-STATE-BUCKET"`.
</details>

---

## Summary

- You built a real 3-tier AWS environment - public frontend, private backend, private encrypted database - entirely as code.
- Every earlier lesson showed up: variables and outputs, remote state with native locking and encryption, `count` and `dynamic`, one module reused twice, and a database password that never touches Terraform.
- Security is baked in: least-privilege SGs by reference, encryption at rest everywhere, no public database, no secrets in code or state, no hardcoded AMIs, pinned versions.
- The workflow is a quality gate - fmt, validate, lint/scan, init, plan, apply, verify, destroy - and it drops straight into a CI/CD pipeline.

### You have completed the course

Seventeen days ago you launched a single server by hand. Today you stood up a production-shaped, multi-tier environment from an empty folder with one `apply`. That is a genuine platform-engineering skill.

| You can now... | Interview topic you can speak to |
|---|---|
| Design and code a multi-tier VPC | Public vs private subnets, IGW vs NAT, route tables |
| Compose infrastructure from modules | Reuse, inputs/outputs, root-as-table-of-contents |
| Manage shared, locked remote state | S3 backend, `use_lockfile`, why state matters |
| Handle secrets safely | `manage_master_user_password`, ephemeral values, write-only arguments, state encryption |
| Apply least-privilege networking | SG-to-SG references, no wide-open CIDRs |
| Keep code clean and safe | fmt/validate, tflint/Trivy, version pinning, lock file, `.gitignore` |
| Ship through automation | plan-on-PR, apply-on-merge CI/CD pipelines |

Take the capstone, add an ALB and Auto Scaling Group, wire it into a pipeline, and you have a portfolio project worth talking about. Well done.

**Back to:** [Terraform course home](../README.md)

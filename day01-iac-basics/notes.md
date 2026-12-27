# Day 1 - Infrastructure as Code and Your First Server

> **Goal:** understand what Infrastructure as Code (IaC) is and why teams use it, install Terraform, and launch your first real cloud server by describing it in a file - no clicking around a web console.

> **Interactive demo:** [Terraform Workflow animation](https://siva9800.github.io/devops-animations/terraform/terraform-workflow.html) - step through Write, Init, Plan, Apply, Destroy.

---

## What problem does this solve?

Imagine setting up a server by hand in the AWS web console: you click through 30 screens, pick a region, choose a size, attach security rules. It works.

Now your manager says: *"Great - build me 10 more exactly like it, one for the test team, and recreate the whole thing in Europe."*

Doing that by hand is slow, error-prone, and impossible to reproduce exactly - nobody remembers every button they clicked. If the server breaks, no one knows how it was built.

**Infrastructure as Code (IaC)** fixes this. Instead of clicking, you write a text file that describes the infrastructure you want. A tool (Terraform) reads that file and builds it - the same way, every time. Need 10 copies? Change one number. Need to delete everything cleanly? One command.

---

## Learning Objectives

By the end of Day 1 you will be able to:
- Explain what Infrastructure as Code is and why teams adopt it.
- Describe the difference between the declarative and imperative approaches.
- Install Terraform and confirm it works.
- Write your first `.tf` file to define an AWS EC2 instance.
- Run the core workflow: `init`, `plan`, `apply`, `destroy`.
- Keep code clean with `terraform fmt` and `terraform validate`.

---

## Real-world analogy: an IKEA instruction sheet

Think about buying a bookshelf from IKEA.

- The instruction sheet is the same for everyone. Follow it and you always get the exact same bookshelf, whether you build it in New York or Tokyo.
- You do not memorise "insert screw, turn four times, repeat." The sheet describes the finished furniture and you follow it.
- Lost a shelf? Grab the sheet and rebuild it identically.

**Terraform is your IKEA instruction sheet for cloud infrastructure.** Your `.tf` files describe the finished result. Anyone (or any computer) following them builds identical infrastructure, anywhere, every time.

---

## Declarative vs imperative: ordering a pizza

This is the single most important idea in Terraform, so let us make it stick.

| Style | What you say | Example |
|---|---|---|
| **Imperative** (step by step) | You give every instruction, in order | "Get dough. Spread sauce. Add cheese. Bake 12 minutes at 220 C." |
| **Declarative** (describe the end result) | You describe what you want; the tool figures out the steps | "I want one large Margherita pizza." |

Terraform is **declarative**. You do not tell it how to build a server step by step. You write "I want one t3.micro EC2 instance" and Terraform works out every API call needed to make that true. Even better: if the server already exists exactly as described, Terraform does nothing - it only changes what differs from your description.

---

## Where Terraform fits among IaC tools

Terraform is not the only IaC tool, and interviewers like to hear that you know the landscape.

| Tool | Scope | Style | Note |
|---|---|---|---|
| **Terraform** | Any cloud (AWS, Azure, GCP, and 1000+ providers) | Declarative | The industry standard for provisioning; cloud-agnostic |
| OpenTofu | Any cloud (uses the same providers) | Declarative, same HCL | Open-source fork of Terraform (MPL-2.0 licence); command is `tofu` |
| CloudFormation | AWS only | Declarative | AWS-native; locked to one cloud |
| Pulumi | Any cloud | Declarative, in real languages (Python, TS) | Same idea, code instead of HCL |
| Ansible | Config management | Procedural | Great for configuring servers, weaker for provisioning |

> **One line for interviews:** Terraform *provisions* infrastructure (creates the servers/networks) declaratively and cloud-agnostically; tools like Ansible *configure* what runs on it.

### Terraform, OpenTofu, and licences

You will see the name OpenTofu in job posts and blog articles, so here is the short story.

- **Terraform changed its licence.** From version 1.6.0 onwards, Terraform is released under the **Business Source License 1.1 (BSL)**, not an open-source licence. The licensor named in Terraform's `LICENSE` file is IBM. The licence lets you use Terraform in production, including at your job to manage your company's infrastructure. What it forbids is offering Terraform to others as a hosted or embedded product that competes with IBM's paid versions.
- **OpenTofu is the open-source fork.** OpenTofu started from the last Terraform code that was still open source and continues it as a separate project under the open-source **MPL-2.0** licence. The latest release is 1.13.13 (22 December 2026, checked on its GitHub releases page on 27 December 2026).
- **It feels almost the same.** OpenTofu reads the same `.tf` files and works with the same providers (for example `hashicorp/aws`). You type `tofu init`, `tofu plan`, `tofu apply` instead of `terraform ...`. It also has features Terraform does not, for example built-in encryption of the state file (since OpenTofu 1.7).
- **They are drifting apart.** Each project now adds features on its own schedule. This course teaches Terraform. If you later use OpenTofu, check the OpenTofu docs before you assume a newer Terraform feature (for example the actions you meet on Day 9) exists there.

Analogy: two restaurants that started from the same recipe book. The menus still overlap a lot, but each kitchen now adds its own dishes.

> **One line for interviews:** "Terraform moved to the BSL licence at 1.6; OpenTofu is the MPL-licensed fork that stays open source. The HCL is mostly the same, but the two projects now add features separately."

---

## Installing Terraform

Terraform is a single program. Install it, then check the version. The macOS and Linux commands below are copied from the official install page, [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) (checked 27 December 2026). If they ever differ, trust that page.

**Windows:** the official page offers a binary download only.
1. Download the AMD64 zip from the install page (most laptops; pick ARM64 only on an ARM Windows machine).
2. Unzip it. Inside is one file, `terraform.exe`.
3. Move `terraform.exe` into a folder of your choice (for example `C:\tools\terraform`) and add that folder to your `PATH` environment variable.
4. Open a **new** PowerShell window and run:
```powershell
terraform -version
```
If you work inside WSL (Ubuntu on Windows), follow the Linux steps instead, inside WSL.

**macOS (Homebrew):**
```bash
brew tap hashicorp/tap
brew install hashicorp/tap/terraform
terraform -version
```

**Linux (Ubuntu/Debian):**
```bash
wget -O - https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(grep -oP '(?<=UBUNTU_CODENAME=).*' /etc/os-release || lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt update && sudo apt install terraform
terraform -version
```

What the long `echo` line does: it adds HashiCorp's package repository to apt. `$(dpkg --print-architecture)` fills in your CPU type (amd64 or arm64), and the `grep ... /etc/os-release` part fills in your Ubuntu release name (for example `resolute` on Ubuntu 26.04), falling back to `lsb_release -cs` if that line is missing.

If `terraform -version` prints `Terraform v1.17.3` or newer, you are ready. (1.17.3 was the latest stable release on 27 December 2026.)

You also need **AWS credentials** so Terraform can talk to your account. The cleanest way for local work is the AWS CLI:
```bash
aws configure
# It asks for: Access Key ID, Secret Access Key, default region, output format
```
> Never type AWS keys directly into a `.tf` file. More on this in Common Mistakes, and a full treatment on Day 16.

---

## The Terraform workflow (the heartbeat of everything)

Almost everything you do in Terraform follows the same rhythm. Memorise it.

```mermaid
flowchart LR
    W["Write<br/>create .tf files"] --> I["terraform init<br/>download providers"]
    I --> P["terraform plan<br/>preview changes"]
    P --> A["terraform apply<br/>build it for real"]
    A --> D["terraform destroy<br/>tear it all down"]
    style W fill:#e3f2fd,stroke:#1565c0
    style I fill:#fff3e0,stroke:#e65100
    style P fill:#f3e5f5,stroke:#6a1b9a
    style A fill:#e8f5e9,stroke:#2e7d32
    style D fill:#ffebee,stroke:#c62828
```

| Command | Plain-English meaning |
|---|---|
| `terraform init` | "Get ready." Downloads the plugins (providers) your code needs, such as AWS. Run once per project, and again when you add a new provider or module. |
| `terraform plan` | "Show me what you are about to do." A dry-run preview. Nothing is created or deleted. Always read this before applying. |
| `terraform apply` | "Do it." Builds or changes real infrastructure. Shows the plan again and asks you to type `yes`. |
| `terraform destroy` | "Clean up." Deletes everything Terraform created so you stop paying for it. |

Two more tidiness commands you will use constantly:

| Command | Meaning |
|---|---|
| `terraform fmt` | Auto-formats your `.tf` files (consistent spacing and indentation), like a code beautifier. |
| `terraform validate` | Checks your code for syntax and internal errors before you run plan or apply. Fast sanity check. |

---

## Your first Terraform file

Create a folder, and inside it a file called `main.tf`:

```hcl
# Tell Terraform which cloud we are using
provider "aws" {
  region = "us-east-1"
}

# Look up the latest Amazon Linux image (never hardcode an AMI - see below)
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

# Describe the server we want
resource "aws_instance" "my_first_server" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro" # a small, cheap size

  tags = {
    Name = "my-first-terraform-server"
  }
}
```

Reading it block by block, in plain English:

- `provider "aws" { ... }` - "I am using Amazon Web Services, in the us-east-1 region." The provider is the adapter that lets Terraform speak AWS's language.
- `data "aws_ami" "amazon_linux" { ... }` - "Look up an existing thing." A `data` block reads information from AWS; it does not create anything. Here it finds the newest Amazon Linux image.
- `resource "aws_instance" "my_first_server" { ... }` - "Create a virtual server." `aws_instance` is the resource type; `my_first_server` is your nickname for it, used only inside your own code (AWS never sees this name).
- `ami` - the Amazon Machine Image: the operating-system template the server boots from.
- `instance_type` - the size and power of the machine. `t3.micro` is one of the small sizes AWS lists on its EC2 free tier page (older tutorials use `t2.micro`, which is not on that list). The free tier now works on credits, so check the [AWS free tier page](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-free-tier-usage.html) for what your own account gets, and always destroy lab servers when you finish.
- `tags` - friendly labels. `Name` is what you see in the AWS console.

### Why you must not hardcode an AMI like `ami-0c55b159cbfafe1f0`

Older tutorials hardcode an AMI ID. Avoid it, because AMI IDs are:
- **Region-specific** - the same ID does not exist in another region, so your code breaks the moment you switch regions.
- **Time-sensitive** - Amazon retires and replaces images, so a hardcoded ID slowly goes stale and may stop working.

The `data "aws_ami"` block above finds the newest matching image in whatever region you choose, so the same code works in `us-east-1`, `eu-west-1`, or any other region. (An alternative is to store the AMI ID in a variable, one per region; variables arrive on Day 3.)

### The catch: "newest" keeps changing

"Find the newest image" is great on day one, but think about what happens a few weeks later. Amazon publishes updated Amazon Linux images regularly. The next time you run `terraform plan`, the `data` block finds a **newer** image with a **different** AMI ID. Your server was built from the old one, so Terraform sees a difference.

An EC2 instance cannot swap its boot image in place. Changing `ami` means **replacing** the server: Terraform plans to destroy it and build a new one. On a lab server that is harmless. On a real server it means the old machine, and anything stored on its disk, is gone.

Analogy: you asked a shop for "the latest model of this phone". Next month a newer model comes out, and the shop offers to take your phone away and hand you the new one. Fine if you wanted that, a shock if you did not.

So when you read a plan, watch for this line on an instance you did not mean to touch:
```
  # aws_instance.my_first_server must be replaced
```
with the `ami` value changing from one ID to another underneath it. Day 9 shows the two standard fixes: tell Terraform to ignore AMI changes on a running server (`ignore_changes = [ami]`), or pin the AMI ID in a variable and change it on purpose when you want to upgrade.

---

## Common Mistakes

1. **Committing `terraform.tfstate` or secrets to Git.** The state file can contain sensitive data, and credentials never belong in version control. Add a `.gitignore`:
   ```
   *.tfstate
   *.tfstate.*
   .terraform/
   secrets.tfvars
   *.secret.tfvars
   ```
   Ordinary `.tfvars` files (sizes, counts, names) are committed so teammates can review them (Day 11). Secret values go in a file Git ignores, or better, in environment variables (Day 16).
2. **Hardcoding AWS access keys in `.tf` files.** Anyone who sees your code (or your Git history) now controls your account. Use `aws configure`, environment variables, or IAM roles instead (Day 16).
3. **Forgetting `terraform init`.** Skipping it gives "provider not installed" errors. When in doubt, init.
4. **Running `apply` without reading `plan`.** The plan tells you what will be created, changed, or destroyed. Skipping it is how people accidentally delete production.
5. **Hardcoding a stale AMI ID.** Use a `data` lookup or a variable.

---

## Hands-On Lab: launch and destroy your first server

Make sure `aws configure` is done first.

```bash
# 1. Make a project folder
mkdir my-first-tf && cd my-first-tf

# 2. Create main.tf with the provider + data + resource blocks from this lesson

# 3. Tidy and sanity-check
terraform fmt
terraform validate

# 4. Download the AWS provider
terraform init

# 5. Preview what will happen (read it)
terraform plan

# 6. Build it for real - type yes when prompted
terraform apply

# 7. Open the EC2 dashboard in the AWS console. Your server is there.

# 8. Clean up so you are not billed - type yes when prompted
terraform destroy
```

**Success check:** after `apply` you see an instance named `my-first-terraform-server` in EC2. After `destroy` it is gone.

---

## Quick Self-Check

1. In one sentence, what is Infrastructure as Code?
2. Is Terraform declarative or imperative? Explain using the pizza analogy.
3. What does `terraform init` do, and how often do you run it?
4. Why should you never hardcode an AMI ID like `ami-0c55b159cbfafe1f0`?
5. Name one thing that must be kept out of Git, and why.
6. What is OpenTofu, and how is its licence different from Terraform's?
7. Your server was built from `data.aws_ami.amazon_linux.id` a month ago. Today `terraform plan` says the server "must be replaced", and you changed nothing. What most likely happened?

<details>
<summary>Answers</summary>

1. Defining and managing your infrastructure in text files that a tool turns into real resources, repeatably.
2. Declarative - you describe the end result ("one Margherita pizza" / "one t3.micro server") and Terraform figures out the steps.
3. It downloads the providers (and modules) your code needs; run it once per project and again whenever you add a new provider or module.
4. AMI IDs are region-specific and get retired over time, so hardcoding one makes your code fragile and non-portable. Use a `data "aws_ami"` lookup or a variable.
5. `*.tfstate` files (may contain secrets) and any credentials or secret `.tfvars` files: they are sensitive and must never be public.
6. OpenTofu is an open-source fork of Terraform. It uses the MPL-2.0 licence; Terraform 1.6.0 and later use the Business Source License (BSL 1.1), which allows production use but not offering Terraform as a competing hosted or embedded product. The HCL is mostly the same, and you run `tofu` instead of `terraform`.
7. Amazon published a newer image, so the `data` lookup now returns a different AMI ID. Changing `ami` forces a new instance, so Terraform plans to replace the server. Fix it with `ignore_changes = [ami]` or a pinned AMI variable (Day 9).
</details>

---

## Summary

- IaC means describing your infrastructure in text; a tool builds it identically every time (your IKEA instruction sheet).
- Terraform is declarative - you order the pizza, you do not cook it - and cloud-agnostic.
- The core loop is Write, init, plan, apply, destroy, with `fmt` and `validate` to stay clean.
- A `resource` block creates things; a `data` block looks things up (use it to fetch a fresh AMI instead of hardcoding). Remember the catch: when the newest AMI changes, Terraform wants to replace the server (fixes on Day 9).
- OpenTofu is the MPL-licensed open-source fork of Terraform; Terraform itself is under the BSL licence since 1.6.
- Keep state files and secrets out of Git.

**Next up ->** [Day 2 - HCL, Resources, and Dependencies](../day02-hcl-resources/notes.md)

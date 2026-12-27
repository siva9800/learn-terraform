# Day 14 - CI/CD for Terraform

> **Goal:** stop running `terraform apply` from your laptop. Learn the industry-standard pipeline pattern - plan on every Pull Request, apply only on merge to main - and build a complete GitHub Actions workflow that authenticates to AWS with OIDC (no stored keys), saves the plan on `main`, shows it to a human approver, and applies exactly that saved plan file.

---

## What problem does this solve?

Right now you probably run Terraform like this: you edit a `.tf` file on your laptop, you type `terraform apply`, you squint at the plan, and you type `yes`. It works - for you, today.

Now imagine a real team. Five engineers all have AWS admin keys sitting in `~/.aws/credentials`. Anyone can apply at any time. Two people apply different changes an hour apart and nobody reviewed either one. When production breaks, there is no record of who changed what, or why. Someone runs `apply` against the wrong environment because their laptop was pointed at prod. A key leaks from a laptop and now an attacker has permanent access.

This is the exact problem CI/CD solves. Instead of applying from laptops, **a pipeline applies for you.** Every change becomes a Pull Request that a teammate reviews. The plan is posted for everyone to see. Apply only happens after the PR is merged, on a trusted server, using short-lived credentials that expire in an hour. Every action is logged.

**CI/CD turns Terraform from a personal tool into a team process with review, audit, and consistency built in.** This is *the* most common advanced Terraform interview topic, so we will go deep.

---

## Learning Objectives

By the end of Day 14 you will be able to:
- Explain why teams automate Terraform instead of running `apply` from a laptop.
- Describe the standard pattern: `plan` on every Pull Request, `apply` only on merge to main.
- List the pipeline stages: checkout, setup, fmt, init, validate, lint/scan, plan, gate, apply.
- Explain why you save a plan with `-out=tfplan` and apply that exact file.
- Authenticate CI to AWS with OIDC (a temporary IAM role) instead of storing long-lived keys, with a separate, smaller role for plans than for applies.
- Use remote state (S3) so the pipeline and humans share one state file.
- Add a manual approval gate for production using GitHub Environments.
- Write a complete, correct GitHub Actions workflow.
- Set up scheduled drift detection.

---

## Real-world analogy: the building inspector

Think about constructing a building.

- **Plan on a Pull Request = the inspector reviews the blueprint.** Before a single brick is laid, an independent inspector looks at the drawings and says "yes, this is safe" or "no, change this." The `terraform plan` posted on your PR *is* that blueprint. Your teammate reviews exactly what will change before anything is built.
- **Apply on merge = construction only starts after sign-off.** Nobody pours concrete until the blueprint is stamped and approved. Merging the PR is the stamp; only then does the pipeline `apply`.
- **OIDC = a temporary visitor badge, not a permanent master key.** You do not hand every contractor a permanent key to the building. You give them a badge that works for today and expires tonight. OIDC gives the pipeline a badge that lasts about an hour, instead of a master key (a long-lived AWS access key) that could be copied and used forever.

Keep these three pictures in mind. Everything below is just the mechanics of making them real.

---

## The standard pattern: plan on PR, apply on merge

This is the single most important idea in the whole lesson. Interviewers ask it directly.

```mermaid
flowchart TD
    Dev["Engineer edits .tf<br/>and opens a Pull Request"] --> PR{Pull Request}
    PR -->|"CI runs terraform plan"| Plan["Plan posted as a<br/>PR comment for review"]
    Plan --> Review["Teammate reviews<br/>the exact changes"]
    Review -->|"Approve and merge"| Main["Change merged to main"]
    Review -->|"Request changes"| Dev
    Main -->|"CI runs terraform apply"| Apply["Infrastructure changed<br/>for real"]
    style PR fill:#fff3e0,stroke:#e65100
    style Plan fill:#f3e5f5,stroke:#6a1b9a
    style Review fill:#e3f2fd,stroke:#1565c0
    style Apply fill:#e8f5e9,stroke:#2e7d32
```

| Trigger | What runs | Why |
|---|---|---|
| **Open / update a Pull Request** | `terraform plan` (read-only preview) | Let a human review the exact change before anything happens. Nothing is created. |
| **Merge to `main`** | `terraform apply` | The change is now approved and part of the trusted branch, so build it for real. |

Read that table twice. **Plan is safe and happens on every PR. Apply is dangerous and happens only after review and merge.** The `main` branch becomes the single source of truth: what is on `main` is what is deployed.

---

## Why automate at all? (the interview list)

| Problem with laptop applies | How CI/CD fixes it |
|---|---|
| No review - anyone applies anything | Every change is a PR someone must approve |
| No record of who changed what | The pipeline logs every plan and apply; Git shows who merged |
| Inconsistent - works on my machine | One pipeline, one Terraform version, one environment, every time |
| Long-lived AWS keys on many laptops | OIDC gives short-lived credentials; no keys stored anywhere |
| Easy to apply to the wrong environment | The pipeline is wired to one environment deliberately |
| Two people apply at once and clash | Merges are serialized; remote state locking prevents overlap |

> **One line for interviews:** "We never apply from laptops. Plan runs on every PR for review, apply runs only on merge to main, CI authenticates with OIDC not stored keys, and we apply the exact saved plan that was reviewed."

---

## The pipeline stages

A good Terraform pipeline runs these stages in order. The early ones are cheap sanity checks; the expensive, dangerous one (apply) is last and gated.

```mermaid
flowchart LR
    C["checkout"] --> S["setup-terraform"]
    S --> F["fmt -check"]
    F --> I["init<br/>(remote backend)"]
    I --> V["validate"]
    V --> L["tflint /<br/>security scan"]
    L --> P["plan<br/>-out=tfplan"]
    P --> G{"gate:<br/>merge +<br/>approval"}
    G -->|approved| A["apply tfplan"]
    style F fill:#fff3e0,stroke:#e65100
    style P fill:#f3e5f5,stroke:#6a1b9a
    style G fill:#e3f2fd,stroke:#1565c0
    style A fill:#e8f5e9,stroke:#2e7d32
```

| Stage | Command | Purpose |
|---|---|---|
| Checkout | `actions/checkout` | Pull the repository code into the runner. |
| Setup Terraform | `hashicorp/setup-terraform` | Install a pinned Terraform version on the runner. |
| Format check | `terraform fmt -check` | Fail if code is not formatted. Keeps the codebase clean. |
| Init | `terraform init` | Download providers and connect to the remote backend (S3). |
| Validate | `terraform validate` | Catch syntax and internal errors fast. |
| Lint / scan | `tflint`, `trivy config .` / `checkov` | Catch bad practices and insecure settings before apply. (`tfsec` is deprecated; its project tells users to move to Trivy.) |
| Plan | `terraform plan -out=tfplan` | Preview changes and save the plan to a file. |
| Gate | merge + environment approval | A human must approve before prod apply. |
| Apply | `terraform apply tfplan` | Apply the exact saved plan. |

---

## Saving and applying the SAME plan (`-out`)

This is subtle and heavily tested, so slow down here.

When you run `terraform plan`, Terraform looks at the world *right now* and works out what to change. If you then run a plain `terraform apply`, it looks at the world *again* - and the world may have changed in between. The apply could do something different from what you reviewed.

The fix is to save the plan to a file and apply that exact file:

```bash
# On the PR: produce a plan and write it to a file called tfplan
terraform plan -out=tfplan

# On merge: apply that exact file - no re-planning
terraform apply tfplan
```

- `terraform plan -out=tfplan` writes the full, concrete set of changes into a binary file named `tfplan`.
- `terraform apply tfplan` applies **exactly** those changes - it does not re-plan, does not re-evaluate, and does not prompt for `yes` (a saved plan is treated as already approved).

**Why this matters:** the person who approves the change reviewed a specific plan. Applying that saved plan guarantees the pipeline does precisely what was reviewed - no surprises, no drift between review and apply. If you re-plan at apply time, you might apply something nobody looked at.

Two facts about plan files that you must know before you put them in a pipeline:

1. **A saved plan goes stale.** If anything changes the state after the plan was made (another apply, another merge), Terraform refuses the old plan. Real output from Terraform 1.17.3:
   ```
   Error: Saved plan is stale

   The given plan file can no longer be applied because the state was changed by
   another operation after the plan was created.
   ```
   That is a safety net, not a bug: re-run the pipeline to get a fresh plan and review it again.
2. **A plan file holds secret values in readable form.** In a test with a variable marked `sensitive = true`, the value was readable inside the `tfplan` file. Treat plan files like state: keep them as short-lived build artifacts, never commit them (this course's `.gitignore` ignores `tfplan` and `*.tfplan`), and never post one publicly.

> In real pipelines the `tfplan` file is saved as a build **artifact** by the plan job and downloaded by the apply job, so the exact plan the approver read is the one that gets applied. The workflow below does that.

---

## Authentication without long-lived keys: OIDC

Here is the old, bad way and the modern, good way.

**Old way (avoid):** create an AWS access key, paste it into GitHub as a secret (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`), and the pipeline uses it. The problem: that key is **long-lived**. It sits in your settings forever. If it leaks, an attacker has your account until someone remembers to rotate it. You also have to rotate it manually.

**Modern way (OIDC):** GitHub Actions proves its identity to AWS using a signed token, and AWS hands back **temporary** credentials that expire in about an hour. Nothing secret is stored in GitHub at all.

```mermaid
sequenceDiagram
    participant GH as GitHub Actions
    participant AWS as AWS IAM (OIDC trust)
    GH->>AWS: "I am the pipeline for repo X, branch main" (signed token)
    AWS->>AWS: Check the trust policy on the IAM role
    AWS-->>GH: Temporary credentials (expire in ~1 hour)
    GH->>AWS: terraform apply using temp credentials
```

| | Stored access keys | OIDC role |
|---|---|---|
| Credential lifetime | Forever (until rotated) | ~1 hour |
| Stored in GitHub | Yes (a secret) | No - nothing stored |
| Blast radius if leaked | Full account, indefinitely | Expires almost immediately |
| Rotation | Manual | Automatic (every run) |
| Scoped to a repo/branch | No | Yes, via the trust policy |

You wire this up with `aws-actions/configure-aws-credentials@v6`, passing `role-to-assume` (an IAM role ARN) instead of any keys. The IAM role's trust policy is configured to trust GitHub's OIDC provider for your specific repository. **OIDC is the current best practice; storing AWS keys as secrets is considered legacy.**

---

## Remote state in CI (ties to Day 5)

The pipeline runs on a fresh, throwaway server every time. If your state were a local `terraform.tfstate` file, it would vanish the moment the job ended - and humans and the pipeline would each have their own conflicting copy.

So CI **requires** a remote backend. The state lives in S3 with S3 native locking (`use_lockfile = true`, generally available since Terraform 1.11), and both the pipeline and any human share that one state file. Older tutorials use a DynamoDB lock table; Terraform 1.11 deprecated those DynamoDB arguments, so do not add one to a new project.

```hcl
terraform {
  backend "s3" {
    bucket       = "my-team-tf-state"
    key          = "prod/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true # S3 native state locking (added in 1.10, GA in 1.11)
  }
}
```

When the pipeline runs `terraform init`, it connects to this backend. State locking means if two runs happen at once, the second one **fails straight away** with `Error acquiring the state lock` instead of corrupting state. It does not wait unless you ask it to with `-lock-timeout`, for example `terraform apply -lock-timeout=5m tfplan`. In CI, the workflow below also uses a `concurrency` group so two applies never start at the same time. This is exactly the remote state you set up on Day 5 - CI is the reason it is not optional in a real team.

---

## GitHub Environments: a manual approval gate for prod

Merging to `main` triggers the apply job - but you may want a human to click "Approve" before the pipeline touches production.

GitHub **Environments** provide this. You create an environment named `production`, add yourself (or a team) as a **required reviewer**, and tell the apply job it runs in that environment. Now, when the apply job starts, GitHub pauses it and waits for an approver to click a button. Nothing applies until someone does.

This gives you: merge-to-main triggers the run, but a named human still signs off before prod changes. It is the "stamp the blueprint" step made explicit.

---

## Two roles: a small one for plan, a bigger one for apply

A `plan` looks harmless because it changes no infrastructure. But a plan **runs the code in the pull request**. Anyone who can open a PR can put an `external` data source or a provider setting in the code, and it executes with the pipeline's credentials during `plan`. If the plan job holds the same wide role as the apply job, then every PR author can effectively do anything that role can do.

So real teams split the credentials:

| | Plan role | Apply role |
|---|---|---|
| Used by | The `plan` job (PRs and pushes to `main`) | Only the `apply` job |
| AWS permissions | Read-only on the resources (for example the AWS managed `ReadOnlyAccess` policy, or a tighter custom one), plus the state permissions below | The create/update/delete permissions the project really needs |
| Who can assume it (OIDC trust `sub` claim) | `repo:ORG/REPO:pull_request` and `repo:ORG/REPO:ref:refs/heads/main` | Only `repo:ORG/REPO:environment:production` |

The apply role trusts only jobs that run in the `production` **environment**, and that environment has required reviewers. So nothing can use the apply role until a human clicks Approve. The `sub` formats come from GitHub's OIDC docs.

**State permissions both roles need.** With `use_lockfile = true`, even a plan writes and deletes a small lock object next to the state (`<key>.tflock`). The Terraform S3 backend docs list these permissions:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "s3:ListBucket",
      "Resource": "arn:aws:s3:::my-team-tf-state"
    },
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject"],
      "Resource": "arn:aws:s3:::my-team-tf-state/prod/terraform.tfstate"
    },
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      "Resource": "arn:aws:s3:::my-team-tf-state/prod/terraform.tfstate.tflock"
    }
  ]
}
```

The plan role does not write state itself, so you can drop `s3:PutObject` on the state key from the plan role and keep it only for the apply role. It still needs all three actions on the `.tflock` key, or every plan fails at the locking step. If the state bucket uses a KMS key, both roles also need permission to use that key.

---

## The complete GitHub Actions workflow

Save this as `.github/workflows/terraform.yml`. Here is what it does, in order:

1. **On a Pull Request:** the `plan` job runs fmt, init, validate and plan with the read-only plan role, and posts the plan as a PR comment. Nothing is applied. This plan is for code review.
2. **On a push to `main` (the merge):** the `plan` job runs again on the merged code, saves the plan file as an artifact, and writes the plan into the run's summary page.
3. **The `apply` job** needs the `production` environment, so GitHub pauses it until a reviewer approves. The approver reads the plan on the summary page. After approval the job downloads **that exact plan file** and applies it with the apply role.

The PR plan and the `main` plan are usually identical. If someone else merged first, the `main` plan shows the combined change, and that is the one the approver signs off.

```yaml
name: Terraform

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]

permissions:
  contents: read

env:
  TF_VERSION: "1.17.3" # latest Terraform release on 27 Dec 2026
  AWS_REGION: "us-east-1"

jobs:
  # --------- PLAN: every Pull Request, and every push to main ---------
  plan:
    runs-on: ubuntu-latest
    permissions:
      id-token: write      # OIDC
      contents: read       # check out the code
      pull-requests: write # comment the plan on the PR
    steps:
      - name: Checkout
        uses: actions/checkout@v7

      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v4
        with:
          terraform_version: ${{ env.TF_VERSION }}

      - name: Configure AWS credentials (OIDC, plan role)
        uses: aws-actions/configure-aws-credentials@v6
        with:
          role-to-assume: arn:aws:iam::123456789012:role/github-terraform-plan
          aws-region: ${{ env.AWS_REGION }}

      - name: Format check
        run: terraform fmt -check -recursive

      - name: Init
        run: terraform init -input=false

      - name: Validate
        run: terraform validate

      - name: Plan
        run: terraform plan -input=false -no-color -out=tfplan

      - name: Show the plan as text
        id: show
        run: terraform show -no-color tfplan

      - name: Comment the plan on the PR
        if: github.event_name == 'pull_request'
        uses: actions/github-script@v9
        env:
          # The plan text goes in through an environment variable,
          # never pasted into the script itself (see "script injection" below).
          PLAN_TEXT: ${{ steps.show.outputs.stdout }}
        with:
          script: |
            const plan = process.env.PLAN_TEXT.slice(0, 60000); // PR comments have a size limit
            const body = "#### Terraform Plan\n```\n" + plan + "\n```";
            await github.rest.issues.createComment({
              issue_number: context.issue.number,
              owner: context.repo.owner,
              repo: context.repo.repo,
              body: body
            });

      - name: Put the plan on the run summary page for the approver
        if: github.event_name == 'push'
        env:
          PLAN_TEXT: ${{ steps.show.outputs.stdout }}
        run: |
          {
            echo '```'
            echo "$PLAN_TEXT"
            echo '```'
          } >> "$GITHUB_STEP_SUMMARY"

      - name: Save the plan file for the apply job
        if: github.event_name == 'push'
        uses: actions/upload-artifact@v7
        with:
          name: tfplan
          path: tfplan
          retention-days: 1 # plan files contain secrets; keep them briefly

  # --------- APPLY: push to main only, after a human approves ---------
  apply:
    needs: plan
    if: github.event_name == 'push' && github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    environment: production # pauses here until a required reviewer approves
    concurrency:
      group: terraform-apply-production
      cancel-in-progress: false # never cancel an apply halfway
    permissions:
      id-token: write
      contents: read
    steps:
      - name: Checkout
        uses: actions/checkout@v7

      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v4
        with:
          terraform_version: ${{ env.TF_VERSION }}

      - name: Configure AWS credentials (OIDC, apply role)
        uses: aws-actions/configure-aws-credentials@v6
        with:
          role-to-assume: arn:aws:iam::123456789012:role/github-terraform-apply
          aws-region: ${{ env.AWS_REGION }}

      - name: Download the plan the approver read
        uses: actions/download-artifact@v8
        with:
          name: tfplan

      - name: Init
        run: terraform init -input=false

      - name: Apply exactly that plan
        run: terraform apply -input=false tfplan
```

Reading the important parts in plain English:

- `permissions: id-token: write` - the line that makes OIDC possible. Without it, GitHub cannot mint the token AWS needs. It is set per job, so each job gets only what it needs.
- The `plan` job runs on both events; its last steps use `if:` to either comment on the PR or save the plan for apply. The `apply` job has `needs: plan` and runs only on a push to `main`.
- Two roles: `github-terraform-plan` (read-only, any PR) and `github-terraform-apply` (only reachable from the `production` environment).
- `terraform plan -out=tfplan`, upload, download, `terraform apply tfplan` - the reviewed plan file travels from one job to the next. Apply does not re-plan. If the state changed in between, Terraform stops with `Saved plan is stale` and you run the pipeline again.
- `environment: production` - the manual approval gate. `concurrency` makes a second apply wait for the first one to finish.
- Both jobs check out the same commit and run the same Terraform version, and `terraform init` reads the committed `.terraform.lock.hcl`, so the apply job uses exactly the provider versions the plan used. This is one more reason to commit the lock file.
- Action versions (checked 27 Dec 2026): `actions/checkout@v7`, `hashicorp/setup-terraform@v4`, `aws-actions/configure-aws-credentials@v6`, `actions/upload-artifact@v7`, `actions/download-artifact@v8`, `actions/github-script@v9`. Teams with strict supply-chain rules pin each action to a full commit SHA instead of a tag.

### Script injection: why the plan goes through `env`

Older versions of this workflow (and many blog posts) did this:

```yaml
script: |
  const output = `${{ steps.plan.outputs.stdout }}`;   # DANGEROUS
```

GitHub replaces `${{ ... }}` with the text **before** the script runs, so the plan text becomes part of the JavaScript source code. The plan contains values a PR author controls, such as a tag value or a resource name. A value containing a backtick followed by JavaScript would end the string and run as code, inside a job that can write to your pull requests. Passing the text through `env:` and reading `process.env.PLAN_TEXT` keeps it as plain data: the script never changes, whatever the plan says. The same rule applies to `run:` steps: put untrusted `${{ }}` values in `env:` and use `"$VAR"` in the shell.

---

## Drift detection in CI (ties to Day 12)

Someone might change infrastructure by hand in the AWS console, so reality "drifts" away from your code. A scheduled pipeline can catch this automatically.

`terraform plan -detailed-exitcode` returns a special exit code:

| Exit code | Meaning |
|---|---|
| `0` | No changes - reality matches code, no drift |
| `1` | Error |
| `2` | There are changes - **drift detected** |

Run it on a schedule and alert if the exit code is `2`:

```yaml
on:
  schedule:
    - cron: "0 8 * * 1-5" # 08:00 UTC on weekdays

jobs:
  drift:
    runs-on: ubuntu-latest
    permissions:
      id-token: write
      contents: read
    steps:
      - uses: actions/checkout@v7
      - uses: hashicorp/setup-terraform@v4
        with:
          terraform_version: "1.17.3"
      - uses: aws-actions/configure-aws-credentials@v6
        with:
          role-to-assume: arn:aws:iam::123456789012:role/github-terraform-plan # read-only is enough
          aws-region: us-east-1
      - run: terraform init -input=false
      - name: Detect drift
        run: terraform plan -input=false -detailed-exitcode
        # exit code 2 fails the job -> you get notified drift exists
```

If this job fails with exit code 2, you know something changed outside Terraform and can investigate.

---

## Managed alternatives (Day 15 goes deeper)

You do not have to build all of this yourself. Managed platforms handle the pipeline, state, locking, and approvals for you.

| Option | What it is |
|---|---|
| **HCP Terraform** (formerly Terraform Cloud) | HashiCorp's hosted service: remote runs, state, and policy. Full treatment on Day 15. |
| **Atlantis** | Open-source, self-hosted; comments plans on PRs and applies via chat commands. |
| **Spacelift / env0 / Terrateam** | Commercial platforms with policy, drift detection, and multi-cloud governance built in. |

Building your own with GitHub Actions (as above) is common and gives full control; managed tools trade some control for convenience and governance features.

---

## Hands-On Lab: build a plan-on-PR pipeline

You need a GitHub repo with Terraform code and an S3 backend already configured (Day 5).

```bash
# 1. In AWS, create TWO IAM roles trusted by GitHub's OIDC provider:
#    - github-terraform-plan: read-only permissions plus the state and
#      .tflock permissions from this lesson. Trust condition:
#      "token.actions.githubusercontent.com:sub": [
#        "repo:YOUR_ORG/YOUR_REPO:pull_request",
#        "repo:YOUR_ORG/YOUR_REPO:ref:refs/heads/main" ]
#    - github-terraform-apply: the permissions Terraform needs to change
#      things. Trust condition:
#      "token.actions.githubusercontent.com:sub": "repo:YOUR_ORG/YOUR_REPO:environment:production"
#    Copy both role ARNs. Never use "repo:YOUR_ORG/YOUR_REPO:*" for the apply
#    role: that lets any branch or PR assume it.

# 2. In your repo, create the workflow file
mkdir -p .github/workflows
# Paste the complete workflow from this lesson into
# .github/workflows/terraform.yml and put your two role ARNs in it.
# Commit .terraform.lock.hcl too, so CI uses the same provider versions.

# 3. In GitHub, create an Environment named "production" with
#    yourself as a required reviewer (Settings -> Environments).

# 4. Make a change on a branch and open a Pull Request
git checkout -b add-tag
# edit a .tf file, e.g. add a tag
git add . && git commit -m "Add owner tag"
git push -u origin add-tag
# open the PR in GitHub

# 5. Watch the plan job run and post the plan as a PR comment.

# 6. Merge the PR. The plan job runs on main and saves the plan.
#    Open the run, read the plan on its summary page, then approve the
#    apply job and watch it apply that saved plan.
```

**Success check:** the PR shows a Terraform plan comment; after merge and approval, the apply job completes and your change is live - and you never touched an AWS key or ran `apply` from your laptop.

---

## Common Mistakes

1. **Running a plain `terraform apply` in CI instead of applying a saved plan.** The apply re-plans against a possibly-changed world and may do something nobody reviewed. Use `plan -out=tfplan`, pass the file to the apply job as an artifact, then `apply tfplan`.
2. **Storing long-lived AWS keys as GitHub secrets.** Use OIDC with `role-to-assume` - no stored keys, credentials expire in an hour.
3. **Using local state.** CI runs on throwaway servers; without a remote (S3) backend, state is lost and humans and CI diverge. Remote state is mandatory.
4. **Applying on every push including PRs.** Apply must be gated to `main` after review. Guard jobs with `if:` on the event and branch.
5. **Echoing secrets or dumping full plan output publicly.** A plan can contain sensitive values (passwords, keys). Do not print secrets, and be careful where plan output is posted.
6. **No approval gate for prod.** Merge alone should not silently change production. Use a GitHub Environment with a required reviewer.
7. **Pasting `${{ steps.x.outputs.stdout }}` straight into a script.** That is script injection: the text becomes code. Pass it through `env:` and read `process.env.NAME` (or `"$NAME"` in a shell step).
8. **Giving the PR plan job the apply role.** A plan runs code from the PR. Give the plan job a read-only role, and let only the `production` environment assume the apply role.

---

## Quick Self-Check

1. In the standard pattern, what runs on a Pull Request and what runs on merge to main - and why the split?
2. Why do you run `terraform plan -out=tfplan` and then `terraform apply tfplan` instead of a plain `apply`?
3. What is OIDC in this context, and why is it preferred over storing AWS access keys as GitHub secrets?
4. Why must a CI pipeline use a remote backend instead of local state?
5. How does `terraform plan -detailed-exitcode` help with drift detection?
6. Why does the workflow pass the plan text to `github-script` through `env:` instead of writing `${{ steps.show.outputs.stdout }}` inside the script?
7. Why should the plan job use a different AWS role from the apply job, and how does the apply role make sure only an approved job can use it?
8. The apply job fails with `Saved plan is stale`. What happened, and what do you do?

<details>
<summary>Answers</summary>

1. `terraform plan` runs on the PR so a human can review the exact changes before anything happens; `terraform apply` runs only on merge to main because at that point the change has been reviewed and approved. Plan is safe and read-only; apply is dangerous and must be gated.
2. So that what is applied is exactly what was reviewed. `-out=tfplan` saves the concrete set of changes; `apply tfplan` applies that exact file without re-planning, avoiding surprises if the world changed between plan and apply.
3. OIDC lets GitHub Actions prove its identity to AWS with a signed token and receive temporary credentials (about an hour) via an IAM role. It is preferred because nothing secret is stored in GitHub, credentials expire automatically, and the trust is scoped to your repo - unlike a long-lived key that lives forever and grants full access if it leaks.
4. CI runs on fresh, throwaway servers, so local state would be lost each run, and the pipeline and humans would keep separate, conflicting copies. A remote backend (S3) gives one shared, locked state file.
5. It returns exit code `2` when there are pending changes (drift) and `0` when reality matches code. A scheduled job running it can fail and alert you when someone changed infrastructure outside Terraform.
6. `${{ }}` is replaced before the script runs, so the plan text would become JavaScript code, and a PR author controls parts of that text (script injection). Through `env:` the text stays data in `process.env.PLAN_TEXT`.
7. A plan runs the PR's code, so whatever role the plan job holds is effectively available to every PR author; keep it read-only (plus the state lock permissions). The apply role's OIDC trust policy accepts only the `sub` claim `repo:ORG/REPO:environment:production`, and that environment requires a reviewer's approval.
8. Something changed the state after the plan was saved (for example another apply). Terraform refuses to apply an out-of-date plan. Re-run the pipeline to make a fresh plan and have it reviewed again.
</details>

---

## Summary

- Automate Terraform so changes are reviewed, audited, consistent, and applied without laptop credentials - the building inspector reviews the blueprint before any construction.
- The standard pattern: `terraform plan` on every Pull Request (posted for review), `terraform apply` only on merge to `main`.
- Pipeline stages: checkout, setup-terraform, fmt check, init, validate, lint/scan, plan `-out=tfplan`, gate, apply the saved plan.
- Save the plan with `-out`, pass the file from the plan job to the apply job as an artifact, and apply that exact file so what is applied is exactly what was reviewed. A stale plan is refused, and plan files contain secrets.
- Authenticate with OIDC (`role-to-assume`, temporary credentials) instead of storing long-lived AWS keys - the temporary visitor badge, not the master key. Use a read-only plan role and an apply role that only the approved `production` environment can assume.
- Pass untrusted text (plan output, PR titles) to scripts through `env:`, never with `${{ }}` inside the script.
- Use a remote (S3) backend so CI and humans share one locked state file, and a GitHub Environment for a manual prod approval gate.
- Add scheduled `plan -detailed-exitcode` for drift detection; managed options (HCP Terraform, Atlantis, Spacelift) exist if you do not want to build it yourself.

**Next up ->** [Day 15 - HCP Terraform and Policy as Code](../day15-hcp-policy/notes.md)

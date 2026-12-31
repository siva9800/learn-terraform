# Day 5 demo: bootstrap the state bucket, then use it

| Folder | What it does |
|---|---|
| [`bootstrap/`](bootstrap/) | Creates the S3 bucket for Terraform state, then moves its own state into that bucket with `terraform init -migrate-state` |
| [`app/`](app/) | A normal project (a VPC and a subnet, both free) that keeps its state in the bucket from the start |

## The problem

A backend needs an S3 bucket. Terraform is what creates buckets. So which comes first?

| How you make the bucket | What goes wrong |
|---|---|
| Click it in the console, or `aws s3api create-bucket` | It is not in code. Is versioning on? Encryption? Nobody knows without checking, and you cannot repeat it for the next account. |
| A Terraform bootstrap folder whose state stays on your laptop | The bucket is in code, but the state that tracks it lives on one laptop. Lose the laptop and nobody can change the bucket with Terraform. A pipeline never sees it. |
| A Terraform bootstrap folder, then `terraform init -migrate-state` (this demo) | Only the first apply runs with local state. After that, the bucket's own state is stored in the bucket, like every other project. |

## Can the pipeline do the bootstrap?

Not the first apply. A pipeline starts with `terraform init`, and init needs the bucket to exist. If you ran the bootstrap in a pipeline with local state, the state file would be thrown away with the runner when the job ends.

So one person with admin rights runs steps 1 and 2 below, once. After that the bucket's state is in S3, so any later change to the bucket (a lifecycle rule, say) can go through the pipeline like any other project.

## Step 1: create the bucket (state on your laptop)

```bash
cd bootstrap
terraform init
terraform apply
```

It creates four things: the bucket, versioning, encryption, and a public access block. The bucket name has your account ID on the end, because bucket names are shared across every AWS account in the world:

```text
Outputs:

backend_block = <<EOT
terraform {
  backend "s3" {
    bucket       = "te-kart-tfstate-123456789012"
    ...
bucket_name = "te-kart-tfstate-123456789012"
```

Right now the state for this bucket is in `bootstrap/terraform.tfstate`, on your laptop.

## Step 2: move the bootstrap state into the bucket

Write the backend block Terraform printed into `backend.tf`:

```bash
terraform output -raw backend_block > backend.tf
cat backend.tf
```

```hcl
terraform {
  backend "s3" {
    bucket       = "te-kart-tfstate-123456789012"
    key          = "bootstrap/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
```

On Windows PowerShell, copy the printed block into `backend.tf` by hand instead of using `>`.

Now move the state:

```bash
terraform init -migrate-state
```

```text
Initializing the backend...
Do you want to copy existing state to the new backend?
  Pre-existing state was found while migrating the previous "local" backend to the
  newly configured "s3" backend. No existing state was found in the newly
  configured "s3" backend. Do you want to copy this state to the new "s3"
  backend? Enter "yes" to copy and "no" to start with an empty state.

  Enter a value: yes
```

Check it worked:

```bash
terraform state list                    # still lists the 4 bucket resources, now read from S3
aws s3 ls s3://te-kart-tfstate-123456789012/bootstrap/
ls -l terraform.tfstate*
```

The local `terraform.tfstate` is now empty (0 bytes), and `terraform.tfstate.backup` holds the old copy. Terraform no longer uses either. Delete both: the backup can contain secrets.

```bash
rm terraform.tfstate terraform.tfstate.backup
```

In a script, add `-force-copy` to answer yes for you: `terraform init -migrate-state -force-copy`. Without it, `-input=false` stops with:

```text
Error: Can't ask approval for state migration when interactive input is disabled.
```

## Step 3: a project that uses the bucket

[`app/backend.tf`](app/backend.tf) has everything except the bucket name. Give the name at init time, the way a pipeline does:

```bash
cd ../app
terraform init -backend-config="bucket=$(terraform -chdir=../bootstrap output -raw bucket_name)"
terraform apply
```

Or type the name: `terraform init -backend-config="bucket=te-kart-tfstate-123456789012"`.

There is no `terraform.tfstate` in the `app` folder. List the bucket:

```bash
aws s3 ls s3://te-kart-tfstate-123456789012 --recursive
```

You see both projects, each under its own key: `bootstrap/terraform.tfstate` and `te-kart/dev/app.tfstate`.

## Step 4: see the lock

Open two terminals in `app/`.

1. Terminal 1: `terraform apply`. Leave it at the "Enter a value" prompt. While it waits, `te-kart/dev/app.tfstate.tflock` exists in the bucket.
2. Terminal 2: `terraform plan`. It fails straight away with `Error: Error acquiring the state lock`, and the Lock Info shows who holds it.
3. Terminal 2 again: `terraform plan -lock-timeout=60s`. It waits.
4. Terminal 1: type `no`. The lock is released and terminal 2 carries on.

## Clean up

The bucket holds the bootstrap's own state, so move that state back to your laptop before deleting the bucket.

```bash
# 1. Destroy the app
cd app
terraform destroy

# 2. Move the bootstrap state back to local
cd ../bootstrap
rm backend.tf                  # or git checkout backend.tf to get the commented version back
terraform init -migrate-state  # answer yes

# 3. Allow deleting a bucket that still has old state versions, then destroy
terraform apply -var="force_destroy=true"
terraform destroy -var="force_destroy=true"
```

`force_destroy` has to be applied before the destroy, because destroy reads it from state. Keep it `false` on a real state bucket.

## Practice

1. Add a second project under the key `te-kart/prod/app.tfstate`. Do you need a second bucket?
2. Add an `aws_s3_bucket_lifecycle_configuration` to the bootstrap that deletes old state versions after 90 days. Which state file changes when you apply it, and where is it stored?
3. Run `terraform init -backend-config="bucket=wrong-name"` in `app/`. Read the error.

# Practice without AWS: variables, locals and outputs

This folder has no provider and no resources. Terraform never talks to AWS, nothing costs money, and every command finishes in about a second. Use it to try each feature as many times as you like, then use the same ideas in the AWS demo folders.

| File | What is in it |
|---|---|
| [`variables.tf`](variables.tf) | One variable for each type: string, number, bool, list, map, plus one sensitive variable |
| [`locals.tf`](locals.tf) | Four locals built from the variables |
| [`outputs.tf`](outputs.tf) | Five outputs, one of them sensitive |
| [`dev.tfvars`](dev.tfvars), [`prod.tfvars`](prod.tfvars) | Values for each environment |

## 0. Set the password in the shell first

A password never goes in a `.tf` or `.tfvars` file. Terraform reads any shell variable named `TF_VAR_<variable name>`:

```bash
export TF_VAR_db_password="s3cret-demo"        # Linux, macOS, WSL, Git Bash
```

```powershell
$env:TF_VAR_db_password = "s3cret-demo"        # Windows PowerShell
```

If you skip this, Terraform asks for `db_password` too.

## 1. Terraform asks for a variable with no default

```bash
terraform init
terraform apply
```

```text
var.environment
  Which environment: dev or prod

  Enter a value: dev

Changes to Outputs:
  + allowed_ports = [
      + 80,
      + 443,
    ]
  + db_password   = (sensitive value)
  + instance_type = "t3.micro"
  + name_prefix   = "te-kart-dev"
  + summary       = "te-kart-dev: 1 x t3.micro, backups off"
```

Type `yes`. Nothing is created in any cloud: Terraform only saves the output values.

## 2. Same code, different values

```bash
terraform apply -var-file="prod.tfvars"
```

```text
Changes to Outputs:
  ~ instance_type = "t3.micro" -> "t3.small"
  ~ name_prefix   = "te-kart-dev" -> "te-kart-prod"
  ~ summary       = "te-kart-dev: 1 x t3.micro, backups off" -> "te-kart-prod: 3 x t3.small, backups on"
```

Nobody typed `t3.small` or `backups on`. The locals worked them out:

- `instance_type` looked up `prod` in the `instance_type_by_env` map.
- `is_prod` became `true`, so `backups_on` became `true`.

## 3. Read the outputs again

```bash
terraform output                    # all of them
terraform output -raw summary       # one value, no quotes: good for scripts
terraform output -json allowed_ports
terraform output -raw db_password
```

```text
te-kart-prod: 3 x t3.small, backups on
[80,443]
s3cret-demo
```

`sensitive = true` hides a value on screen, in `plan` and in `apply`. It does not encrypt it: `-raw` prints it, and it is saved in plain text in the state file. That is one reason the state file needs protecting (next class).

## 4. Validation and types stop bad values

```bash
terraform plan -var environment=staging
```

```text
Error: Invalid value for variable

  on variables.tf line 4:
   4: variable "environment" {
    ├────────────────
    │ var.environment is "staging"

environment must be dev or prod.
```

```bash
terraform plan -var-file="dev.tfvars" -var server_count=5
```

```text
Error: Invalid value for variable
...
    │ var.server_count is 5

server_count must be between 1 and 3.
```

A wrong type fails even without a validation block, because the variable says `type = number`:

```bash
terraform plan -var-file="dev.tfvars" -var server_count=two
```

```text
Error: Invalid value for input variable

  on variables.tf line 22:
  22: variable "server_count" {

Unsuitable value for var.server_count set using -var="server_count=...": a
number is required.
```

`-var enable_backups=yes` fails the same way with `a bool is required`. A bool is `true` or `false`.

## 5. Which value wins?

When the same variable is set in more than one place, the one lower in this list wins:

| Order | Where the value comes from | Example |
|---|---|---|
| 1 (weakest) | `default` in `variables.tf` | `default = 1` |
| 2 | Shell variable | `export TF_VAR_server_count=2` |
| 3 | `terraform.tfvars` (loaded without asking) | `server_count = 2` |
| 4 | Any `*.auto.tfvars` file (loaded without asking) | `server_count = 3` in `my.auto.tfvars` |
| 5 (strongest) | `-var-file` and `-var` on the command line; the last one wins | `-var server_count=2` |

Try it and watch the number in `summary` change:

```bash
terraform plan -var environment=dev                                   # 1 x  (default)
echo 'server_count = 2' > terraform.tfvars
terraform plan -var environment=dev                                   # 2 x  (terraform.tfvars)
echo 'server_count = 3' > my.auto.tfvars
terraform plan -var environment=dev                                   # 3 x  (auto.tfvars beats terraform.tfvars)
terraform plan -var-file="dev.tfvars"                                 # 1 x  (command line beats both files)
terraform plan -var-file="dev.tfvars" -var server_count=2             # 2 x  (-var comes last, so it wins)
rm terraform.tfvars my.auto.tfvars
```

`TF_VAR_server_count=3` with no `.tfvars` file gives `3 x`. With `terraform.tfvars` present, the file wins over the shell variable.

## 6. Ask Terraform directly with the console

```bash
terraform console -var-file="dev.tfvars"
```

```text
> local.name_prefix
"te-kart-dev"
> local.is_prod
false
> var.allowed_ports[0]
80
> var.instance_type_by_env["prod"]
"t3.small"
> "${local.name_prefix}-vpc"
"te-kart-dev-vpc"
> var.db_password
(sensitive value)
```

Type `exit` to leave. The console is the fastest way to check an expression before you put it in a resource.

## 7. Forget sensitive on an output

Delete the line `sensitive   = true` from the `db_password` output in `outputs.tf`, then:

```bash
terraform plan -var-file="dev.tfvars"
```

```text
Error: Output refers to sensitive values

  on outputs.tf line 24:
  24: output "db_password" {

To reduce the risk of accidentally exporting sensitive data that was intended
to be only internal, Terraform requires that any root module output
containing sensitive data be explicitly marked as sensitive, to confirm your
intent.
```

Terraform will not show a sensitive variable through an output unless you say so. Put the line back.

## Try on your own

1. Add `staging = "t3.micro"` to the `instance_type_by_env` map. Does `-var environment=staging` work now? Why not, and what else must change?
2. Add a local `server_word` that is `"server"` when `server_count` is 1 and `"servers"` otherwise, and use it in `summary`. Hint: `condition ? a : b`.
3. Add a variable `owner` of type string with no default, and add it to `summary`. Then run `plan` without giving it a value. What happens?

To clear the saved outputs, run `terraform destroy -var-file="dev.tfvars"`. It prints `Destroy complete! Resources: 0 destroyed.`, because there was nothing real to remove.

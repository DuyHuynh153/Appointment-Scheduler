# Viewing the AWS database from your computer

The RDS database has no public address and accepts connections only from the API tasks. To look at
its data, open a temporary tunnel through a running API task:

```
DBeaver / psql → localhost:5434 → SSM Session Manager → ECS task → RDS :5432
```

No port is opened to the internet. Access is controlled by your AWS sign-in.

## One-time setup

1. Install the Session Manager plugin, which the AWS CLI needs for tunnels:

   ```bash
   brew install --cask session-manager-plugin
   ```

2. The running API task must allow tunnels. This is the case for every task started by
   `api-deploy` after the SSM task role was added to `infra/api`.

## Open the tunnel

Sign in, then find the running task and the database address. Both change when the stack is
re-created, and the task also changes on every deploy:

```bash
aws sso login --profile admin
export AWS_PROFILE=admin AWS_REGION=ap-southeast-1

task=$(aws ecs list-tasks --cluster api-dev-cluster --service-name api-dev-api \
  --query 'taskArns[0]' --output text)
runtime=$(aws ecs describe-tasks --cluster api-dev-cluster --tasks "$task" \
  --query 'tasks[0].containers[0].runtimeId' --output text)
host=$(aws rds describe-db-instances --db-instance-identifier api-dev-db \
  --query 'DBInstances[0].Endpoint.Address' --output text)
```

Open the tunnel:

```bash
aws ssm start-session \
  --target "ecs:api-dev-cluster_${task##*/}_${runtime}" \
  --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters "{\"host\":[\"$host\"],\"portNumber\":[\"5432\"],\"localPortNumber\":[\"5434\"]}"
```

Wait for `Waiting for connections...` and keep this terminal open. The local port is 5434 because
`docker-compose.yml` already uses 5433.

## Connect

| Setting  | Value          |
| -------- | -------------- |
| Host     | `localhost`    |
| Port     | `5434`         |
| Database | `appointments` |
| User     | `postgres`     |
| SSL mode | `require`      |

In a second terminal, copy the password to the clipboard. It is not printed:

```bash
export AWS_PROFILE=admin
aws secretsmanager get-secret-value --secret-id api-dev-database-url \
  --region ap-southeast-1 --query SecretString --output text \
  | sed -E 's#.*://[^:]+:([^@]+)@.*#\1#' | tr -d '\n' | pbcopy
```

**DBeaver:** create a PostgreSQL connection with the values above, paste the password, and set the
SSL mode in the SSL tab.

**psql:** paste the password when asked.

```bash
psql "host=localhost port=5434 dbname=appointments user=postgres sslmode=require"
```

```sql
\dt
SELECT id, status, start_time, end_time FROM appointments ORDER BY start_time DESC LIMIT 20;
```

## Close the tunnel

Press `Ctrl+C` in the tunnel terminal. It also closes after a period without activity, and when a
deploy replaces the task. Repeat the commands above to reconnect.

## Troubleshooting

| Message                                  | Fix                                                                        |
| ---------------------------------------- | -------------------------------------------------------------------------- |
| `SessionManagerPlugin is not found`      | Do step 1 of the setup                                                     |
| `$task` is `None`                        | Run `api-deploy`. After a `destroy`, run `api-infra` with `apply` first    |
| `TargetNotConnected`                     | Wait a minute if the task has just started. Otherwise it does not allow tunnels: run `api-infra` with `apply`, then `api-deploy` |
| `address already in use`                 | Another program uses the port: change `5434` in the command                |
| `password authentication failed`         | The stack was re-created with a new password: copy it again                |
| `Token has expired` or a credentials error | Run `aws sso login --profile admin` again                                |

## Rules

- `postgres` is the owner of the database, so your changes are real and take effect at once. Use it
  to read; change the schema only through Alembic migrations.
- Do not save the password in the repository or in a shared file.

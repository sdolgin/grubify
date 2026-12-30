# Grubify - Food Delivery App

Grubify is a React and ASP.NET Core food ordering demo for Azure SRE Agent.
Open the storefront with the assigned Entra account. Nginx forwards `/api/`
over HTTPS to the internal Container App. Use synthetic orders only.

## Lab CI/CD

The **Grubify lab** workflow builds and smoke-tests both images on pull requests
to `main`. App or workflow changes pushed to `main` deploy both tested images
to the existing Container Apps. To deploy manually, use **Actions > Grubify lab
> Run workflow** on `main`. API revision changes reset in-memory demo data.

Restrict the `grubify-lab` GitHub environment to the `main` branch. Configure
Azure OIDC for that environment and set `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`,
`AZURE_SUBSCRIPTION_ID`, `ACR_NAME`, `AZURE_RESOURCE_GROUP`, `API_APP_NAME` and
`FRONTEND_APP_NAME` as environment secrets. No Azure password is required.
The workflow updates images only. To roll back, revert the app change on
`main`. Infrastructure-only changes do not trigger an image deployment.

## Reconcile an existing lab

Use this fork's `infra/main.bicep` for the application configuration. It reads
the current image from each existing single-container app before applying the
resource-group module. Both apps must exist. There are no placeholder images,
fixed release tags or separate `azd` service deployments. Do not run provisioning
while a release is in progress.

The resource group, Consumption environment with Azure Monitor logging, registry,
AcrPull identity, Application Insights component, Log Analytics workspace and
action group must already exist in the same group. The Entra app registration
must have the storefront's `/.auth/login/aad/callback` web redirect URI.
SRE Agent, its response plan, Entra registration and role assignments remain
separately managed. Do not run `azd down` against the shared lab.

1. Sign in with `azd auth login`. Select the existing local environment with
   `azd env select <name>`, or initialize one with
   `azd env new <name> --subscription <subscription-id> --location <region>`.
2. Set the following inputs using `azd env set KEY VALUE`. Store actual values
   only in the ignored `.azure` environment, never in `main.parameters.json`.

| Input | Existing resource or setting |
| --- | --- |
| `AZURE_RESOURCE_GROUP` | Lab resource group |
| `CONTAINER_APP_NAME`, `FRONTEND_APP_NAME` | API and storefront names |
| `AZURE_CONTAINER_APPS_ENVIRONMENT_NAME` | Shared Container Apps environment |
| `AZURE_CONTAINER_REGISTRY_NAME`, `GRUBIFY_PULL_IDENTITY` | Registry and user-assigned image pull identity names |
| `GRUBIFY_APP_INSIGHTS`, `GRUBIFY_LOG_WORKSPACE` | Monitoring resource names |
| `GRUBIFY_ALERT_NAME`, `GRUBIFY_ACTION_GROUP` | Existing HTTP 5xx alert and action group names; keep the alert name matched to the response plan |
| `GRUBIFY_ENTRA_CLIENT_ID`, `GRUBIFY_ENTRA_USER_ID` | Application client ID and permitted user's object ID in the lab tenant |

3. Run `azd provision --preview` and review the target names, image references,
   ingress, authentication and changes. Azure what-if can show unresolved
   `reference()` expressions for the registry and hostnames. Compare them with
   the existing resources. Stop if a change would replace a running image,
   expose the API or create another app.
4. Apply reviewed changes with `azd provision`. `azd up` is also infrastructure
   only. A configuration change can create a revision. The API returns to the
   normal `API_VERSION=v1` setting.

## Operational settings

| App | Ingress | Replicas | Telemetry |
| --- | --- | --- | --- |
| API | Internal, 8080 | One warm instance; carts and orders are process-local | Requests and exceptions under the API Container App role |
| Storefront | External HTTPS, Entra restricted, 80 | Zero to two | Browser page views, dependencies and errors under `grubify-frontend` |

API startup and readiness probes use `/health/startup` and `/health/ready`.
The storefront uses `REACT_APP_API_BASE_URL=/api` and `GRUBIFY_API_HOST` from
the API's internal hostname. Both apps reference the `appinsights` secret,
resolved from the existing component during deployment. No connection string
is required in source control or GitHub Actions.

`grubify-http` routes HTTP, console and system logs to Log Analytics. The
Sev3 alert watches for more than five API 5xx responses in five minutes.

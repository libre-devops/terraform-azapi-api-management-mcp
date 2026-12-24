<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform AzAPI API Management MCP

MCP servers on Azure API Management, via the [Azure/azapi](https://registry.terraform.io/providers/Azure/azapi/latest)
provider: a surface azurerm does not have at all. Both modes, typed: **REST-backed** (gateway API
operations become agent tools, declared per tool against a backing operation) and **passthrough**
(the gateway fronts an existing remote MCP server, an Azure Functions MCP app among them), with
server-scope policies and product bindings alongside. The third layer of the estate's MCP gateway
architecture.

[![CI](https://github.com/libre-devops/terraform-azapi-api-management-mcp/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azapi-api-management-mcp/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azapi-api-management-mcp?sort=semver&label=release)](https://github.com/libre-devops/terraform-azapi-api-management-mcp/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azapi-api-management-mcp)](./LICENSE)

---

## Notes worth knowing

- An MCP server is an API of `type: mcp` on the instance (`Microsoft.ApiManagement/service/apis`),
  its tools are child resources referencing backing operations, and clients connect to
  `https://<gateway>/<path>/mcp`. The feature needs REST API version 2025-09-01-preview or later
  and any classic or v2 tier except Consumption.
- Every api-version is a variable (`mcp_server_api_version`, `mcp_tool_api_version`,
  `mcp_policy_api_version`, `product_binding_api_version`), all defaulting to 2025-09-01-preview.
  `schema_validation_enabled` (default true) has azapi check each body against its embedded
  schema at plan; azapi refuses an api-version that schema does not know, so 2.11.0 is the floor
  (2.10.0 refuses 2025-09-01-preview). To move to an api-version newer than your azapi knows,
  upgrade azapi or set `schema_validation_enabled = false`.
- `subscription_required` defaults to true: the subscription key is the gateway's front door
  while policies (validate-jwt, header injection from named values) hold the backend's own
  credentials server-side. That split is what makes the gateway an MCP auth adapter: OAuth or
  key inbound, whatever the backend needs outbound.
- A passthrough server declares no tools (the backend's surface is what clients see) and fails
  at plan if it tries. Transport defaults to streamable with the `/mcp` message endpoint; sse is
  supported for legacy backends but deprecated upstream. `transport` and `endpoints` are refused
  on a server without `backend_url`, a streamable server takes one endpoint named `message`, an
  sse server two named `sse` and `message`, and every `uri_template` starts with `/`.
- `backend_url` is the backend's base URL and each endpoint's `uri_template` the path after it,
  the split in Microsoft's REST samples (`serviceUrl` plus `uriTemplate`). For an Azure Functions
  MCP app that is `https://<app>.azurewebsites.net/runtime/webhooks` with the default `/mcp`
  endpoint, which reaches the app's `/runtime/webhooks/mcp`. This split follows the documented
  shape and has not been checked against a live gateway.
- Tools and product bindings are keyed `<server>/<tool>` and `<server>/<product>` (the
  `tool_ids` output too). API Management names cannot contain `/`, and the module refuses keys
  that do, so two pairs never share a key.
- Delete tools before the backing operations they reference; the service enforces the order.

## Sending a backend key from a named value

An Azure Functions MCP app wants its `mcp_extension` system key in `x-functions-key`. Keep the key
in a secret named value (Key Vault-backed where you can) created outside this module, and add it
in the passthrough server's policy, so MCP clients only ever hold the gateway's subscription key:

```hcl
  # In the module call, with the flex-consumption-function-app module as module.function_app:
  mcp_servers = {
    func-mcp = {
      backend_url = "https://${module.function_app.default_hostnames[local.func_name]}/runtime/webhooks"
      products    = ["starter"]

      policy_xml_content = <<-XML
        <policies>
          <inbound>
            <base />
            <set-header name="x-functions-key" exists-action="override">
              <value>{{functions-mcp-key}}</value>
            </set-header>
          </inbound>
          <backend><forward-request /></backend>
          <outbound><base /></outbound>
        </policies>
      XML
    }
  }
```

`functions-mcp-key` is the named value's name; API Management checks the reference when it saves
the policy, so the named value has to exist first. azure-functions-mcp-server's
`output_mcp_extension_key` input reads the key into a sensitive output for exactly this. Leave
the response body alone in policies on an MCP server: reading it breaks the streamed response.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `mcp_server_https_only` | `azapi_resource` | Set protocols to https alone, so that keys and tool calls do not cross the network in clear text. |
| `mcp_server_needs_a_subscription_key` | `azapi_resource` | Set `subscriptionRequired` to true, so that nobody calls the tools without a key. Ignore this if a policy checks callers another way, such as with a token. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Security scan exceptions

CI runs a trivy config scan that gates on HIGH and CRITICAL findings. Waivers live in
`.trivyignore.yaml` (empty for now), and every waiver is recorded here. There are currently none.

| ID | Where | Justification |
| --- | --- | --- |

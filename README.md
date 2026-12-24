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

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.11.0, < 3.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | >= 2.11.0, < 3.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azapi_resource.mcp_servers](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.policies](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.product_bindings](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.tools](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_management_id"></a> [api\_management\_id](#input\_api\_management\_id) | Resource id of the API Management instance the MCP servers live on (the azapi parent), per the estate's pass-ids principle. MCP servers need a classic or v2 tier; Consumption is not supported. | `string` | n/a | yes |
| <a name="input_mcp_policy_api_version"></a> [mcp\_policy\_api\_version](#input\_mcp\_policy\_api\_version) | api-version for Microsoft.ApiManagement/service/apis/policies, the server-scope policy. Defaults to 2025-09-01-preview, the version the MCP feature needs. With schema\_validation\_enabled, azapi refuses an api-version its embedded schema does not know (2025-09-01-preview needs azapi 2.11.0 or later). | `string` | `"2025-09-01-preview"` | no |
| <a name="input_mcp_server_api_version"></a> [mcp\_server\_api\_version](#input\_mcp\_server\_api\_version) | api-version for Microsoft.ApiManagement/service/apis, the MCP servers themselves. Defaults to 2025-09-01-preview, the first version with MCP servers. With schema\_validation\_enabled, azapi refuses an api-version its embedded schema does not know (2025-09-01-preview needs azapi 2.11.0 or later). | `string` | `"2025-09-01-preview"` | no |
| <a name="input_mcp_servers"></a> [mcp\_servers](#input\_mcp\_servers) | MCP servers on the instance, keyed by server name (also the default URL path segment). Two modes,<br/>chosen by backend\_url:<br/><br/>  REST-backed (backend\_url null): tools map API operations on the instance. Each tool names its<br/>  backing operation either by full operation resource id (operation\_id) or by<br/>  backing\_api\_name + backing\_operation\_name, which compose against this instance. Clients connect<br/>  to https://<gateway>/<path>/mcp.<br/><br/>  Passthrough (backend\_url set): the gateway forwards MCP traffic to an existing MCP server (an<br/>  Azure Functions MCP app among them). backend\_url is the server's base URL and each endpoint's<br/>  uri\_template the path after it, as in Microsoft's REST samples: for Azure Functions that is<br/>  https://<app>.azurewebsites.net/runtime/webhooks with the default /mcp endpoint. transport is<br/>  streamable (default; one endpoint named message, /mcp) or sse (deprecated upstream; endpoints<br/>  named sse and message, /sse and /messages). Tools come from the backend, so a passthrough server<br/>  declares none, and transport and endpoints are refused without a backend\_url.<br/><br/>subscription\_required defaults to true: callers present Ocp-Apim-Subscription-Key (or the<br/>configured header), which is how the gateway holds the front door while policies hold the<br/>backend's own credentials server-side. policy\_xml\_content attaches the server-scope policy<br/>(rate limits, validate-jwt, header injection such as an x-functions-key from a named value);<br/>products binds by product id (Developer tier ships starter and unlimited built in).<br/><br/>Server keys, tool keys and product ids are API Management resource names, so none may contain<br/>/ * # & + : < > or ?. | <pre>map(object({<br/>    display_name          = optional(string)<br/>    path                  = optional(string)<br/>    description           = optional(string)<br/>    protocols             = optional(list(string), ["https"])<br/>    subscription_required = optional(bool, true)<br/><br/>    backend_url = optional(string)<br/>    transport   = optional(string)<br/>    endpoints = optional(list(object({<br/>      name         = string<br/>      uri_template = string<br/>    })))<br/><br/>    tools = optional(map(object({<br/>      description            = string<br/>      operation_id           = optional(string)<br/>      backing_api_name       = optional(string)<br/>      backing_operation_name = optional(string)<br/>    })), {})<br/><br/>    policy_xml_content = optional(string)<br/>    products           = optional(list(string), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_mcp_tool_api_version"></a> [mcp\_tool\_api\_version](#input\_mcp\_tool\_api\_version) | api-version for Microsoft.ApiManagement/service/apis/tools, the tools of a REST-backed server. Defaults to 2025-09-01-preview, the first version with MCP tools. With schema\_validation\_enabled, azapi refuses an api-version its embedded schema does not know (2025-09-01-preview needs azapi 2.11.0 or later). | `string` | `"2025-09-01-preview"` | no |
| <a name="input_product_binding_api_version"></a> [product\_binding\_api\_version](#input\_product\_binding\_api\_version) | api-version for Microsoft.ApiManagement/service/products/apis, the product bindings. Defaults to 2025-09-01-preview, matching the servers. With schema\_validation\_enabled, azapi refuses an api-version its embedded schema does not know (2025-09-01-preview needs azapi 2.11.0 or later). | `string` | `"2025-09-01-preview"` | no |
| <a name="input_resource_timeouts"></a> [resource\_timeouts](#input\_resource\_timeouts) | Timeouts for the MCP resources; short creates surface real errors fast. | <pre>object({<br/>    create = optional(string, "10m")<br/>    read   = optional(string, "5m")<br/>    update = optional(string, "10m")<br/>    delete = optional(string, "30m")<br/>  })</pre> | `{}` | no |
| <a name="input_retry_error_message_regex"></a> [retry\_error\_message\_regex](#input\_retry\_error\_message\_regex) | Optional azapi retry: regexes matched against error messages that should be retried. | `list(string)` | `null` | no |
| <a name="input_schema_validation_enabled"></a> [schema\_validation\_enabled](#input\_schema\_validation\_enabled) | Validate every request body against the schema embedded in the azapi provider at plan, so a wrong<br/>property fails the plan rather than the PUT. That schema only knows the api-versions the installed<br/>azapi release shipped with, and azapi refuses any other: 2025-09-01-preview, every default here,<br/>needs azapi 2.11.0 or later (the module's floor). When you move an api-version past what your azapi<br/>knows, upgrade azapi or set this to false, and ARM validates the body on the PUT instead. | `bool` | `true` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_mcp_server_ids"></a> [mcp\_server\_ids](#output\_mcp\_server\_ids) | Map of server key to resource id. |
| <a name="output_mcp_server_ids_zipmap"></a> [mcp\_server\_ids\_zipmap](#output\_mcp\_server\_ids\_zipmap) | Map of server key to {name, id} for easy composition. |
| <a name="output_mcp_server_paths"></a> [mcp\_server\_paths](#output\_mcp\_server\_paths) | Map of server key to its gateway path segment; a client's endpoint is https://<gateway host>/<path>/mcp. |
| <a name="output_tool_ids"></a> [tool\_ids](#output\_tool\_ids) | Map of "<server>/<tool>" to resource id. |
<!-- END_TF_DOCS -->

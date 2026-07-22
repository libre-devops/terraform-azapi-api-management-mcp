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
  (the `api_version` variable), and any classic or v2 tier except Consumption.
- `subscription_required` defaults to true: the subscription key is the gateway's front door
  while policies (validate-jwt, header injection from named values) hold the backend's own
  credentials server-side. That split is what makes the gateway an MCP auth adapter: OAuth or
  key inbound, whatever the backend needs outbound.
- A passthrough server declares no tools (the backend's surface is what clients see) and fails
  at plan if it tries. Transport defaults to streamable with the `/mcp` message endpoint; sse is
  supported for legacy backends but deprecated upstream.
- Delete tools before the backing operations they reference; the service enforces the order.

## Security scan exceptions

CI runs a trivy config scan that gates on HIGH and CRITICAL findings. Waivers live in
`.trivyignore.yaml`, and every waiver is recorded here. There are currently none.

| ID | Where | Justification |
| --- | --- | --- |

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.0.0, < 3.0.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | 2.11.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [azapi_resource.mcp_servers](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.policies](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.product_bindings](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.tools](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_api_management_id"></a> [api\_management\_id](#input\_api\_management\_id) | Resource id of the API Management instance the MCP servers live on (the azapi parent), per the estate's pass-ids principle. MCP servers need a classic or v2 tier; Consumption is not supported. | `string` | n/a | yes |
| <a name="input_api_version"></a> [api\_version](#input\_api\_version) | API version for the Microsoft.ApiManagement MCP surface. 2025-09-01-preview is the version the feature requires; variablised so consumers move the day a stable version ships. | `string` | `"2025-09-01-preview"` | no |
| <a name="input_mcp_servers"></a> [mcp\_servers](#input\_mcp\_servers) | MCP servers on the instance, keyed by server name (also the default URL path segment). Two modes,<br/>chosen by backend\_url:<br/><br/>  REST-backed (backend\_url null): tools map API operations on the instance. Each tool names its<br/>  backing operation either by full operation resource id (operation\_id) or by<br/>  backing\_api\_name + backing\_operation\_name, which compose against this instance. Clients connect<br/>  to https://<gateway>/<path>/mcp.<br/><br/>  Passthrough (backend\_url set): the gateway forwards MCP traffic to an existing MCP server (an<br/>  Azure Functions MCP app among them). transport is streamable (default; one message endpoint,<br/>  /mcp) or sse (deprecated upstream; sse + message endpoints). Tools come from the backend, so a<br/>  passthrough server declares none.<br/><br/>subscription\_required defaults to true: callers present Ocp-Apim-Subscription-Key (or the<br/>configured header), which is how the gateway holds the front door while policies hold the<br/>backend's own credentials server-side. policy\_xml\_content attaches the server-scope policy<br/>(rate limits, validate-jwt, header injection); products binds by product id (Developer tier<br/>ships starter and unlimited built in). | <pre>map(object({<br/>    display_name          = optional(string)<br/>    path                  = optional(string)<br/>    description           = optional(string)<br/>    protocols             = optional(list(string), ["https"])<br/>    subscription_required = optional(bool, true)<br/><br/>    backend_url = optional(string)<br/>    transport   = optional(string, "streamable")<br/>    endpoints = optional(list(object({<br/>      name         = string<br/>      uri_template = string<br/>    })))<br/><br/>    tools = optional(map(object({<br/>      description            = string<br/>      operation_id           = optional(string)<br/>      backing_api_name       = optional(string)<br/>      backing_operation_name = optional(string)<br/>    })), {})<br/><br/>    policy_xml_content = optional(string)<br/>    products           = optional(list(string), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_resource_timeouts"></a> [resource\_timeouts](#input\_resource\_timeouts) | Timeouts for the MCP resources; short creates surface real errors fast. | <pre>object({<br/>    create = optional(string, "10m")<br/>    read   = optional(string, "5m")<br/>    update = optional(string, "10m")<br/>    delete = optional(string, "30m")<br/>  })</pre> | `{}` | no |
| <a name="input_retry_error_message_regex"></a> [retry\_error\_message\_regex](#input\_retry\_error\_message\_regex) | Optional azapi retry: regexes matched against error messages that should be retried. | `list(string)` | `null` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_mcp_server_ids"></a> [mcp\_server\_ids](#output\_mcp\_server\_ids) | Map of server key to resource id. |
| <a name="output_mcp_server_ids_zipmap"></a> [mcp\_server\_ids\_zipmap](#output\_mcp\_server\_ids\_zipmap) | Map of server key to {name, id} for easy composition. |
| <a name="output_mcp_server_paths"></a> [mcp\_server\_paths](#output\_mcp\_server\_paths) | Map of server key to its gateway path segment; a client's endpoint is https://<gateway host>/<path>/mcp. |
| <a name="output_tool_ids"></a> [tool\_ids](#output\_tool\_ids) | Map of server-tool key to resource id. |
<!-- END_TF_DOCS -->

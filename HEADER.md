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

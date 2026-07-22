# Complete call: the target MCP gateway architecture on one Developer-tier instance. A backing
# REST API (imported OpenAPI, so its operations exist to become tools), a REST-backed MCP server
# exposing an operation as a tool with a server-scope rate-limit policy, and a passthrough MCP
# server for an external MCP backend, both bound to the built-in starter product. The backing
# API is created with the raw azurerm resource here because the estate api-management-config
# module releases alongside this one; swap it in once both are on the registry. Uses -002 names
# so it coexists with the minimal stack in one self-test run.
locals {
  location  = lookup(var.regions, var.loc, "uksouth")
  rg_name   = "rg-${var.short}-${var.loc}-${terraform.workspace}-002"
  apim_name = "apim-${var.short}-${var.loc}-${terraform.workspace}-002"

  echo_spec = jsonencode({
    openapi = "3.0.3"
    info    = { title = "Echo", version = "1.0.0" }
    paths = {
      "/get" = {
        get = {
          operationId = "echo-get"
          summary     = "Echo the request"
          responses   = { "200" = { description = "OK" } }
        }
      }
    }
  })

  mcp_policy = <<-XML
    <policies>
      <inbound>
        <base />
        <rate-limit calls="100" renewal-period="60" />
      </inbound>
      <backend><forward-request /></backend>
      <outbound><base /></outbound>
    </policies>
  XML
}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  cost_centre     = "1888/67"
  owner           = "craig@craigthacker.dev"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 4.0"

  resource_groups = [{ name = local.rg_name, location = local.location, tags = module.tags.tags }]
}

module "api_management" {
  source  = "libre-devops/api-management/azurerm"
  version = "~> 4.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  api_managements = {
    (local.apim_name) = {
      publisher_name  = "Libre DevOps"
      publisher_email = "craig@craigthacker.dev"
    }
  }
}

resource "azurerm_api_management_api" "echo" {
  resource_group_name = local.rg_name
  api_management_name = local.apim_name

  name         = "echo-api"
  revision     = "1"
  display_name = "Echo API"
  path         = "echo"
  protocols    = ["https"]
  service_url  = "https://httpbin.org"

  import {
    content_format = "openapi+json"
    content_value  = local.echo_spec
  }

  depends_on = [module.api_management]
}

module "api_management_mcp" {
  source = "../../"

  api_management_id = module.api_management.ids[local.apim_name]

  mcp_servers = {
    echo-tools = {
      display_name = "Echo Tools"
      description  = "REST-backed MCP server: gateway operations become agent tools."

      tools = {
        echoGet = {
          description            = "Echo the request back, via the gateway."
          backing_api_name       = azurerm_api_management_api.echo.name
          backing_operation_name = "echo-get"
        }
      }

      policy_xml_content = local.mcp_policy
      products           = ["starter"]
    }

    func-passthrough = {
      description = "Passthrough to a remote MCP server; swap the URL for a real backend (azure-functions-mcp-server's /runtime/webhooks/mcp, for example)."
      backend_url = "https://func-example.azurewebsites.net/runtime/webhooks/mcp"
      products    = ["starter"]
    }
  }
}

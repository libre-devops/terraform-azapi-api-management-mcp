# Minimal call: a Developer-tier instance, then one passthrough MCP server routing the gateway's
# /func-mcp/mcp endpoint to an external MCP backend, bound to the built-in starter product so a
# subscription key is the front door. backend_url is the backend's base URL and the default /mcp
# endpoint goes after it, so for an Azure Functions MCP app it stops at /runtime/webhooks. The
# backend URL is a placeholder: creation does not call it, so the stack applies and destroys
# cleanly in CI.
locals {
  location  = lookup(var.regions, var.loc, "uksouth")
  rg_name   = "rg-${var.short}-${var.loc}-${terraform.workspace}-001"
  apim_name = "apim-${var.short}-${var.loc}-${terraform.workspace}-001"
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
  version = "~> 5.0"

  resource_groups = [{ name = local.rg_name, location = local.location, tags = module.tags.tags }]
}

module "api_management" {
  source  = "libre-devops/api-management/azurerm"
  version = "~> 5.0"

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

module "api_management_mcp" {
  source = "../../"

  api_management_id = module.api_management.ids[local.apim_name]

  mcp_servers = {
    func-mcp = {
      description = "Passthrough to a remote MCP server (an Azure Functions MCP app, for example)."
      backend_url = "https://func-example.azurewebsites.net/runtime/webhooks"
      products    = ["starter"]
    }
  }
}

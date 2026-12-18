provider "azurerm" {
  features {
    api_management {
      purge_soft_delete_on_destroy = true
      recover_soft_deleted         = true
    }
  }

  # azurerm 5 registers only a core set of resource providers; API Management is not among them.
  resource_providers_to_register = ["Microsoft.ApiManagement"]

  storage_use_azuread = true
  use_oidc            = true
}

# azapi drives the API Management MCP resources (apis of type mcp, their tools, policies and
# product bindings), which azurerm has no resources for. It authenticates exactly like azurerm
# (OIDC in CI, az CLI locally).
provider "azapi" {
  use_oidc = true
}

# The secure defaults of this module's MCP servers. In an HCP Terraform or Terraform Enterprise policy
# set they check every Microsoft.ApiManagement/service/apis of type mcp written with azapi_resource,
# whichever module or resource block it comes from.
policy {
  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = ">= 2.11.0, < 3.0.0"
    }
  }
}

resource_policy "azapi_resource" "mcp_server_https_only" {
  enforcement_level = "advisory"

  # An MCP server is an API of type mcp. Azure compares resource types without case.
  filter = core::startswith(core::lower(attrs.type), "microsoft.apimanagement/service/apis@") && core::try(attrs.body.properties.type, null) == "mcp"

  locals {
    protocols = core::toset(core::try(attrs.body.properties.protocols, []))
  }

  enforce {
    condition     = local.protocols == core::toset(["https"])
    error_message = "Set protocols to https alone, so that keys and tool calls do not cross the network in clear text."
  }
}

resource_policy "azapi_resource" "mcp_server_needs_a_subscription_key" {
  enforcement_level = "advisory"

  filter = core::startswith(core::lower(attrs.type), "microsoft.apimanagement/service/apis@") && core::try(attrs.body.properties.type, null) == "mcp"

  enforce {
    condition     = core::try(attrs.body.properties.subscriptionRequired, false) == true
    error_message = "Set subscriptionRequired to true, so that nobody calls the tools without a key. Ignore this if a policy checks callers another way, such as with a token."
  }
}

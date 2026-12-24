policytest {
  targets = ["azapi_api_management_mcp.policy.hcl"]
}

locals {
  api = "Microsoft.ApiManagement/service/apis@2025-09-01-preview"
}

# What the module builds when only the required inputs are given.
resource "azapi_resource" "module_defaults" {
  attrs = {
    type = local.api
    body = {
      properties = {
        type                 = "mcp"
        displayName          = "example"
        path                 = "example"
        protocols            = ["https"]
        subscriptionRequired = true
      }
    }
  }
}

resource "azapi_resource" "http_beside_https" {
  expect_failure = true
  attrs = {
    type = local.api
    body = { properties = { type = "mcp", protocols = ["http", "https"], subscriptionRequired = true } }
  }
}

resource "azapi_resource" "protocols_left_out" {
  expect_failure = true
  attrs = {
    type = local.api
    body = { properties = { type = "mcp", subscriptionRequired = true } }
  }
}

resource "azapi_resource" "protocols_null" {
  expect_failure = true
  attrs = {
    type = local.api
    body = { properties = { type = "mcp", protocols = null, subscriptionRequired = true } }
  }
}

resource "azapi_resource" "no_key_needed" {
  expect_failure = true
  attrs = {
    type = local.api
    body = { properties = { type = "mcp", protocols = ["https"], subscriptionRequired = false } }
  }
}

resource "azapi_resource" "key_left_out" {
  expect_failure = true
  attrs = {
    type = local.api
    body = { properties = { type = "mcp", protocols = ["https"] } }
  }
}

resource "azapi_resource" "key_null" {
  expect_failure = true
  attrs = {
    type = local.api
    body = { properties = { type = "mcp", protocols = ["https"], subscriptionRequired = null } }
  }
}

# Azure takes the type in any case, and so does the policy.
resource "azapi_resource" "type_in_lower_case" {
  expect_failure = true
  attrs = {
    type = "microsoft.apimanagement/service/apis@2025-09-01-preview"
    body = { properties = { type = "mcp", protocols = ["http"], subscriptionRequired = true } }
  }
}

# An ordinary API is not an MCP server.
resource "azapi_resource" "http_api" {
  attrs = {
    type = local.api
    body = { properties = { type = "http", protocols = ["http"], subscriptionRequired = false } }
  }
}

# Other azapi resources are left alone, and so is an API that does not say its type.
resource "azapi_resource" "api_without_a_type" {
  attrs = {
    type = local.api
    body = { properties = { protocols = ["http"], subscriptionRequired = false } }
  }
}

resource "azapi_resource" "tool" {
  attrs = {
    type = "Microsoft.ApiManagement/service/apis/tools@2025-09-01-preview"
    body = { properties = { type = "mcp", displayName = "example" } }
  }
}

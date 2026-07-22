# Plan-time tests with a mocked azapi provider: the two server modes, the tool wiring, and the
# validations.

mock_provider "azapi" {}

variables {
  api_management_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.ApiManagement/service/apim-t"

  mcp_servers = {
    cidr-tools = {
      description = "REST-backed MCP server."
      tools = {
        checkCidr = {
          description            = "Check a CIDR against Azure's subnet rules."
          backing_api_name       = "cidr-api"
          backing_operation_name = "check-cidr"
        }
      }
      policy_xml_content = "<policies><inbound><base /><rate-limit calls=\"100\" renewal-period=\"60\" /></inbound><backend><forward-request /></backend><outbound><base /></outbound></policies>"
      products           = ["starter"]
    }

    func-passthrough = {
      backend_url = "https://func.example.test"
    }
  }
}

run "both_modes_assemble" {
  command = plan

  assert {
    condition     = azapi_resource.mcp_servers["cidr-tools"].body.properties.type == "mcp" && !can(azapi_resource.mcp_servers["cidr-tools"].body.properties.mcpProperties)
    error_message = "A REST-backed server is type mcp with no mcpProperties."
  }

  assert {
    condition = (
      azapi_resource.mcp_servers["func-passthrough"].body.properties.serviceUrl == "https://func.example.test" &&
      azapi_resource.mcp_servers["func-passthrough"].body.properties.mcpProperties.transportType == "streamable" &&
      azapi_resource.mcp_servers["func-passthrough"].body.properties.mcpProperties.endpoints[0].uriTemplate == "/mcp"
    )
    error_message = "A passthrough server carries serviceUrl and the streamable /mcp endpoint default."
  }

  assert {
    condition     = endswith(azapi_resource.tools["cidr-tools-checkCidr"].body.properties.operationId, "/apis/cidr-api/operations/check-cidr")
    error_message = "Backing api and operation names compose the operation id against the instance."
  }

  assert {
    condition     = length(azapi_resource.product_bindings) == 1 && length(azapi_resource.policies) == 1
    error_message = "Product bindings and policies attach where declared."
  }
}

run "rejects_a_passthrough_with_tools" {
  command = plan

  variables {
    mcp_servers = {
      bad = {
        backend_url = "https://x.example.test"
        tools       = { t = { description = "x", operation_id = "/x" } }
      }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_a_tool_with_mixed_addressing" {
  command = plan

  variables {
    mcp_servers = {
      bad = {
        tools = { t = { description = "x", operation_id = "/x", backing_api_name = "a", backing_operation_name = "b" } }
      }
    }
  }

  expect_failures = [var.mcp_servers]
}

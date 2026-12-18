# Plan-time tests with a mocked azapi provider: the two server modes, both ways of addressing a
# tool's backing operation, the child resource keys, and the validations. azapi validates every
# body against its embedded schema even with a mocked provider, so these runs also prove the
# default api-versions are known to the azapi release under test.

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
        listRegions = {
          description  = "List Azure regions."
          operation_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.ApiManagement/service/apim-t/apis/geo-api/operations/list-regions"
        }
      }
      policy_xml_content = "<policies><inbound><base /><rate-limit calls=\"100\" renewal-period=\"60\" /></inbound><backend><forward-request /></backend><outbound><base /></outbound></policies>"
      products           = ["starter"]
    }

    func-passthrough = {
      backend_url = "https://func.example.test/runtime/webhooks"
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
      azapi_resource.mcp_servers["func-passthrough"].body.properties.serviceUrl == "https://func.example.test/runtime/webhooks" &&
      azapi_resource.mcp_servers["func-passthrough"].body.properties.mcpProperties.transportType == "streamable" &&
      length(azapi_resource.mcp_servers["func-passthrough"].body.properties.mcpProperties.endpoints) == 1 &&
      azapi_resource.mcp_servers["func-passthrough"].body.properties.mcpProperties.endpoints[0].name == "message" &&
      azapi_resource.mcp_servers["func-passthrough"].body.properties.mcpProperties.endpoints[0].uriTemplate == "/mcp"
    )
    error_message = "A passthrough server carries serviceUrl and the streamable /mcp endpoint default."
  }

  assert {
    condition     = azapi_resource.tools["cidr-tools/checkCidr"].body.properties.operationId == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.ApiManagement/service/apim-t/apis/cidr-api/operations/check-cidr"
    error_message = "Backing api and operation names compose the operation id against the instance."
  }

  assert {
    condition     = azapi_resource.tools["cidr-tools/listRegions"].body.properties.operationId == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.ApiManagement/service/apim-t/apis/geo-api/operations/list-regions"
    error_message = "A tool that sets operation_id uses it as given."
  }

  assert {
    condition     = keys(output.tool_ids) == ["cidr-tools/checkCidr", "cidr-tools/listRegions"]
    error_message = "Tools are keyed <server>/<tool>."
  }

  assert {
    condition     = keys(azapi_resource.product_bindings) == ["cidr-tools/starter"] && keys(azapi_resource.policies) == ["cidr-tools"]
    error_message = "Product bindings and policies attach where declared."
  }

  assert {
    condition = alltrue([
      azapi_resource.mcp_servers["cidr-tools"].schema_validation_enabled,
      azapi_resource.tools["cidr-tools/checkCidr"].schema_validation_enabled,
      azapi_resource.policies["cidr-tools"].schema_validation_enabled,
      azapi_resource.product_bindings["cidr-tools/starter"].schema_validation_enabled,
    ])
    error_message = "Schema validation is on by default."
  }

  assert {
    condition     = output.mcp_server_paths == { cidr-tools = "cidr-tools", func-passthrough = "func-passthrough" }
    error_message = "The path defaults to the server key."
  }
}

run "only_operation_id_tools" {
  command = plan

  variables {
    mcp_servers = {
      geo = {
        tools = {
          listRegions = {
            description  = "List Azure regions."
            operation_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.ApiManagement/service/apim-t/apis/geo-api/operations/list-regions"
          }
        }
      }
    }
  }

  assert {
    condition     = endswith(azapi_resource.tools["geo/listRegions"].body.properties.operationId, "/apis/geo-api/operations/list-regions")
    error_message = "A server whose tools all use operation_id plans."
  }
}

run "keys_that_used_to_collide_stay_apart" {
  command = plan

  # Under the old "<server>-<tool>" key, a-b/c and a/b-c were both "a-b-c".
  variables {
    mcp_servers = {
      a-b = {
        tools    = { c = { description = "x", backing_api_name = "api", backing_operation_name = "op" } }
        products = ["c"]
      }
      a = {
        tools    = { b-c = { description = "x", backing_api_name = "api", backing_operation_name = "op" } }
        products = ["b-c"]
      }
    }
  }

  assert {
    condition     = length(azapi_resource.tools) == 2 && length(azapi_resource.product_bindings) == 2
    error_message = "Every server and tool pair gets its own tool, and every server and product pair its own binding."
  }

  assert {
    condition     = azapi_resource.tools["a-b/c"].name == "c" && azapi_resource.tools["a/b-c"].name == "b-c"
    error_message = "Each tool keeps its own name under its own server."
  }
}

run "sse_takes_both_default_endpoints" {
  command = plan

  variables {
    mcp_servers = {
      legacy = {
        backend_url = "https://legacy.example.test"
        transport   = "sse"
      }
    }
  }

  assert {
    condition = (
      azapi_resource.mcp_servers["legacy"].body.properties.mcpProperties.transportType == "sse" &&
      jsonencode(azapi_resource.mcp_servers["legacy"].body.properties.mcpProperties.endpoints) == jsonencode([
        { name = "sse", uriTemplate = "/sse" },
        { name = "message", uriTemplate = "/messages" },
      ])
    )
    error_message = "An sse server gets the sse and message endpoints."
  }
}

run "schema_validation_can_be_turned_off" {
  command = plan

  variables {
    schema_validation_enabled = false
  }

  assert {
    condition     = !azapi_resource.mcp_servers["cidr-tools"].schema_validation_enabled && !azapi_resource.tools["cidr-tools/checkCidr"].schema_validation_enabled
    error_message = "schema_validation_enabled = false reaches every resource."
  }
}

run "rejects_a_passthrough_with_tools" {
  command = plan

  variables {
    mcp_servers = {
      bad = {
        backend_url = "https://x.example.test"
        tools       = { t = { description = "x", backing_api_name = "a", backing_operation_name = "b" } }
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
        tools = { t = { description = "x", operation_id = "/subscriptions/s/resourceGroups/r/providers/Microsoft.ApiManagement/service/a/apis/b/operations/c", backing_api_name = "a", backing_operation_name = "b" } }
      }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_an_operation_id_that_is_not_an_operation" {
  command = plan

  variables {
    mcp_servers = {
      bad = {
        tools = { t = { description = "x", operation_id = "/apis/b/operations/c" } }
      }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_a_slash_in_a_server_key" {
  command = plan

  variables {
    mcp_servers = {
      "a/b" = {}
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_a_slash_in_a_tool_key" {
  command = plan

  variables {
    mcp_servers = {
      a = {
        tools = { "b/c" = { description = "x", backing_api_name = "api", backing_operation_name = "op" } }
      }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_a_slash_in_a_product" {
  command = plan

  variables {
    mcp_servers = {
      a = { products = ["b/c"] }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_an_unknown_transport" {
  command = plan

  variables {
    mcp_servers = {
      bad = { backend_url = "https://x.example.test", transport = "websocket" }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_sse_with_one_endpoint" {
  command = plan

  variables {
    mcp_servers = {
      bad = {
        backend_url = "https://x.example.test"
        transport   = "sse"
        endpoints   = [{ name = "sse", uri_template = "/sse" }]
      }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_a_streamable_endpoint_with_the_wrong_name" {
  command = plan

  variables {
    mcp_servers = {
      bad = {
        backend_url = "https://x.example.test"
        endpoints   = [{ name = "mcp", uri_template = "/mcp" }]
      }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_a_uri_template_without_a_leading_slash" {
  command = plan

  variables {
    mcp_servers = {
      bad = {
        backend_url = "https://x.example.test"
        endpoints   = [{ name = "message", uri_template = "mcp" }]
      }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_transport_without_a_backend" {
  command = plan

  variables {
    mcp_servers = {
      bad = { transport = "sse" }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_endpoints_without_a_backend" {
  command = plan

  variables {
    mcp_servers = {
      bad = { endpoints = [{ name = "message", uri_template = "/mcp" }] }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_a_relative_backend_url" {
  command = plan

  variables {
    mcp_servers = {
      bad = { backend_url = "func.example.test/runtime/webhooks" }
    }
  }

  expect_failures = [var.mcp_servers]
}

run "rejects_a_malformed_api_version" {
  command = plan

  variables {
    mcp_tool_api_version = "latest"
  }

  expect_failures = [var.mcp_tool_api_version]
}

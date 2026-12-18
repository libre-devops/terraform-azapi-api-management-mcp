# MCP servers are APIs of type mcp on the instance (an azapi-only surface: azurerm has no
# resources for it). Bodies assemble inline with null-dropping merges, per the estate azapi
# convention. azapi checks each body against its embedded schema at plan unless
# schema_validation_enabled is false; ARM validates it again on the PUT.

locals {
  # Passthrough endpoint defaults per transport; the API insists on exactly these shapes.
  default_endpoints = {
    streamable = [{ name = "message", uri_template = "/mcp" }]
    sse        = [{ name = "sse", uri_template = "/sse" }, { name = "message", uri_template = "/messages" }]
  }

  # Child resources are keyed "<server>/<tool>" and "<server>/<product>". A slash cannot appear in
  # an API Management resource name (the validations refuse it), so no two pairs share a key.
  tool_links = merge([
    for server_key, server in var.mcp_servers : {
      for tool_key, tool in server.tools : "${server_key}/${tool_key}" => {
        server_key = server_key
        tool_key   = tool_key
        tool       = tool
      }
    }
  ]...)

  product_bindings = merge([
    for server_key, server in var.mcp_servers : {
      for product in server.products : "${server_key}/${product}" => {
        server_key = server_key
        product    = product
      }
    }
  ]...)
}

resource "azapi_resource" "mcp_servers" {
  for_each = var.mcp_servers

  type      = "Microsoft.ApiManagement/service/apis@${var.mcp_server_api_version}"
  name      = each.key
  parent_id = var.api_management_id

  body = {
    properties = merge(
      {
        type                 = "mcp"
        displayName          = coalesce(each.value.display_name, each.key)
        path                 = coalesce(each.value.path, each.key)
        protocols            = each.value.protocols
        subscriptionRequired = each.value.subscription_required
      },
      each.value.description != null ? { description = each.value.description } : {},
      each.value.backend_url != null ? { serviceUrl = each.value.backend_url } : {},
      each.value.backend_url != null ? { mcpProperties = {
        transportType = coalesce(each.value.transport, "streamable")
        endpoints = [
          for e in coalesce(each.value.endpoints, local.default_endpoints[coalesce(each.value.transport, "streamable")]) : {
            name        = e.name
            uriTemplate = e.uri_template
          }
        ]
      } } : {},
    )
  }

  schema_validation_enabled = var.schema_validation_enabled

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.resource_timeouts.create
    read   = var.resource_timeouts.read
    update = var.resource_timeouts.update
    delete = var.resource_timeouts.delete
  }
}

resource "azapi_resource" "tools" {
  for_each = local.tool_links

  type      = "Microsoft.ApiManagement/service/apis/tools@${var.mcp_tool_api_version}"
  name      = each.value.tool_key
  parent_id = azapi_resource.mcp_servers[each.value.server_key].id

  body = {
    properties = {
      displayName = each.value.tool_key
      description = each.value.tool.description
      # A conditional, not coalesce(): coalesce evaluates both arguments, and the template fails
      # on a null backing_api_name when the tool sets operation_id instead.
      operationId = (
        each.value.tool.operation_id != null
        ? each.value.tool.operation_id
        : "${var.api_management_id}/apis/${each.value.tool.backing_api_name}/operations/${each.value.tool.backing_operation_name}"
      )
    }
  }

  schema_validation_enabled = var.schema_validation_enabled

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.resource_timeouts.create
    read   = var.resource_timeouts.read
    update = var.resource_timeouts.update
    delete = var.resource_timeouts.delete
  }
}

resource "azapi_resource" "policies" {
  for_each = { for k, v in var.mcp_servers : k => v if v.policy_xml_content != null }

  type      = "Microsoft.ApiManagement/service/apis/policies@${var.mcp_policy_api_version}"
  name      = "policy"
  parent_id = azapi_resource.mcp_servers[each.key].id

  body = {
    properties = {
      format = "rawxml"
      value  = each.value.policy_xml_content
    }
  }

  schema_validation_enabled = var.schema_validation_enabled

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.resource_timeouts.create
    read   = var.resource_timeouts.read
    update = var.resource_timeouts.update
    delete = var.resource_timeouts.delete
  }
}

resource "azapi_resource" "product_bindings" {
  for_each = local.product_bindings

  type      = "Microsoft.ApiManagement/service/products/apis@${var.product_binding_api_version}"
  name      = each.value.server_key
  parent_id = "${var.api_management_id}/products/${each.value.product}"

  body = {}

  schema_validation_enabled = var.schema_validation_enabled

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  depends_on = [azapi_resource.mcp_servers]

  timeouts {
    create = var.resource_timeouts.create
    read   = var.resource_timeouts.read
    update = var.resource_timeouts.update
    delete = var.resource_timeouts.delete
  }
}

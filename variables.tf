variable "api_management_id" {
  description = "Resource id of the API Management instance the MCP servers live on (the azapi parent), per the estate's pass-ids principle. MCP servers need a classic or v2 tier; Consumption is not supported."
  type        = string

  validation {
    condition     = can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.ApiManagement/service/[^/]+$", var.api_management_id))
    error_message = "api_management_id must be an API Management instance id (/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.ApiManagement/service/<name>)."
  }
}

variable "mcp_policy_api_version" {
  description = "api-version for Microsoft.ApiManagement/service/apis/policies, the server-scope policy. Defaults to 2025-09-01-preview, the version the MCP feature needs. With schema_validation_enabled, azapi refuses an api-version its embedded schema does not know (2025-09-01-preview needs azapi 2.11.0 or later)."
  type        = string
  default     = "2025-09-01-preview"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.mcp_policy_api_version))
    error_message = "mcp_policy_api_version must be an Azure api-version such as 2025-09-01-preview."
  }
}

variable "mcp_server_api_version" {
  description = "api-version for Microsoft.ApiManagement/service/apis, the MCP servers themselves. Defaults to 2025-09-01-preview, the first version with MCP servers. With schema_validation_enabled, azapi refuses an api-version its embedded schema does not know (2025-09-01-preview needs azapi 2.11.0 or later)."
  type        = string
  default     = "2025-09-01-preview"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.mcp_server_api_version))
    error_message = "mcp_server_api_version must be an Azure api-version such as 2025-09-01-preview."
  }
}

variable "mcp_servers" {
  description = <<DESC
MCP servers on the instance, keyed by server name (also the default URL path segment). Two modes,
chosen by backend_url:

  REST-backed (backend_url null): tools map API operations on the instance. Each tool names its
  backing operation either by full operation resource id (operation_id) or by
  backing_api_name + backing_operation_name, which compose against this instance. Clients connect
  to https://<gateway>/<path>/mcp.

  Passthrough (backend_url set): the gateway forwards MCP traffic to an existing MCP server (an
  Azure Functions MCP app among them). backend_url is the server's base URL and each endpoint's
  uri_template the path after it, as in Microsoft's REST samples: for Azure Functions that is
  https://<app>.azurewebsites.net/runtime/webhooks with the default /mcp endpoint. transport is
  streamable (default; one endpoint named message, /mcp) or sse (deprecated upstream; endpoints
  named sse and message, /sse and /messages). Tools come from the backend, so a passthrough server
  declares none, and transport and endpoints are refused without a backend_url.

subscription_required defaults to true: callers present Ocp-Apim-Subscription-Key (or the
configured header), which is how the gateway holds the front door while policies hold the
backend's own credentials server-side. policy_xml_content attaches the server-scope policy
(rate limits, validate-jwt, header injection such as an x-functions-key from a named value);
products binds by product id (Developer tier ships starter and unlimited built in).

Server keys, tool keys and product ids are API Management resource names, so none may contain
/ * # & + : < > or ?.
DESC
  type = map(object({
    display_name          = optional(string)
    path                  = optional(string)
    description           = optional(string)
    protocols             = optional(list(string), ["https"])
    subscription_required = optional(bool, true)

    backend_url = optional(string)
    transport   = optional(string)
    endpoints = optional(list(object({
      name         = string
      uri_template = string
    })))

    tools = optional(map(object({
      description            = string
      operation_id           = optional(string)
      backing_api_name       = optional(string)
      backing_operation_name = optional(string)
    })), {})

    policy_xml_content = optional(string)
    products           = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue(flatten([
      for server_key, s in var.mcp_servers : concat(
        [can(regex("^[^/*#&+:<>?]+$", server_key))],
        [for tool_key in keys(s.tools) : can(regex("^[^/*#&+:<>?]+$", tool_key))],
        [for product in s.products : can(regex("^[^/*#&+:<>?]+$", product))],
      )
    ]))
    error_message = "Server keys, tool keys and product ids are API Management resource names: none may be empty or contain / * # & + : < > or ?."
  }

  validation {
    condition     = alltrue([for s in values(var.mcp_servers) : s.transport == null || contains(["streamable", "sse"], coalesce(s.transport, "-"))])
    error_message = "transport must be streamable or sse."
  }

  validation {
    condition     = alltrue([for s in values(var.mcp_servers) : s.backend_url != null || (s.transport == null && s.endpoints == null)])
    error_message = "transport and endpoints only apply to a passthrough server: set backend_url, or drop them."
  }

  validation {
    condition     = alltrue([for s in values(var.mcp_servers) : s.backend_url == null || can(regex("^https?://[^/?#]+", coalesce(s.backend_url, "-")))])
    error_message = "backend_url must be an absolute http or https URL, such as https://<app>.azurewebsites.net/runtime/webhooks."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.mcp_servers) : [for e in coalesce(s.endpoints, []) : startswith(e.uri_template, "/")]
    ]))
    error_message = "Every endpoint uri_template must start with /, for example /mcp."
  }

  validation {
    condition = alltrue([
      for s in values(var.mcp_servers) : s.endpoints == null || (
        coalesce(s.transport, "streamable") == "streamable"
        ? length(coalesce(s.endpoints, [])) == 1 && alltrue([for e in coalesce(s.endpoints, []) : e.name == "message"])
        : length(coalesce(s.endpoints, [])) == 2 && sort([for e in coalesce(s.endpoints, []) : e.name]) == ["message", "sse"]
      )
    ])
    error_message = "A streamable server takes exactly one endpoint, named message; an sse server takes exactly two, named sse and message."
  }

  validation {
    condition = alltrue([
      for s in values(var.mcp_servers) : s.backend_url == null || length(s.tools) == 0
    ])
    error_message = "A passthrough server (backend_url set) declares no tools; the backend's tool surface is what clients see."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.mcp_servers) : [
        for t in values(s.tools) :
        (t.operation_id != null && t.backing_api_name == null && t.backing_operation_name == null) ||
        (t.operation_id == null && t.backing_api_name != null && t.backing_operation_name != null)
      ]
    ]))
    error_message = "Every tool sets operation_id, or backing_api_name with backing_operation_name, never a mix."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.mcp_servers) : [
        for t in values(s.tools) : t.operation_id == null || can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.ApiManagement/service/[^/]+/apis/[^/]+/operations/[^/]+$", coalesce(t.operation_id, "-")))
      ]
    ]))
    error_message = "operation_id must be an API operation resource id (.../providers/Microsoft.ApiManagement/service/<name>/apis/<api>/operations/<operation>)."
  }
}

variable "mcp_tool_api_version" {
  description = "api-version for Microsoft.ApiManagement/service/apis/tools, the tools of a REST-backed server. Defaults to 2025-09-01-preview, the first version with MCP tools. With schema_validation_enabled, azapi refuses an api-version its embedded schema does not know (2025-09-01-preview needs azapi 2.11.0 or later)."
  type        = string
  default     = "2025-09-01-preview"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.mcp_tool_api_version))
    error_message = "mcp_tool_api_version must be an Azure api-version such as 2025-09-01-preview."
  }
}

variable "product_binding_api_version" {
  description = "api-version for Microsoft.ApiManagement/service/products/apis, the product bindings. Defaults to 2025-09-01-preview, matching the servers. With schema_validation_enabled, azapi refuses an api-version its embedded schema does not know (2025-09-01-preview needs azapi 2.11.0 or later)."
  type        = string
  default     = "2025-09-01-preview"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.product_binding_api_version))
    error_message = "product_binding_api_version must be an Azure api-version such as 2025-09-01-preview."
  }
}

variable "resource_timeouts" {
  description = "Timeouts for the MCP resources; short creates surface real errors fast."
  type = object({
    create = optional(string, "10m")
    read   = optional(string, "5m")
    update = optional(string, "10m")
    delete = optional(string, "30m")
  })
  default = {}
}

variable "retry_error_message_regex" {
  description = "Optional azapi retry: regexes matched against error messages that should be retried."
  type        = list(string)
  default     = null
}

variable "schema_validation_enabled" {
  description = <<DESC
Validate every request body against the schema embedded in the azapi provider at plan, so a wrong
property fails the plan rather than the PUT. That schema only knows the api-versions the installed
azapi release shipped with, and azapi refuses any other: 2025-09-01-preview, every default here,
needs azapi 2.11.0 or later (the module's floor). When you move an api-version past what your azapi
knows, upgrade azapi or set this to false, and ARM validates the body on the PUT instead.
DESC
  type        = bool
  default     = true
  nullable    = false
}

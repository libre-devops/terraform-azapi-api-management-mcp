variable "api_management_id" {
  description = "Resource id of the API Management instance the MCP servers live on (the azapi parent), per the estate's pass-ids principle. MCP servers need a classic or v2 tier; Consumption is not supported."
  type        = string
}

variable "api_version" {
  description = "API version for the Microsoft.ApiManagement MCP surface. 2025-09-01-preview is the version the feature requires; variablised so consumers move the day a stable version ships."
  type        = string
  default     = "2025-09-01-preview"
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
  Azure Functions MCP app among them). transport is streamable (default; one message endpoint,
  /mcp) or sse (deprecated upstream; sse + message endpoints). Tools come from the backend, so a
  passthrough server declares none.

subscription_required defaults to true: callers present Ocp-Apim-Subscription-Key (or the
configured header), which is how the gateway holds the front door while policies hold the
backend's own credentials server-side. policy_xml_content attaches the server-scope policy
(rate limits, validate-jwt, header injection); products binds by product id (Developer tier
ships starter and unlimited built in).
DESC
  type = map(object({
    display_name          = optional(string)
    path                  = optional(string)
    description           = optional(string)
    protocols             = optional(list(string), ["https"])
    subscription_required = optional(bool, true)

    backend_url = optional(string)
    transport   = optional(string, "streamable")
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
  default = {}

  validation {
    condition = alltrue([
      for s in values(var.mcp_servers) : contains(["streamable", "sse"], s.transport)
    ])
    error_message = "transport must be streamable or sse."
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

output "mcp_endpoints" {
  description = "Client-facing MCP endpoints on the gateway."
  value       = { for k, p in module.api_management_mcp.mcp_server_paths : k => "${module.api_management.gateway_urls[local.apim_name]}/${p}/mcp" }
}

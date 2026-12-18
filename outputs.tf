output "mcp_server_ids" {
  description = "Map of server key to resource id."
  value       = { for k, r in azapi_resource.mcp_servers : k => r.id }
}

output "mcp_server_ids_zipmap" {
  description = "Map of server key to {name, id} for easy composition."
  value       = { for k, r in azapi_resource.mcp_servers : k => { name = k, id = r.id } }
}

output "mcp_server_paths" {
  description = "Map of server key to its gateway path segment; a client's endpoint is https://<gateway host>/<path>/mcp."
  value       = { for k, s in var.mcp_servers : k => coalesce(s.path, k) }
}

output "tool_ids" {
  description = "Map of \"<server>/<tool>\" to resource id."
  value       = { for k, r in azapi_resource.tools : k => r.id }
}

terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # 2.11.0 is the first release whose embedded schema knows 2025-09-01-preview for every type the
    # module creates (2.10.0 refuses it), so schema_validation_enabled = true works on it; the tests
    # are run against exactly this version to prove it.
    azapi = {
      source  = "Azure/azapi"
      version = ">= 2.11.0, < 3.0.0"
    }
  }
}

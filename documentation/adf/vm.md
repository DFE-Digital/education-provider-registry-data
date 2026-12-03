# Runtime VM

## Why we use it

With the current private database networking, ADF's managed runtime cannot reach both ends of the copy. The VM gives ADF a worker with that access, keeping each route to one Copy activity without relying on a laptop. The databases stay on Azure's managed services.

## Other options

- **[ADF managed runtime with private endpoints](https://learn.microsoft.com/en-us/azure/postgresql/integration/how-to-connect-data-factory-private-endpoint):** could remove this VM, but needs compatible database networking and approved network changes.
- **[An existing Windows host](https://learn.microsoft.com/en-us/azure/data-factory/create-self-hosted-integration-runtime):** could run the same self-hosted runtime if it has the required access. This avoids a dedicated VM, but we still maintain the runtime.

## Test setup

Checked 30 November 2026:

| Setting | Value |
| --- | --- |
| VM | s189t01-eprdat-dv-shir-test |
| Resource group | s189t01-eprdat-dv-rg |
| Region | UK South |
| Size | Standard_B2s |
| OS | Windows Server 2022 Datacenter Core, Gen2 |
| VNet / subnet | s189t01-tsc-test-vnet / private-storage-snet |
| Public IP | None |
| ADF runtime | AzureVmIntegrationRuntimeTest |
| Registered node | AzureVmShirTest |

The VM needs private DNS, access to BAU SQL on TCP 1433 and PostgreSQL on TCP 5432, plus outbound access to ADF/Azure Relay and Microsoft's runtime download/update services.

To replace it, install Microsoft Integration Runtime on an approved Windows VM and register it with the ADF runtime. Keep registration keys out of source control. VM provisioning is not yet in Terraform.

## Running a load

1. Start the VM. Wait for the current ADF node to be Online with messaging connected.
2. If its Windows service is stopped, run this on the VM in Administrator PowerShell:

```powershell
Start-Service DIAHostService
```

3. Run the pipeline, then deallocate the VM. PostgreSQL replication continues without it.

## Starting and stopping from ADF

VM control is still manual. On 3 December 2026, a separate read-only ADF pilot reached Azure's management API but failed because the factory identity could not read the VM's power state. The signed-in account also could not create the temporary role. The VM stayed deallocated, no data was loaded, and the temporary pipeline was removed. Start/stop timing and failure cleanup remain untested.

To finish the test, the platform team would need to grant the factory identity:

- On this VM only: `Microsoft.Compute/virtualMachines/read`, `instanceView/read`, `start/action` and `deallocate/action` (the last three use the same resource prefix).
- On this runtime only: `Microsoft.DataFactory/factories/integrationRuntimes/getStatus/action`.

The prepared pilot starts the VM, waits for the node to be Online with messaging connected, does placeholder work, then deallocates and checks the final power state. It has an intentional-failure option for checking cleanup. It does not run a data load.

Keep any future controller separate from the load pipelines. Before making it the normal entry point, coordinate all users of the shared VM and add an independent idle check for cancelled runs; a single pipeline's concurrency setting does not protect other routes. For now, use the manual steps above.

[Back to routes](README.md)

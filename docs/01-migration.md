# Part 1: Database Migration

## Goal

Move `LabSales` and `LabOps` from SQL Server 2022 on a Windows VM to **Azure SQL Database** with an **offline migration** through **Azure Database Migration Service (DMS)**, then prove that schema, relationships and data arrived unchanged.

This part has six steps:

1. **1a.** Resource group and source VM ✅
2. **1b.** Source databases and sample data ✅
3. **1c.** Migration assessment
4. **1d.** Target Azure SQL server and empty databases ✅
5. **1e.** DMS offline migration with a Self-hosted Integration Runtime
6. **1f.** Validation and results

## Concepts

**IaaS vs PaaS for SQL**

| | SQL Server on Azure VM (IaaS) | Azure SQL Database (PaaS) |
|---|---|---|
| You manage | OS, SQL patches, backups, HA, DR | Only the schema, data and queries |
| Azure manages | Hardware | Hardware, OS, patching, backups, HA, geo-replication |
| Access to the instance | Full (sysadmin, SQL Agent, cross-db queries) | Database-scoped. No `USE other_db`, no SQL Agent |
| DR | Build it yourself (Always On AG, log shipping) | Built in: geo-replication, failover groups |

**Offline vs online migration**

| | Offline | Online |
|---|---|---|
| How | Full copy once, applications stopped during the copy | Initial copy, then changes keep syncing until cutover |
| Downtime | Whole copy duration | Only the cutover |
| Target Azure SQL Database | Supported | Not supported by DMS |

**Migration assessment** checks the source for features that Azure SQL Database does not support (for example cross-database queries, SQL Agent jobs, CLR, FILESTREAM) and recommends a target tier.

**Self-hosted Integration Runtime (SHIR)** is an agent installed next to the source. DMS runs in Azure and cannot open a connection into the VM, so the SHIR reads the source locally and pushes the data out over **outbound HTTPS (443)**. No inbound port on the VM has to be opened.

```mermaid
flowchart LR
    ssms[SSMS] --> sql[(SQL Server 2022<br/>LabSales, LabOps)]
    shir[Self-hosted IR] -- reads locally --> sql
    shir -- outbound 443 --> dms[Azure DMS]
    dms -- copies data --> target[(Azure SQL Database<br/>LabSales, LabOps)]
    subgraph vm[VM: sallam-sqlvm]
        ssms
        sql
        shir
    end
```

## 1a. Resource group and source VM

### Resource group

Portal → **Resource groups** → **+ Create**

| Field | Value |
|---|---|
| Name | `sallam-cloudmart-RG` |
| Region | East US |
| Tag | `Project: CloudMart` |

![Resource group review](images/01-rg-review.png)

### Virtual machine

Portal → **Create a resource** → search **SQL Server 2022 on Windows Server 2022** → plan **Free SQL Server License: SQL Server 2022 Developer on Windows Server 2022**

The Developer edition has all Enterprise features and no SQL license cost, but is only allowed for development and testing. The Web, Standard and Enterprise plans add a SQL license charge per hour on top of the VM.

![Marketplace plan: SQL Server 2022 Developer](images/01-vm-marketplace-plan.png)

**Basics**

| Field | Value | Why |
|---|---|---|
| Resource group | `sallam-cloudmart-RG` | |
| Name | `sallam-sqlvm` | |
| Region | East US | |
| Availability options | No infrastructure redundancy required | Lab VM, deleted after the migration |
| Security type | Trusted launch | Default |
| Size | `Standard_D2nds_v6` (2 vCPU, 8 GB) | Enough for SQL Server and the SHIR together |
| Administrator account | Username + password | Password kept outside the repo |
| Public inbound ports | Allow selected: RDP (3389) | Restricted to my IP in Networking (below) |
| Licensing | Developer edition is free | Only the VM compute and Windows are billed |

**Disks**: OS disk Premium SSD (default).

**Networking**: new VNet (default). After creation, change the NSG rule for RDP so **Source = My IP address** instead of Any.

**Management**: Auto-shutdown **On** at 23:00 (my time zone). Stops the VM being billed overnight.

**SQL Server settings**

| Field | Value | Why |
|---|---|---|
| Network endpoint type | Private (within virtual network) | SSMS and the SHIR both run on the VM, so nothing outside needs port 1433 |
| Port | 1433 | Default SQL Server port |
| Enable SQL Authentication | Yes | DMS and the SHIR log in to the source with a SQL login |
| Login name | `sqladmin` | Password kept outside the repo |
| Azure Key Vault integration | No | Not needed for the lab |

![SQL Server settings tab](images/01-vm-sql-settings.png)

### Review

The portal warns that RDP is open to the internet. This is fixed right after deployment by limiting the RDP rule to my IP.

![VM review + create](images/01-vm-review.png)

### Result

The VM is running in East US: Windows Server 2022 Datacenter, `Standard D2nds v6` (2 vCPUs, 8 GiB).

![VM overview](images/01-vm-overview.png)

The RDP rule (priority 300) now allows port 3389 only from my public IP instead of Any. Port 1433 has no inbound rule: SQL Server is reachable only from inside the VNet.

![RDP limited to my IP](images/01-vm-nsg-rdp-myip.png)

### SSMS

RDP to the VM. If SSMS is not already installed, download it on the VM from Microsoft (`aka.ms/ssms`) and install it. Connect to `localhost` with Windows authentication.

#### Problem: "The certificate chain was issued by an authority that is not trusted"

**Evidence**: the first connection from SSMS failed with:

> A connection was successfully established with the server, but then an error occurred during the login process. (provider: SSL Provider, error: 0 - The certificate chain was issued by an authority that is not trusted.)

**Cause**: recent SSMS versions encrypt the connection by default (**Encryption = Mandatory**) and check the server's TLS certificate. A fresh SQL Server uses a **self-signed** certificate, which no trusted authority has signed, so the check fails. The connection reached the server; only the certificate check failed.

**Fix**: in the Connect dialog, keep **Encryption = Mandatory** and tick **Trust server certificate**. The traffic is still encrypted; only the certificate check is skipped. This is acceptable here because the connection never leaves the VM (`localhost`). In production the server would get a certificate from a trusted CA instead.

The same option is needed later when the Self-hosted IR connects to this server for the migration.

**Result**: SSMS connected over RDP to `sallam-sqlvm`, SQL Server 16.0.4255.1 (SQL Server 2022). SQL Server Agent shows as disabled; it is not needed for this project (Azure SQL Database has no SQL Agent either).

![SSMS connected to the local SQL Server](images/01-ssms-connected.png)

## 1b. Source databases

Run [`sql/01-create-source-databases.sql`](../sql/01-create-source-databases.sql) in SSMS on the VM.

| Database | Table | Rows | Notes |
|---|---|---|---|
| `LabSales` | `Customers` | 10 | Primary key, unique email |
| `LabSales` | `Orders` | 15 | Foreign key `FK_Orders_Customers` → `Customers` |
| `LabSales` | `DrProbe` | 1 | Probe table for DR tests |
| `LabOps` | `DrProbe` | 3 | Probe table for DR tests |

### Result

The script ran in one go. The quick check at the end returns the expected row counts: 10, 15, 1 and 3.

![Row counts on the source](images/01-source-counts.png)

Both databases with their tables: `LabOps` has `DrProbe`; `LabSales` has `Customers`, `DrProbe` and `Orders`.

![Source tables in Object Explorer](images/01-source-tables.png)

The relationship between customers and orders exists: `FK_Orders_Customers`, child `Orders`, parent `Customers`.

![Foreign key on the source](images/01-source-fk.png)

## 1c. Migration assessment

### Tool

The older tools are retired: Data Migration Assistant (July 2025) and the Azure SQL Migration extension for Azure Data Studio (February 2026). The assessment now lives in **SSMS 22 or later**, in the **Hybrid and Migration** workload.

| Step | Where |
|---|---|
| Add the workload | Visual Studio Installer → SSMS → **Modify** → **Hybrid and Migration** → **Modify** |
| Open the migration page | Object Explorer → right-click the instance → **Migrate SQL Server** |
| Run it | **Database Assessment** → **Run Assessment** → select `LabSales` and `LabOps` |

The assessment reads metadata only. It reports readiness per target (Azure SQL Database, Azure SQL Managed Instance, SQL Server on Azure VM), compatibility findings, a recommended size and an estimated monthly cost.

Run the assessment against both databases, check the **Azure SQL Database** target, and keep the HTML report.

Record:

| Database | Issues found | Recommended target |
|---|---|---|
| `LabSales` | _to fill_ | _to fill_ |
| `LabOps` | _to fill_ | _to fill_ |

## 1d. Target Azure SQL server and databases

Portal → **SQL databases** → **+ Create**

| Field | Value | Why |
|---|---|---|
| Resource group | `sallam-cloudmart-RG` | |
| Database name | `LabSales` (then repeat for `LabOps`) | Same names as the source |
| Server | `sallam-cloudmart-sql-cus` (new), Central US | Primary region. See the note on region below |
| Authentication | SQL and Microsoft Entra authentication | DMS logs in to the target with a SQL login |
| Elastic pool | No | |
| Compute + storage | Basic (DTU), 5 DTU, 2 GB | Cheapest tier that supports geo-replication and failover groups. Enough for a few hundred rows |
| Backup storage redundancy | Locally-redundant | Cheapest. DR comes from geo-replication in Parts 2 and 3 |

**Networking**: Public endpoint, **Allow Azure services** = Yes (DMS runs in Azure), **Add current client IP** = Yes.

**Security**: Microsoft Defender for SQL = Not now. Transparent data encryption stays on with a service-managed key (default).

**Additional settings**: Use existing data = Blank (DMS fills it), collation `SQL_Latin1_General_CP1_CI_AS` (same as the source default).

### Review

`LabSales` creates the new server:

![LabSales review: basics and networking](images/01-sqldb-labsales-review.png)

![LabSales review: security, additional settings, tags](images/01-sqldb-labsales-review-security.png)

`LabOps` reuses the same server:

![LabOps review](images/01-sqldb-labops-review.png)

### Result

Both empty databases on `sallam-cloudmart-sql-cus`, Basic 5 DTU:

![Both target databases](images/01-sqldb-list.png)

### Note on region

The source VM is in **East US** and the target server in **Central US**. The DR region is then **East US 2**, the Azure paired region of Central US. For the migration the effect is only a few milliseconds of latency per batch; DMS copies over the Azure backbone.

## 1e. DMS offline migration

_To fill while doing it: DMS resource, SHIR registration, source and target connections, table selection, start time, end time, status._

## 1f. Validation

Run [`sql/02-validate.sql`](../sql/02-validate.sql) on the source and on the target, section by section, and compare.

| Check | Source | Target | Match |
|---|---|---|---|
| `Customers` rows | 10 | | |
| `Orders` rows | 15 | | |
| `LabSales.DrProbe` rows | 1 | | |
| `LabOps.DrProbe` rows | 3 | | |
| `FK_Orders_Customers` present and trusted | Yes | | |
| `Customers` checksum | | | |
| `Orders` checksum | | | |
| Orders grand total | 4004.59 | | |

## Results

| Database | Started | Finished | Duration | Status |
|---|---|---|---|---|
| `LabSales` | | | | |
| `LabOps` | | | | |

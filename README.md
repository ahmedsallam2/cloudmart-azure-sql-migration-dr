# CloudMart: Database Migration and Disaster Recovery on Azure SQL

A hands-on project for **Azure SQL Database migration and disaster recovery**. Two business databases (`LabSales`, `LabOps`) are moved from SQL Server on a Windows VM to Azure SQL Database (PaaS), then protected against a regional outage with **Active Geo-Replication** and an **Auto-failover Group**. The two DR approaches are tested, timed, priced and compared.

Each part is documented in [`docs/`](docs/) with the concept, the exact Azure Portal settings, the scripts that were run, and screenshots.

## Architecture

```mermaid
flowchart LR
    subgraph src[Source: Azure VM, East US]
        vm[Windows Server 2022<br/>SQL Server 2022 Developer<br/>SSMS + Self-hosted IR]
        s1[(LabSales)]
        s2[(LabOps)]
        vm --- s1
        vm --- s2
    end
    dms[Azure Database<br/>Migration Service]
    vm -- "Self-hosted IR<br/>(outbound HTTPS)" --> dms
    subgraph primary[Primary region: Central US]
        p[(SQL logical server<br/>sallam-cloudmart-sql-cus)]
        p1[(LabSales)]
        p2[(LabOps)]
        p --- p1
        p --- p2
    end
    subgraph dr[DR region: West US 3]
        d[(SQL logical server<br/>sallam-cloudmart-sql-wus3)]
        d1[(LabSales<br/>readable secondary)]
        d2[(LabOps<br/>readable secondary)]
        d --- d1
        d --- d2
    end
    dms -- offline copy --> p
    p1 -. "async replication<br/>(geo-replication / failover group)" .-> d1
    p2 -. async replication .-> d2
    app[Client / SSMS] -- "read-write listener<br/>&lt;fog&gt;.database.windows.net" --> p
    app -. "read-only listener<br/>&lt;fog&gt;.secondary.database.windows.net" .-> d
```

## Azure resources

| Resource | Name | Notes |
|---|---|---|
| Resource Group | `sallam-cloudmart-RG` | East US |
| Virtual Machine | `sallam-sqlvm` | SQL Server 2022 Developer on Windows Server 2022 |
| SQL Server (logical), primary | `sallam-cloudmart-sql-cus` | Central US |
| SQL Server (logical), DR | `sallam-cloudmart-sql-wus3` | West US 3. East US 2, the paired region of Central US, is not available for SQL in this subscription |
| SQL Databases | `LabSales`, `LabOps` | On both servers after DR is set up |
| Database Migration Service | `sallam-cloudmart-dms` | Offline migration |
| Self-hosted Integration Runtime | Installed on `sallam-sqlvm` | Lets DMS read the source |
| Failover Group | `sallam-cloudmart-fog` | Part 3 |

All resources are tagged `Project: CloudMart`.

> Names and regions may change if a region or name is not available in the subscription. The tables in each part show the values that were actually used.

## Project parts

| # | Part | Azure concepts | Status |
|---|---|---|---|
| 1 | [Database migration](docs/01-migration.md) | SQL Server on VM, migration assessment, DMS offline migration, Self-hosted IR | Done |
| 2 | [Active Geo-Replication](docs/02-geo-replication.md) | Readable secondary, planned failover and failback | Done |
| 3 | [Failover Group](docs/03-failover-group.md) | Multi-database failover, listener endpoints | In progress |
| 4 | DR and cost comparison | RPO, RTO, pricing, recommendation | Not started |

## Screenshots

Screenshots are stored in [`docs/images/`](docs/images/) and shown inside each part's page. They are named `<part>-<what>.png`, for example `01-vm-overview.png`, so they sort by part.

## Scripts

| Script | Run on | What it does |
|---|---|---|
| [`sql/01-create-source-databases.sql`](sql/01-create-source-databases.sql) | Source VM | Creates `LabSales` and `LabOps` with tables, relationship and sample rows |
| [`sql/02-validate.sql`](sql/02-validate.sql) | Source and target | Row counts, foreign keys and checksums, to compare before and after migration |
| [`sql/03-dr-probe.sql`](sql/03-dr-probe.sql) | Primary / secondary | Writes and reads a timestamped probe row, to prove replication and writes after failover |

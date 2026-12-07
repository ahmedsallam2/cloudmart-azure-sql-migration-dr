# Part 3: Azure SQL Failover Group

## Goal

Protect **both** databases, `LabSales` and `LabOps`, so they fail over **together**, behind listener endpoints that keep the same name whichever region is primary. Then run a planned failover and failback, verify connectivity, data and writes through the listener, and measure the recovery time.

This part has four steps:

1. **3a.** Create the failover group ✅
2. **3b.** Validate the listeners ✅
3. **3c.** Planned failover of both databases to West US 3
4. **3d.** Planned failback to Central US

## Concepts

A **failover group** is built on the same geo-replication as Part 2, and adds two things:

| | Active geo-replication (Part 2) | Failover group (Part 3) |
|---|---|---|
| Unit of failover | One database | All databases in the group, together |
| Connection after failover | Application must switch to the other server name | Same **listener** name; DNS follows the primary |
| Read-only access | Connect to the secondary server by name | Read-only listener `<group>.secondary.database.windows.net` |
| Automatic failover | No | Optional (Microsoft-managed policy); here **Customer managed** |

**Listener endpoints**

| Listener | Points to | Use |
|---|---|---|
| `sallam-cloudmart-fog.database.windows.net` | The current **primary** | Read-write traffic |
| `sallam-cloudmart-fog.secondary.database.windows.net` | The current **secondary** | Read-only traffic, for example reports |

Each listener is a DNS **CNAME**. A failover changes where the CNAME points, so a client that reconnects reaches the new primary without any change to its connection string.

**Failover policy**: with **Customer managed**, Azure never fails the group over by itself; an operator decides. Microsoft recommends this because an automatic (Microsoft-managed) failover only triggers for a wide regional outage, after a grace period of at least one hour.

## 3a. Create the failover group

Portal → **SQL servers** → `sallam-cloudmart-sql-cus` → **Data management** → **Failover groups** → **+ Add group**

| Field | Value | Why |
|---|---|---|
| Failover group name | `sallam-cloudmart-fog` | Becomes the listener DNS name, so it must be unique in Azure |
| Server | `sallam-cloudmart-sql-wus3` (existing) | The DR server from Part 2 |
| Failover policy | Customer managed | Set by the portal as the recommended value |

![Create the failover group](images/03-fog-create.png)

**Databases**: both selected (2/2 eligible).

| Database | Secondary before | What the group does |
|---|---|---|
| `LabSales` | Already on `sallam-cloudmart-sql-wus3` (Part 2) | Reuses the existing geo-replication link |
| `LabOps` | None | Creates a new readable secondary on `sallam-cloudmart-sql-wus3` |

The summary shows one new database on the secondary server, **USD 4.90 per month** (one Basic database).

**Create standby replica** stays **No**. A standby replica is a cheaper DR-only copy that cannot be used for reads; this scenario requires readable geo-replicas.

![Databases in the failover group](images/03-fog-databases.png)

### Result

The deployment completed at 17:33 (12/07/2026, GMT+2).

![Failover group deployment](images/03-fog-deployment.png)

The group page shows the two servers on the map, Central US **Primary** and West US 3 **Secondary**, with the **Customer managed** policy:

![Failover group overview](images/03-fog-overview.png)

And the two listener endpoints:

![Listener endpoints](images/03-fog-listeners.png)

## 3b. Validate the listeners

SSMS 22 on the VM connects to the **listener names**, not to the server names. Same `sqladmin` login, since both servers have it.

![Connect to the read-write listener](images/03-fog-connect-listener.png)

The test query shows which physical server answered and whether the database accepts writes:

```sql
SELECT @@SERVERNAME AS ServerName, DB_NAME() AS Db,
       DATABASEPROPERTYEX(DB_NAME(), 'Updateability') AS Mode;
INSERT INTO dbo.DrProbe (Note) VALUES (N'fog: before failover, via listener');
SELECT TOP 3 * FROM dbo.DrProbe ORDER BY ProbeId DESC;
```

### Read-write listener: `sallam-cloudmart-fog.database.windows.net`

Both databases are served by `sallam-cloudmart-sql-cus` in **READ_WRITE** mode, and the probe row is written through the listener:

![LabSales through the read-write listener](images/03-fog-rw-labsales.png)

![LabOps through the read-write listener](images/03-fog-rw-labops.png)

### Read-only listener: `sallam-cloudmart-fog.secondary.database.windows.net`

Both databases are served by `sallam-cloudmart-sql-wus3` in **READ_ONLY** mode:

![LabSales through the read-only listener](images/03-fog-ro-labsales.png)

![LabOps through the read-only listener](images/03-fog-ro-labops.png)

| Listener | Database | Server that answered | Mode |
|---|---|---|---|
| `sallam-cloudmart-fog.database.windows.net` | `LabSales` | `sallam-cloudmart-sql-cus` | READ_WRITE |
| `sallam-cloudmart-fog.database.windows.net` | `LabOps` | `sallam-cloudmart-sql-cus` | READ_WRITE |
| `sallam-cloudmart-fog.secondary.database.windows.net` | `LabSales` | `sallam-cloudmart-sql-wus3` | READ_ONLY |
| `sallam-cloudmart-fog.secondary.database.windows.net` | `LabOps` | `sallam-cloudmart-sql-wus3` | READ_ONLY |

## 3c. Planned failover of both databases to West US 3

Failover group page → **...** on the West US 3 row (Secondary) → **Failover** → **Yes**. One action moves both databases.

After the failover, West US 3 is **Primary** and Central US is **Secondary**. The listener names have not changed:

![Failover group after failover](images/03-fog-after-failover.png)

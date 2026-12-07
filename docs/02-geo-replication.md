# Part 2: Active Geo-Replication

## Goal

Protect `LabSales` against a regional outage with a **readable secondary** in a second Azure region, prove that data replicates, then run a **planned failover** to the secondary region and a **planned failback**, timing both.

This part has four steps:

1. **2a.** Create the geo-replica âœ…
2. **2b.** Validate replication and the read-only secondary âœ…
3. **2c.** Planned failover to West US 3 ✅
4. **2d.** Planned failback to Central US ✅

## Concepts

**Active geo-replication** keeps a continuously synchronized copy of one database on a logical server in another region.

| | Primary | Geo-secondary |
|---|---|---|
| Reads | Yes | Yes (readable) |
| Writes | Yes | No, until it is promoted |
| How it gets the data | | Transaction log shipped **asynchronously** from the primary |

Because replication is **asynchronous**, the primary commits a transaction without waiting for the secondary. The secondary is usually a few seconds behind (replication lag). That lag is the data that can be lost in a real disaster: the **RPO**.

**Planned failover vs forced failover**

| | Planned failover ("Failover") | Forced failover |
|---|---|---|
| When | Drills, planned region moves; both regions healthy | Primary region is down |
| Data loss | None: the primary waits until the secondary is fully synchronized, then the roles swap | Possible: the secondary is promoted immediately with whatever it has |
| Connection strings | Change: each database keeps its own server name | Same |

With geo-replication alone, after a failover the application must connect to the **other server name**. Failover groups (Part 3) remove that step with a listener.

## 2a. Create the geo-replica

Portal â†’ **SQL databases** â†’ `LabSales` (on `sallam-cloudmart-sql-cus`) â†’ **Data management** â†’ **Replicas** â†’ **+ Create replica**

| Field | Value | Why |
|---|---|---|
| Server | `sallam-cloudmart-sql-wus3` (new), West US 3 | DR region |
| Authentication | SQL and Microsoft Entra authentication, admin `sqladmin` | Same login as the primary server |
| Compute + storage | Basic, 2 GB | A geo-secondary should match the primary's tier, or it falls behind under load |
| Backup storage redundancy | Locally-redundant | |
| Allow Azure services to access server | Yes | Firewall rules are per server and are not copied from the primary |

![Geo replica review](images/02-geo-replica-review.png)

### Note on region

The first choice was **East US 2**, the Azure paired region of Central US. The portal refused it: *Your subscription does not have access to create a server in the selected region*. **West US 3** was accepted. Geo-replication works between any two regions; pairing only adds platform benefits such as staggered updates.

### Result

The secondary `LabSales` on `sallam-cloudmart-sql-wus3` is **Online**, West US 3, Basic, **Replica type: Geo**, primary database `LabSales`.

![Geo secondary overview](images/02-geo-secondary-overview.png)

## 2b. Validate replication and the read-only secondary

The tests run in the portal's **Query editor**, one browser tab per server, logged in with `sqladmin`. Firewall rules are per server, so the new server needs its own rule for my client IP:

![Firewall rule on the West US 3 server](images/02-geo-wus3-firewall.png)

### Replication

A probe row is written on the primary (Central US):

```sql
INSERT INTO dbo.DrProbe (Note) VALUES (N'geo-rep test: written on primary');
```

The same row is read on the secondary (West US 3). `WrittenOn` shows it was written by `sallam-cloudmart-sql-cus`; the seed row from the source VM is there too, so the secondary holds the full migrated data plus the new write.

![Probe row read on the secondary](images/02-geo-read-secondary.png)

`AgeMs` (about 12 seconds) is the time between the insert and running the query by hand, not the replication lag. The lag is reported by the primary:

```sql
SELECT partner_server, role_desc, replication_state_desc, replication_lag_sec
FROM sys.dm_geo_replication_link_status;
```

| partner_server | role_desc | replication_state_desc | replication_lag_sec |
|---|---|---|---|
| `sallam-cloudmart-sql-wus3` | PRIMARY | CATCH_UP | 0 |

`CATCH_UP` is the normal running state: the secondary is connected and receiving the log. A lag of 0 seconds means that, at that moment, no committed transaction was missing on the secondary.

![Geo-replication link status](images/02-geo-link-status.png)

### The secondary is read-only

A write on the secondary fails:

> Failed to update database "LabSales" because the database is read-only.

![Write refused on the secondary](images/02-geo-secondary-readonly.png)

### Replicas before failover

Central US is **Primary** (Online), West US 3 is a **Geo replica** (Readable). The **...** menu on the replica offers **Failover** (planned, no data loss) and **Forced failover** (for a real outage).

![Replicas before failover](images/02-geo-replicas-before-failover.png)

## 2c. Planned failover to West US 3

Replicas â†’ **...** on the West US 3 row â†’ **Failover** â†’ **Yes**.

After the failover the roles are swapped: West US 3 is **Primary** (Online) and Central US is the **Geo replica** (Readable). The same page opened from the Central US database now lists it under Geo replicas.

![Replicas after failover](images/02-geo-replicas-after-failover.png)

### Writes after failover

The new primary in West US 3 accepts writes. The probe row is stamped `WrittenOn = sallam-cloudmart-sql-wus3`, and the earlier rows (seed row from the VM, test row from Central US) are all there: no data was lost.

```sql
INSERT INTO dbo.DrProbe (Note) VALUES (N'after failover: written on West US 3');
```

![Write on the new primary](images/02-geo-write-after-failover.png)

Replication now runs the other way: the same row is readable on Central US, which is now the secondary.

![New row readable on Central US](images/02-geo-read-cus-after-failover.png)

### Failover duration

From the Activity log of `LabSales` (search `failover`). The operation is **Failover Azure SQL Database Replication link**:

| Event | Time (12/07/2026, GMT+2) |
|---|---|
| Started | 15:38:12 |
| Accepted | 15:38:14 |
| Succeeded | 15:38:35 |
| **Duration** | **23 seconds** |

![Failover in the Activity log](images/02-geo-failover-activity-log.png)

The Activity log entries can take several minutes to appear after the operation finishes.

## 2d. Planned failback to Central US

Replicas → **...** on the Central US row (now the geo replica) → **Failover**. The portal confirms what will happen: Central US takes the primary role, West US 3 becomes the secondary, and all open sessions are disconnected.

![Failback confirmation](images/02-geo-failback-confirm.png)

After the failback, the roles are back to the starting point: Central US **Primary**, West US 3 **Readable**.

![Replicas after failback](images/02-geo-replicas-after-failback.png)

### Failback duration

| Event | Time (12/07/2026, GMT+2) |
|---|---|
| Started | 16:23:53 |
| Accepted | 16:23:54 |
| Succeeded | 16:24:16 |
| **Duration** | **23 seconds** |

![Failover and failback in the Activity log](images/02-geo-failback-activity-log.png)

The Activity log shows **four** role switches, not two: while waiting for the log to refresh, a second failover and failback were run. Every switch is a full planned failover with no data loss, and the timings are consistent:

| # | Direction | Started | Succeeded | Duration |
|---|---|---|---|---|
| 1 | Central US → West US 3 (failover) | 15:38:12 | 15:38:35 | 23 s |
| 2 | West US 3 → Central US (failback) | | 16:06:26 | not captured |
| 3 | Central US → West US 3 (failover) | 16:18:48 | 16:19:13 | 25 s |
| 4 | West US 3 → Central US (failback) | 16:23:53 | 16:24:16 | 23 s |

### Writes after failback

Central US accepts writes again. All rows written so far are present, including the one written in West US 3 while it was primary: nothing was lost across the role switches.

```sql
INSERT INTO dbo.DrProbe (Note) VALUES (N'after failback: written on Central US');
```

![Write after failback](images/02-geo-write-after-failback.png)

## Results

| Test | Result |
|---|---|
| Readable secondary in West US 3 | ✅ Reads work, writes refused (*database is read-only*) |
| Replication Central US → West US 3 | ✅ Probe row visible on the secondary, lag 0 s |
| Planned failover to West US 3 | ✅ 23 s and 25 s (two runs) |
| Writes after failover | ✅ Row written on West US 3, replicated back to Central US |
| Planned failback to Central US | ✅ 23 s |
| Writes after failback | ✅ Row written on Central US, all earlier rows present |

**What the application would see**: during the ~23 seconds of a planned failover, open connections are dropped (*All TDS sessions will be disconnected*). With geo-replication alone, the application must then connect to the **other server name** (`sallam-cloudmart-sql-wus3` instead of `sallam-cloudmart-sql-cus`), so the real outage is the failover time plus however long it takes to change the connection string. Part 3 removes that step with a failover group listener.

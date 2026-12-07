/* ============================================================
   CloudMart - DR probe
   Used in Parts 2 and 3 to prove:
     - data written on the primary appears on the secondary
     - the new primary accepts writes after failover / failback
   Change the Note text for each test (e.g. 'before failover',
   'after failover', 'after failback').
   ============================================================ */

-- A. On the PRIMARY (read-write): write a probe row
INSERT INTO dbo.DrProbe (Note) VALUES (N'before failover');
SELECT TOP (5) * FROM dbo.DrProbe ORDER BY ProbeId DESC;

-- B. On the SECONDARY (read-only): the same row should appear within seconds
SELECT TOP (5) *, DATEDIFF(MILLISECOND, WrittenAt, SYSUTCDATETIME()) AS AgeMs
FROM dbo.DrProbe ORDER BY ProbeId DESC;

-- C. Which role is this database in right now, and how far behind is the secondary?
--    Run on the PRIMARY.
SELECT partner_server, partner_database, role_desc,
       replication_state_desc, replication_lag_sec, last_replication
FROM sys.dm_geo_replication_link_status;

-- D. Proof that the secondary is read-only (expected error 3906)
-- INSERT INTO dbo.DrProbe (Note) VALUES (N'should fail on secondary');

-- E. Is this connection read-only or read-write?
SELECT DATABASEPROPERTYEX(DB_NAME(), 'Updateability') AS Updateability, @@SERVERNAME AS ServerName;

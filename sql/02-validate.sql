/* ============================================================
   CloudMart - validation queries
   Run the LabSales section connected to LabSales, and the
   LabOps section connected to LabOps.
   Run on the SOURCE (VM) and on the TARGET (Azure SQL) and
   compare the results: they must be identical.
   (Azure SQL does not allow USE <other db>, so each section
   is run in its own database connection.)
   ============================================================ */

/* ---------------- LabSales ---------------- */

-- 1. Tables and row counts
SELECT t.name AS TableName, SUM(p.rows) AS RowsCount
FROM sys.tables t
JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0,1)
GROUP BY t.name
ORDER BY t.name;
-- Expected: Customers 10, DrProbe 1 (before DR tests), Orders 15

-- 2. Relationship between Customers and Orders still exists and is trusted
SELECT fk.name AS ForeignKey,
       OBJECT_NAME(fk.parent_object_id)     AS ChildTable,
       OBJECT_NAME(fk.referenced_object_id) AS ParentTable,
       fk.is_disabled, fk.is_not_trusted
FROM sys.foreign_keys fk;
-- Expected: FK_Orders_Customers, Orders -> Customers, 0, 0

-- 3. Constraints and indexes
SELECT name, type_desc FROM sys.objects
WHERE type IN ('PK','UQ','F','C','D') ORDER BY type_desc, name;
SELECT OBJECT_NAME(object_id) AS TableName, name AS IndexName, type_desc
FROM sys.indexes WHERE OBJECT_SCHEMA_NAME(object_id) = 'dbo' AND name IS NOT NULL
ORDER BY TableName, IndexName;

-- 4. Data fingerprint (same numbers on source and target = same data)
SELECT 'Customers' AS TableName, COUNT(*) AS RowsCount,
       CHECKSUM_AGG(CHECKSUM(CustomerId, FullName, Email, City)) AS DataChecksum
FROM dbo.Customers
UNION ALL
SELECT 'Orders', COUNT(*),
       CHECKSUM_AGG(CHECKSUM(OrderId, CustomerId, OrderDate, Amount, Status))
FROM dbo.Orders;

-- 5. Business check: total per customer through the relationship
SELECT c.CustomerId, c.FullName, COUNT(o.OrderId) AS Orders, SUM(o.Amount) AS Total
FROM dbo.Customers c
LEFT JOIN dbo.Orders o ON o.CustomerId = c.CustomerId
GROUP BY c.CustomerId, c.FullName
ORDER BY c.CustomerId;
-- Grand total expected: 4004.59
SELECT SUM(Amount) AS GrandTotal FROM dbo.Orders;

/* ---------------- LabOps ---------------- */
-- (open a new query window connected to LabOps)

-- SELECT COUNT(*) AS RowsCount,
--        CHECKSUM_AGG(CHECKSUM(ProbeId, Note)) AS DataChecksum
-- FROM dbo.DrProbe;
-- Expected: 3 rows (before DR tests)

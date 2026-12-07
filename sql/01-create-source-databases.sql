/* ============================================================
   CloudMart - source databases on SQL Server 2022 (Azure VM)
   Run in SSMS on the VM, connected to the local instance.
   Safe to re-run: drops and recreates both databases.
   ============================================================ */

USE master;
GO

IF DB_ID('LabSales') IS NOT NULL
BEGIN
    ALTER DATABASE LabSales SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE LabSales;
END
GO
IF DB_ID('LabOps') IS NOT NULL
BEGIN
    ALTER DATABASE LabOps SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE LabOps;
END
GO

CREATE DATABASE LabSales;
GO
CREATE DATABASE LabOps;
GO

/* ---------------- LabSales ---------------- */
USE LabSales;
GO

CREATE TABLE dbo.Customers (
    CustomerId  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Customers PRIMARY KEY,
    FullName    NVARCHAR(100)     NOT NULL,
    Email       NVARCHAR(200)     NOT NULL CONSTRAINT UQ_Customers_Email UNIQUE,
    City        NVARCHAR(50)      NULL,
    CreatedAt   DATETIME2(0)      NOT NULL CONSTRAINT DF_Customers_CreatedAt DEFAULT SYSUTCDATETIME()
);

CREATE TABLE dbo.Orders (
    OrderId     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Orders PRIMARY KEY,
    CustomerId  INT               NOT NULL,
    OrderDate   DATE              NOT NULL,
    Amount      DECIMAL(10,2)     NOT NULL CONSTRAINT CK_Orders_Amount CHECK (Amount > 0),
    Status      NVARCHAR(20)      NOT NULL CONSTRAINT DF_Orders_Status DEFAULT N'New',
    CONSTRAINT FK_Orders_Customers FOREIGN KEY (CustomerId) REFERENCES dbo.Customers (CustomerId)
);

CREATE INDEX IX_Orders_CustomerId ON dbo.Orders (CustomerId);

-- DrProbe: one row per test write. Used to prove replication and writes after failover.
CREATE TABLE dbo.DrProbe (
    ProbeId     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DrProbe PRIMARY KEY,
    Note        NVARCHAR(200)     NOT NULL,
    WrittenOn   NVARCHAR(128)     NOT NULL CONSTRAINT DF_DrProbe_WrittenOn DEFAULT @@SERVERNAME,
    WrittenAt   DATETIME2(3)      NOT NULL CONSTRAINT DF_DrProbe_WrittenAt DEFAULT SYSUTCDATETIME()
);
GO

INSERT INTO dbo.Customers (FullName, Email, City) VALUES
 (N'Omar Hassan',    N'omar.hassan@cloudmart.test',    N'Cairo'),
 (N'Mona Adel',      N'mona.adel@cloudmart.test',      N'Alexandria'),
 (N'Youssef Samir',  N'youssef.samir@cloudmart.test',  N'Giza'),
 (N'Nour Khaled',    N'nour.khaled@cloudmart.test',    N'Mansoura'),
 (N'Karim Fathy',    N'karim.fathy@cloudmart.test',    N'Cairo'),
 (N'Salma Ibrahim',  N'salma.ibrahim@cloudmart.test',  N'Tanta'),
 (N'Hany Mostafa',   N'hany.mostafa@cloudmart.test',   N'Aswan'),
 (N'Dina Tarek',     N'dina.tarek@cloudmart.test',     N'Luxor'),
 (N'Ali Mahmoud',    N'ali.mahmoud@cloudmart.test',    N'Suez'),
 (N'Rana Sherif',    N'rana.sherif@cloudmart.test',    N'Ismailia');

INSERT INTO dbo.Orders (CustomerId, OrderDate, Amount, Status) VALUES
 (1, '2026-11-01', 250.00, N'Delivered'),
 (1, '2026-11-15',  99.90, N'Shipped'),
 (2, '2026-11-02', 480.50, N'Delivered'),
 (3, '2026-11-03',  75.00, N'Cancelled'),
 (3, '2026-11-20', 120.00, N'New'),
 (4, '2026-11-05', 640.00, N'Delivered'),
 (5, '2026-11-07',  35.25, N'Delivered'),
 (5, '2026-11-21', 210.00, N'Shipped'),
 (6, '2026-11-09', 999.99, N'Delivered'),
 (7, '2026-11-11',  60.00, N'New'),
 (8, '2026-11-12', 145.75, N'Shipped'),
 (9, '2026-11-14', 330.00, N'Delivered'),
 (10,'2026-11-18',  88.80, N'New'),
 (10,'2026-11-25', 412.40, N'New'),
 (2, '2026-11-28',  57.00, N'New');

INSERT INTO dbo.DrProbe (Note) VALUES (N'Seed row - created on source VM');
GO

/* ---------------- LabOps ---------------- */
USE LabOps;
GO

CREATE TABLE dbo.DrProbe (
    ProbeId     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DrProbe PRIMARY KEY,
    Note        NVARCHAR(200)     NOT NULL,
    WrittenOn   NVARCHAR(128)     NOT NULL CONSTRAINT DF_DrProbe_WrittenOn DEFAULT @@SERVERNAME,
    WrittenAt   DATETIME2(3)      NOT NULL CONSTRAINT DF_DrProbe_WrittenAt DEFAULT SYSUTCDATETIME()
);
GO

INSERT INTO dbo.DrProbe (Note) VALUES
 (N'Seed row 1 - created on source VM'),
 (N'Seed row 2 - nightly job heartbeat'),
 (N'Seed row 3 - inventory sync heartbeat');
GO

/* ---------------- Quick check ---------------- */
SELECT 'LabSales.Customers' AS TableName, COUNT(*) AS RowsCount FROM LabSales.dbo.Customers
UNION ALL SELECT 'LabSales.Orders',  COUNT(*) FROM LabSales.dbo.Orders
UNION ALL SELECT 'LabSales.DrProbe', COUNT(*) FROM LabSales.dbo.DrProbe
UNION ALL SELECT 'LabOps.DrProbe',   COUNT(*) FROM LabOps.dbo.DrProbe;
-- Expected: 10, 15, 1, 3

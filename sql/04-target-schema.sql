/* ============================================================
   CloudMart - schema only, for the TARGET Azure SQL databases
   Use this only if DMS does not create the schema itself.
   Same tables and constraints as 01-create-source-databases.sql,
   with no data: DMS copies the rows.
   Azure SQL does not allow USE <other db>, so run each section
   in a query window connected to that database.
   ============================================================ */

/* ---------------- Connected to LabSales ---------------- */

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

CREATE TABLE dbo.DrProbe (
    ProbeId     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DrProbe PRIMARY KEY,
    Note        NVARCHAR(200)     NOT NULL,
    WrittenOn   NVARCHAR(128)     NOT NULL CONSTRAINT DF_DrProbe_WrittenOn DEFAULT @@SERVERNAME,
    WrittenAt   DATETIME2(3)      NOT NULL CONSTRAINT DF_DrProbe_WrittenAt DEFAULT SYSUTCDATETIME()
);

/* ---------------- Connected to LabOps ---------------- */

-- CREATE TABLE dbo.DrProbe (
--     ProbeId     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DrProbe PRIMARY KEY,
--     Note        NVARCHAR(200)     NOT NULL,
--     WrittenOn   NVARCHAR(128)     NOT NULL CONSTRAINT DF_DrProbe_WrittenOn DEFAULT @@SERVERNAME,
--     WrittenAt   DATETIME2(3)      NOT NULL CONSTRAINT DF_DrProbe_WrittenAt DEFAULT SYSUTCDATETIME()
-- );

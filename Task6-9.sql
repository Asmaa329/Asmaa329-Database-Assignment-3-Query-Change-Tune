
/* ############################ TASK 6 ############################ */

SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO

SELECT TOP (15)
    i.InvoiceNumber,
    sp.StudentNumber,
    i.TotalAmount - i.PaidAmount AS Remaining,
    CASE WHEN i.DueAtUtc < DATEADD(DAY, -60, SYSUTCDATETIME()) THEN 'Urgent' ELSE 'Normal' END AS Urgency
FROM finance.Invoices AS i
INNER JOIN [identity].[StudentProfiles] AS sp ON sp.Id = i.StudentId
WHERE i.PaidAmount < i.TotalAmount
  AND i.DueAtUtc   < SYSUTCDATETIME()
ORDER BY Remaining DESC;
GO


/* ############################ TASK 7 ############################ */

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Users_Email')
    CREATE INDEX IX_Users_Email ON [identity].Users (Email) INCLUDE (FirstName, LastName);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Users_LastName')
    CREATE INDEX IX_Users_LastName ON [identity].Users (LastName) INCLUDE (FirstName, Email);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Users_CreatedAtUtc')
    CREATE INDEX IX_Users_CreatedAtUtc ON [identity].Users (CreatedAtUtc) INCLUDE (Email);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Payments_PaidAtUtc')
    CREATE INDEX IX_Payments_PaidAtUtc ON finance.Payments (PaidAtUtc) INCLUDE (InvoiceId, Amount);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Invoices_Number')
    CREATE INDEX IX_Invoices_Number ON finance.Invoices (InvoiceNumber);
GO

SET STATISTICS IO ON;
GO

-- 7.1 ---- BEFORE 
SELECT Id, Email FROM [identity].Users
WHERE YEAR(CreatedAtUtc) = 2026 AND MONTH(CreatedAtUtc) = 3;
-- AFTER 
SELECT Id, Email FROM [identity].Users
WHERE CreatedAtUtc >= '2026-03-01' AND CreatedAtUtc < '2026-04-01';
GO

-- 7.2 ---- BEFORE 
SELECT Id, InvoiceId, Amount FROM finance.Payments
WHERE DATEDIFF(DAY, PaidAtUtc, SYSUTCDATETIME()) <= 30;
-- AFTER
SELECT Id, InvoiceId, Amount FROM finance.Payments
WHERE PaidAtUtc >= DATEADD(DAY, -30, CAST(CAST(SYSUTCDATETIME() AS date) AS datetime2(0)));
GO

-- 7.3 ---- BEFORE 
SELECT Id, FirstName, LastName FROM [identity].Users WHERE LEFT(LastName, 3) = N'Abd';
-- AFTER
SELECT Id, FirstName, LastName FROM [identity].Users WHERE LastName LIKE N'Abd%';
GO

-- 7.4 ---- BEFORE 
SELECT * FROM operations.AuditLogs WHERE Id + 1 = 50001;
-- AFTER 
SELECT * FROM operations.AuditLogs WHERE Id = 50000;
GO

-- 7.5 ---- BEFORE
SELECT Id, TotalAmount, PaidAmount FROM finance.Invoices WHERE InvoiceNumber = N'LAB-INV-2026-000001';
-- AFTER
SELECT Id, TotalAmount, PaidAmount FROM finance.Invoices WHERE InvoiceNumber = 'LAB-INV-2026-000001';
GO

-- 7.6 
SELECT DATABASEPROPERTYEX(DB_NAME(), 'Collation') AS DatabaseCollation;   
GO
DECLARE @Email NVARCHAR(320) = N'someone@example.com';
-- BEFORE
SELECT Id, FirstName, LastName FROM [identity].Users WHERE UPPER(Email) = UPPER(@Email);
-- AFTER
SELECT Id, FirstName, LastName FROM [identity].Users WHERE Email = @Email;

GO

-- 7.7 ---- BEFORE
DECLARE @LastName NVARCHAR(100) = N'Hassan';
SELECT Id, FirstName, Email FROM [identity].Users WHERE (@LastName IS NULL OR LastName = @LastName);
-- AFTER
SELECT Id, FirstName, Email FROM [identity].Users WHERE (@LastName IS NULL OR LastName = @LastName)
OPTION (RECOMPILE);
GO

-- 7.8 -- BEFORE 
SELECT Id, Email FROM [identity].Users
WHERE CONVERT(varchar(10), CreatedAtUtc, 120) = '2026-03-15';
-- AFTER
SELECT Id, Email FROM [identity].Users
WHERE CreatedAtUtc >= '2026-03-15' AND CreatedAtUtc < '2026-03-16';
GO


/* ############################ TASK 8 ############################ */

IF OBJECT_ID('dbo.BigSort') IS NOT NULL DROP TABLE dbo.BigSort;
GO

CREATE TABLE dbo.BigSort (
    Id       INT IDENTITY(1,1) PRIMARY KEY,
    Category INT NOT NULL,
    Payload  CHAR(200) NOT NULL
);
GO

WITH N AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM N WHERE n < 1000000
)
INSERT INTO dbo.BigSort (Category, Payload)
SELECT ABS(CHECKSUM(NEWID())) % 100, REPLICATE('x', 200)
FROM N
OPTION (MAXRECURSION 0);
GO

SELECT COUNT(*) AS TotalRows FROM dbo.BigSort;  
GO
-- 8 BEFORE 
DECLARE @t TABLE (Id INT, Category INT, Payload CHAR(200));

INSERT INTO @t
SELECT Id, Category, Payload FROM dbo.BigSort;

SELECT Id, Category, Payload
FROM @t
ORDER BY Category
OPTION (USE HINT('QUERY_OPTIMIZER_COMPATIBILITY_LEVEL_140'));
GO

-- 8 AFTER 
SELECT Id, Category, Payload
INTO #t
FROM dbo.BigSort;

SELECT Id, Category, Payload
FROM #t
ORDER BY Category;
GO
DROP TABLE #t;
GO

/* ############################ TASK 9 ############################ */
-- 9.1
SELECT DISTINCT Category FROM dbo.BigSort;
GO

-- 9.1 
CREATE INDEX IX_BigSort_Category ON dbo.BigSort (Category);
GO
SELECT DISTINCT Category FROM dbo.BigSort;
GO
DROP INDEX IX_BigSort_Category ON dbo.BigSort;
GO

-- 9.2
SELECT DISTINCT Id FROM dbo.BigSort;
GO
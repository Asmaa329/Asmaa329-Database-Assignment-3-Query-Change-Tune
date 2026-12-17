
/* ############################ TASK 11 ############################ */

-- 11.1 
UPDATE academic.Courses
SET    PassingScore = 65
WHERE  DepartmentId = (SELECT Id FROM academic.Departments WHERE Code = 'DSAI');
GO

-- 11.2 
UPDATE delivery.Enrollments
SET    FinalGrade = CASE WHEN FinalScore >= 90 THEN 'A'
                         WHEN FinalScore >= 80 THEN 'B'
                         WHEN FinalScore >= 70 THEN 'C'
                         WHEN FinalScore >= 60 THEN 'D'
                         ELSE 'F' END
WHERE  CompletedAtUtc IS NOT NULL
  AND  FinalScore     IS NOT NULL;
GO

-- 11.3 
DELETE FROM [identity].Roles
WHERE  Code = 'TA' AND IsSystem = 0;
GO

-- 11.4 
DROP TABLE IF EXISTS finance.PaymentsStaging;
CREATE TABLE finance.PaymentsStaging
(
    Id                int IDENTITY(1,1) PRIMARY KEY,
    InvoiceId         bigint        NOT NULL,
    Amount            decimal(12,2) NOT NULL,
    CurrencyCode      char(3)       NOT NULL,
    ExternalReference nvarchar(200) NULL,
    PaidAtUtc         datetime2(0)  NULL
);

INSERT INTO finance.PaymentsStaging (InvoiceId, Amount, CurrencyCode, ExternalReference, PaidAtUtc)
VALUES ((SELECT TOP (1) Id FROM finance.Invoices ORDER BY Id), 1000, 'EGP', N'BANK-0001', SYSUTCDATETIME()),
       ((SELECT TOP (1) Id FROM finance.Invoices ORDER BY Id), 2500, 'EGP', N'BANK-0002', SYSUTCDATETIME()),
       ((SELECT TOP (1) Id FROM finance.Invoices ORDER BY Id),  750, 'EGP', N'BANK-0003', SYSUTCDATETIME());

SELECT * FROM finance.PaymentsStaging;

TRUNCATE TABLE finance.PaymentsStaging;
SELECT COUNT(*) AS RowsLeft FROM finance.PaymentsStaging;
GO


/* ############################ TASK 12 ############################ */

-- 12.1 
DROP TABLE IF EXISTS academic.CoursePassMarkHistory;
CREATE TABLE academic.CoursePassMarkHistory
(
    Id             bigint IDENTITY(1,1) PRIMARY KEY,
    CourseId       int          NOT NULL,
    OldPassMark    decimal(5,2) NOT NULL,
    NewPassMark    decimal(5,2) NOT NULL,
    ChangedAtUtc   datetime2(0) NOT NULL,
    ChangedBy      sysname      NOT NULL
);
GO

UPDATE academic.Courses
SET    PassingScore = 70
OUTPUT inserted.Id, deleted.PassingScore, inserted.PassingScore, SYSUTCDATETIME(), SUSER_SNAME()
INTO   academic.CoursePassMarkHistory (CourseId, OldPassMark, NewPassMark, ChangedAtUtc, ChangedBy)
WHERE  DepartmentId = (SELECT Id FROM academic.Departments WHERE Code = 'DSAI')
  AND  PassingScore <> 70;

SELECT * FROM academic.CoursePassMarkHistory;
GO

-- 12.2 
DROP TABLE IF EXISTS communication.AnnouncementsArchive;
CREATE TABLE communication.AnnouncementsArchive
(
    Id              bigint        NOT NULL,       
    SectionId       bigint        NULL,
    Title           nvarchar(200) NOT NULL,
    Body            nvarchar(max) NOT NULL,
    PublishedAtUtc  datetime2(0)  NULL,
    ExpiresAtUtc    datetime2(0)  NULL,
    CreatedByUserId bigint        NOT NULL,
    CreatedAtUtc    datetime2(0)  NOT NULL,
    UpdatedAtUtc    datetime2(0)  NOT NULL,
    Status          tinyint       NOT NULL,
    ArchivedAtUtc   datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

DELETE FROM communication.Announcements
OUTPUT deleted.Id, deleted.SectionId, deleted.Title, deleted.Body, deleted.PublishedAtUtc,
       deleted.ExpiresAtUtc, deleted.CreatedByUserId, deleted.CreatedAtUtc, deleted.UpdatedAtUtc, deleted.Status
INTO   communication.AnnouncementsArchive
       (Id, SectionId, Title, Body, PublishedAtUtc, ExpiresAtUtc, CreatedByUserId, CreatedAtUtc, UpdatedAtUtc, Status)
WHERE  ExpiresAtUtc < DATEADD(MONTH, -6, SYSUTCDATETIME());

SELECT COUNT(*) AS ArchivedRows FROM communication.AnnouncementsArchive;
GO


/* ############################ TASK 13 ############################ */

DROP TABLE IF EXISTS dbo.WebsiteCourseCatalog;
CREATE TABLE dbo.WebsiteCourseCatalog
(
    CourseId         int          NOT NULL PRIMARY KEY,
    Code             varchar(30)  NOT NULL,
    Title            nvarchar(200) NOT NULL,
    CreditHours      decimal(4,2) NOT NULL,
    IsVisible        bit          NOT NULL,
    LastSyncedAtUtc  datetime2(0) NOT NULL
);
GO

MERGE dbo.WebsiteCourseCatalog AS t
USING (SELECT Id, Code, Title, CreditHours, IsActive FROM academic.Courses) AS s
   ON t.CourseId = s.Id

WHEN NOT MATCHED BY TARGET AND s.IsActive = 1 THEN
    INSERT (CourseId, Code, Title, CreditHours, IsVisible, LastSyncedAtUtc)
    VALUES (s.Id, s.Code, s.Title, s.CreditHours, 1, SYSUTCDATETIME())

WHEN MATCHED AND (
        (s.IsActive = 1 AND (t.Code <> s.Code OR t.Title <> s.Title
                             OR t.CreditHours <> s.CreditHours OR t.IsVisible = 0))
     OR (s.IsActive = 0 AND t.IsVisible = 1)
) THEN
    UPDATE SET t.Code = s.Code, t.Title = s.Title, t.CreditHours = s.CreditHours,
               t.IsVisible = s.IsActive, t.LastSyncedAtUtc = SYSUTCDATETIME()

WHEN NOT MATCHED BY SOURCE AND t.IsVisible = 1 THEN
    UPDATE SET t.IsVisible = 0, t.LastSyncedAtUtc = SYSUTCDATETIME()

OUTPUT $action AS Action,
       COALESCE(inserted.CourseId, deleted.CourseId) AS CourseId,
       deleted.Title AS OldTitle, inserted.Title AS NewTitle,
       deleted.IsVisible AS OldVisible, inserted.IsVisible AS NewVisible;
GO
DECLARE @RenameId int = (SELECT TOP (1) Id FROM academic.Courses WHERE IsActive = 1 ORDER BY Id);
DECLARE @HideId   int = (SELECT TOP (1) Id FROM academic.Courses WHERE IsActive = 1 ORDER BY Id DESC);

UPDATE academic.Courses SET Title = Title + N' (Renamed)' WHERE Id = @RenameId;
UPDATE academic.Courses SET IsActive = 0                   WHERE Id = @HideId;
GO


SELECT * FROM dbo.WebsiteCourseCatalog ORDER BY CourseId;
GO


/* ############################ 11.5 ############################*/

DROP TABLE     IF EXISTS finance.PaymentsStaging;
DROP TABLE     IF EXISTS academic.CoursePassMarkHistory;
DROP TABLE     IF EXISTS communication.AnnouncementsArchive;
DROP TABLE     IF EXISTS dbo.WebsiteCourseCatalog;
DROP TABLE     IF EXISTS dbo.BigSort;
IF OBJECT_ID('tempdb..#OverdueInvoices') IS NOT NULL DROP TABLE #OverdueInvoices;

IF EXISTS (SELECT 1 FROM sys.default_constraints WHERE name = 'DF_Invoices_InvoiceNumber')
    ALTER TABLE finance.Invoices DROP CONSTRAINT DF_Invoices_InvoiceNumber;
DROP SEQUENCE IF EXISTS finance.InvoiceNumberSeq;
GO

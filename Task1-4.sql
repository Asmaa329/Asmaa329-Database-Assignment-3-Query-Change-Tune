
/* ############################ TASK 1 ############################ */

--1.1
SELECT  Id                                           AS InvoiceId,
        InvoiceNumber,
        StudentId,                                  
        CurrencyCode,
        TotalAmount,                                 
        PaidAmount,                                  
        TotalAmount - PaidAmount                     AS Remaining,   
        DATEDIFF(DAY, DueAtUtc, SYSUTCDATETIME())    AS DaysLate,
        DueAtUtc
INTO    #OverdueInvoices
FROM    finance.Invoices
WHERE   DueAtUtc    < SYSUTCDATETIME()      
  AND   PaidAmount  < TotalAmount;         
GO

-- 1.2  Priority
ALTER TABLE #OverdueInvoices ADD Priority varchar(10) NULL;
GO

UPDATE #OverdueInvoices
SET Priority =
    CASE
        WHEN DueAtUtc < DATEADD(MONTH, -2, SYSUTCDATETIME()) OR Remaining > 10000 THEN 'Urgent'
        WHEN DueAtUtc < DATEADD(MONTH, -1, SYSUTCDATETIME())                      THEN 'Medium'
        ELSE 'Low'
    END;
GO
-- 1.3  
SELECT  InvoiceNumber, StudentId, TotalAmount, PaidAmount, Remaining, DaysLate, Priority
FROM    #OverdueInvoices
ORDER BY CASE Priority WHEN 'Urgent' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END,
         Remaining DESC;
GO

/* ############################ TASK 2 ############################ */

-- 2.1  
INSERT INTO [academic].[Departments] (Code, Name, Description, IsActive, CreatedAtUtc, IsDeleted)
VALUES ('DSAI', N'Data Science & Artificial Intelligence',
        N'Data science and artificial intelligence department', 1, SYSUTCDATETIME(), 0);
GO

-- 2.2  
INSERT INTO [academic].[Courses] (DepartmentId, Code, Title, CreditHours, PassingScore, IsActive, CreatedAtUtc)
VALUES ((SELECT Id FROM [academic].[Departments] WHERE Code = 'DSAI'),
        'DSAI-101', N'Introduction to Data Analysis', 3, 60, 1, SYSUTCDATETIME());
GO

-- 2.3  
INSERT INTO [delivery].[AcademicTerms] (AcademicYear, TermCode, Name, StartDate,
EndDate, RegistrationStartDate , RegistrationEndDate, Status)
VALUES ( 2027, 'SUMMER', N'Summer 2027' ,'2027-06-15', '2027-08-31', '2027-05-01', '2027-06-10', 1);
GO

-- 2.4  
INSERT INTO [communication].[Announcements] (
Title , Body ,PublishedAtUtc , CreatedByUserId , CreatedAtUtc , UpdatedAtUtc , Status )
VALUES ( N'Summer 2027 registration opens on 1 May',
        N'Registration for the Summer 2027 term opens on 1 May 2027 and closes on 10 June 2027.',
        SYSUTCDATETIME(), 1 , SYSUTCDATETIME() , SYSUTCDATETIME() , 1  );  
GO

-- 2.5  
INSERT INTO [identity].Roles (Code, Name, Description, IsSystem, IsDeleted)
VALUES ('TA', N'Teaching Assistant', N'Supports instructors in sections', 1 , 0);
GO

/* ############################ TASK 3 ############################ */

-- 3.1
CREATE SEQUENCE finance.InvoiceNumberSeq
    AS INT
    START WITH 1
    INCREMENT BY 1;
GO

-- 3.2
DECLARE @n         INT    = NEXT VALUE FOR finance.InvoiceNumberSeq;
DECLARE @StudentId BIGINT = (SELECT TOP (1) Id FROM [identity].[StudentProfiles] ORDER BY Id);
DECLARE @TermId    INT    = (SELECT TOP (1) Id FROM delivery.AcademicTerms ORDER BY Id);

INSERT INTO finance.Invoices
    (InvoiceNumber, StudentId, TermId, CurrencyCode,
     IssuedAtUtc, DueAtUtc, TotalAmount, PaidAmount, CreatedAtUtc, Status)
VALUES
    (CONCAT('LAB-INV-', YEAR(SYSUTCDATETIME()), '-',
            RIGHT('000000' + CAST(@n AS VARCHAR(6)), 6)),
     @StudentId, @TermId, 'EGP',
     SYSUTCDATETIME(), DATEADD(DAY, 30, SYSUTCDATETIME()),
     4500, 0, SYSUTCDATETIME(), 1);
GO

-- 3.3
BEGIN TRANSACTION;
    SELECT NEXT VALUE FOR finance.InvoiceNumberSeq AS TakenInsideTran;  
ROLLBACK TRANSACTION;

SELECT NEXT VALUE FOR finance.InvoiceNumberSeq AS NextAfterRollback;    

/* ############################ TASK 4 ############################ */

DECLARE @NewTerm int = (SELECT Id FROM delivery.AcademicTerms WHERE Name = N'Summer 2027');
DECLARE @OldTerm int = (SELECT TOP (1) Id
                        FROM delivery.AcademicTerms
                        WHERE StartDate < '2027-06-15'
                        ORDER BY StartDate DESC);

INSERT INTO delivery.Sections (CourseId, TermId, SectionCode, Capacity, Location, CreatedAtUtc, DeliveryMode, Status)
SELECT CourseId, @NewTerm, SectionCode, Capacity, Location, SYSUTCDATETIME(), DeliveryMode, Status
FROM   delivery.Sections
WHERE  TermId = @OldTerm;

-- show the new sections
SELECT Id, CourseId, TermId, SectionCode, Capacity, Location
FROM   delivery.Sections
WHERE  TermId = @NewTerm;
GO

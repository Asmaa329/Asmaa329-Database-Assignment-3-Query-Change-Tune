
/* ############################ TASK 5 ############################ */

-- 5.1  
SELECT  Code        AS [Course Code],
        Title       AS [Course Title],
        CreditHours AS [Credit Hours]
FROM    academic.Courses
ORDER BY CreditHours DESC, Title ASC;

-- 5.2  
SELECT TOP (5) Id, StudentNumber, UserId
FROM   [identity].StudentProfiles
ORDER BY NEWID();

-- 5.3  
SELECT Id, Email
FROM [identity].[Users]
WHERE Email LIKE ' %'
   OR Email LIKE '% ';
-- 5.4  
SELECT Id, Email
FROM   [identity].Users
WHERE  Email COLLATE Latin1_General_BIN2 <> LOWER(Email) COLLATE Latin1_General_BIN2;

-- 5.5  
SELECT Id, Email
FROM   [identity].Users
WHERE  Email NOT LIKE '%@%'        
   OR  Email LIKE '@%'             
   OR  Email NOT LIKE '%@%.%';     

-- 5.6  
SELECT DISTINCT RIGHT(Email, LEN(Email) - CHARINDEX('@', Email)) AS Provider
FROM [identity].[Users]
ORDER BY Provider;

-- 5.7  
SELECT Id, Email, LastLoginAtUtc
FROM   [identity].Users
ORDER BY CASE WHEN LastLoginAtUtc IS NULL THEN 1 ELSE 0 END,
         LastLoginAtUtc DESC;

-- 5.8  
SELECT Id, InvoiceId, Amount, PaidAtUtc
FROM   finance.Payments
WHERE  PaidAtUtc >= '2026-10-01'
  AND  PaidAtUtc <  '2026-11-01';

-- 5.9
SELECT Id, Amount,
       PaidAtUtc AT TIME ZONE 'UTC' AT TIME ZONE 'Egypt Standard Time' AS PaidAtCairo
FROM finance.Payments
WHERE DATEPART(HOUR, PaidAtUtc AT TIME ZONE 'UTC' AT TIME ZONE 'Egypt Standard Time') < 5;

-- 5.10
SELECT Id, SectionId, SessionDate
FROM attendance.AttendanceSessions
WHERE DATEDIFF(DAY, '2000-01-07', SessionDate) % 7 = 0;

-- 5.11 
SELECT Id, PhoneNumber
FROM   [identity].Users
WHERE  PhoneNumber LIKE '01[0125][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
   OR  PhoneNumber LIKE '+201[0125][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]';
-- 5.11 
SELECT Id, PhoneNumber
FROM   [identity].Users
WHERE PhoneNumber LIKE '01[0125]%'
  AND LEN(PhoneNumber) = 11
  AND PhoneNumber NOT LIKE '%[^0-9]%'
UNION 
SELECT Id, PhoneNumber
FROM   [identity].Users
WHERE PhoneNumber LIKE '+201[0125]%'
  AND LEN(PhoneNumber) = 13

-- 5.12 
SELECT Id,
       CASE
           WHEN LEN(PhoneNumber) <= 5 THEN REPLICATE('*', LEN(PhoneNumber))
           ELSE CONCAT(LEFT(PhoneNumber, 3),
                       REPLICATE('*', LEN(PhoneNumber) - 5),
                       RIGHT(PhoneNumber, 2))
       END AS MaskedPhone
FROM [identity].Users
WHERE  PhoneNumber IS NOT NULL;

-- 5.13
SELECT InvoiceNumber,
       TRY_CAST(
           RIGHT(InvoiceNumber,
                 NULLIF(CHARINDEX('-', REVERSE(InvoiceNumber)), 0) - 1)
           AS INT) AS RunningNumber
FROM finance.Invoices
ORDER BY RunningNumber;

-- 5.14
SELECT Id, Title,
       CASE
           WHEN  EstimatedMinutes is NULL  THEN N'Not set'
           ELSE CONCAT(EstimatedMinutes /60, ' h ', EstimatedMinutes % 60, ' min')
       END AS Duration
FROM content.Lessons;

-- 5.15
SELECT Id, Title, Body
FROM communication.Announcements
WHERE Body  LIKE '%[%]%'
   OR Title LIKE '%[%]%';

-- 5.16 
SELECT TOP (5) WITH TIES Id, InvoiceNumber, TotalAmount
FROM   finance.Invoices
ORDER BY TotalAmount DESC;

-- 5.17 
SELECT TOP (10) PERCENT Id, InvoiceId, Amount
FROM   finance.Payments
ORDER BY Amount DESC;

-- 5.18 
SELECT Id, SectionCode, Location
FROM   delivery.Sections
WHERE  Location <> N'Hall A'
   OR  Location IS NULL;

-- 5.19
SELECT InvoiceNumber,
       TotalAmount - PaidAmount AS Remaining,
       CASE
           WHEN PaidAmount = 0 THEN N'Not paid'
           ELSE N'Partially paid'
       END AS PaymentState,
       CASE
           WHEN DueAtUtc < SYSUTCDATETIME() THEN N'Overdue'
           ELSE N'Not overdue'
       END AS OverdueStatus,
       ROUND(PaidAmount * 100.0 / NULLIF(TotalAmount, 0), 1) AS PercentPaid
FROM finance.Invoices
WHERE PaidAmount < TotalAmount
ORDER BY Remaining DESC;

-- 5.20 
SELECT Id, Email, CreatedAtUtc
FROM   [identity].Users
ORDER BY CreatedAtUtc DESC, Id DESC          
OFFSET 40 ROWS FETCH NEXT 20 ROWS ONLY;

-- 5.21 
DECLARE @LastSeenId bigint = 1000;           
SELECT TOP (50) Id, OccurredAtUtc, ActionCode, EntityName
FROM   operations.AuditLogs
WHERE  Id > @LastSeenId
ORDER BY Id;

-- 5.22 
SELECT TOP (10) Id, InvoiceId, Amount, PaidAtUtc
FROM   finance.Payments
WHERE  PaidAtUtc IS NOT NULL
ORDER BY PaidAtUtc DESC, Id DESC;

-- 5.23
SELECT DISTINCT TOP (10)
       UPPER(TRIM(Title)) AS Title,
       LEN(TRIM(Title))   AS TitleLength,
       CASE
           WHEN EstimatedMinutes IS NULL THEN N'Not set'
           WHEN EstimatedMinutes <= 15   THEN N'Quick'
           WHEN EstimatedMinutes <= 45   THEN N'Standard'
           ELSE N'Long'
       END AS LessonLength
FROM content.Lessons
WHERE IsPublished = 1
  AND LEN(TRIM(Title)) > 40
ORDER BY TitleLength DESC, Title;

-- 5.24
SELECT TOP (12)
       CONVERT(CHAR(7), DueAtUtc, 126) AS DueMonth,
       CurrencyCode,
       CASE
           WHEN PaidAmount = 0 THEN N'Not paid'
           ELSE N'Partially paid'
       END AS PaymentState,
       COUNT(*)                        AS InvoiceCount,
       SUM(TotalAmount - PaidAmount)   AS TotalRemaining
FROM finance.Invoices
WHERE DueAtUtc < SYSUTCDATETIME()
  AND PaidAmount < TotalAmount
GROUP BY CONVERT(CHAR(7), DueAtUtc, 126),
         CurrencyCode,
         CASE WHEN PaidAmount = 0 THEN N'Not paid' ELSE N'Partially paid' END
ORDER BY DueMonth DESC, CurrencyCode, PaymentState;
# Database Assignment 3 — NOTES
## Tasks 1–4 (short notes)
- **1:** `SELECT … INTO #OverdueInvoices` — a *local* temp table lives only in the session, so real invoices are never touched. Priority uses real month arithmetic (`DATEADD(MONTH, …)`), not "60 days".
- **3:** A `SEQUENCE` belongs to the database, not to a table, so any application gets the next number. A `DEFAULT` on `InvoiceNumber` builds `LAB-INV-<year>-<6 digits>`. **3.3:** the rolled-back number is **not** returned. Sequences are not transactional (this is what makes them fast and safe for concurrency), so the numbering has a **gap**. Gaps are normal; if Finance needs gap-free numbers, a counter table with a lock is needed, which costs concurrency.
- **4:** One `INSERT … SELECT` copies all sections of the previous term. The new term id is looked up by `TermCode`, never hard-coded.

## Task 5 (short notes on the tricky ones)
- **5.3:** `Email <> TRIM(Email)` misses trailing spaces, because SQL Server **ignores trailing spaces in string comparison**. `DATALENGTH` counts all bytes, so it catches both sides.
- **5.4:** With a case-insensitive collation `Email <> LOWER(Email)` finds nothing. A binary collation (`Latin1_General_BIN2`) compares real characters.
- **5.8:** half-open range `>= 1 Oct AND < 1 Nov` includes 31 Oct 23:59:59, and uses an index. `BETWEEN … '2026-10-31'` would lose that day.
- **5.10:** `DATEDIFF(DAY,'19000101',date) % 7 = 4` — 1900-01-01 was a Monday. It does not depend on `DATEFIRST` or language.
- **5.18:** `Location <> 'Hall A'` drops NULL rows (NULL comparison is UNKNOWN), so `OR Location IS NULL` is needed.
- **5.19:** `NULLIF(TotalAmount, 0)` avoids divide-by-zero.
- **5.21:** keyset paging (`WHERE Id > @LastSeenId ORDER BY Id`) seeks directly; `OFFSET` has to read and throw away all skipped rows, so page 10,000 would be slow.
---

## Task 6 — Reading the Execution Plan

### 1. My Guess (Before Running)
1. **Clustered Index Scan** on `finance.Invoices` because there is no index on `PaidAmount` or `DueAtUtc`, and `PaidAmount < TotalAmount` compares two columns.
2. **Join (Nested Loops or Hash Match)** with `identity.StudentProfiles` using a **Clustered Index Seek** on `PK_StudentProfiles`.
3. **Compute Scalar** to calculate both `Remaining` (`TotalAmount - PaidAmount`) and `Urgency` (`CASE`).
4. **Top N Sort** on `Remaining DESC` to return the top 15 rows.

---

### 2. Actual Numbers (`SET STATISTICS IO, TIME ON;`)

| Item | Number from my run | Meaning |
|---|---|---|
| Logical reads — `Invoices` | `11,007` | 8 KB pages read from memory (scan reads the whole table). |
| Logical reads — `StudentProfiles` | `180` | Pages read by the seeks on the inner side of the join (`Scan count 0` because it used index seeks). |
| Physical / read-ahead reads | `Invoices`: `1` physical, `10,461` read-ahead; `StudentProfiles`: `14` physical, `0` read-ahead; `Worktable`: `305` read-ahead | Pages read from disk (including `Worktable` read-ahead from the `tempdb` sort spill). |
| CPU time / elapsed time | `1,265 ms` / `675 ms` (execution) + `15 ms` / `42 ms` (parse & compile) | CPU time (`1,265 ms`) is higher than elapsed (`675 ms`) because 4 parallel threads worked simultaneously. |
| Scan count | `Invoices`: `5` (1 coordinator + 4 parallel threads); `StudentProfiles`: `0`; `Worktable`: `0` | How many times each table was scanned/accessed. |

> **Notes on the numbers:**
> - **CPU time > Elapsed time (`1,265 ms` vs `675 ms`):** The query ran in parallel across 4 threads, so total CPU work across all threads exceeded the wall-clock time the user waited.
> - **`Worktable` (`read-ahead reads: 305`):** Directly caused by the `Sort` operator spilling to `tempdb` when the memory grant was insufficient for the actual row count.

---

### 3. Actual Execution Plan Operators (Right to Left)

1. **Clustered Index Scan (`[finance].[Invoices].[PK_Invoices]`) — Cost: 48% (`0.295s`)**
   - **What it does:** Reads all `700,000` rows in `Invoices` and applies the `WHERE` filter (`DueAtUtc < SYSUTCDATETIME() AND PaidAmount < TotalAmount`) as a **Predicate**.
   - **Why chosen:** No suitable index exists for `DueAtUtc` / `PaidAmount`, so SQL Server scanned the whole clustered index (and suggested a Missing Index on `DueAtUtc` with **40.6838% impact**).
   - **Key Properties:**
     - *Estimated vs Actual Rows:* `206,324` estimated vs `406,031` actual (**196%**).
     - *Actual Number of Rows Read:* `700,000` (all rows read, filtered down to `406,031`).
     - *Number of Executions:* `4` (ran in parallel across 4 threads).
     - *Estimated Cost:* Operator `8.10302` (`I/O: 7.71794`, `CPU: 0.385078`), Subtree `8.10302`.
     - *Estimated Row Size:* `62 B`.
     - *Ordered:* `False`.
     - *Output List:* `InvoiceNumber`, `StudentId`, `DueAtUtc`, `TotalAmount`, `PaidAmount`.

2. **Compute Scalar (Node ID 6 — First) — Cost: 0%**
   - **What it does:** Calculates `Expr1002` (`TotalAmount - PaidAmount` = `Remaining`) before sorting.
   - **Key Properties:**
     - *Estimated Rows:* `206,324`.
     - *Estimated Cost:* Operator `0.035` (`CPU: 0.035`, `I/O: 0`), Subtree `8.13802`.
     - *Estimated Row Size:* `71 B`.
     - *Output List:* `InvoiceNumber`, `StudentId`, `DueAtUtc`, `Expr1002`.

3. **Sort (Node ID 5) — Cost: 51% (`0.573s`)  WARNING**
   - **What it does:** Sorts the filtered invoices descending by `Expr1002` (`Remaining`).
   - **Why there is a warning:** **Spill to `tempdb`!** Because SQL Server underestimated the rows (`206,324` vs `406,031` actual coming in), the granted memory (`33,440 KB`) was not enough.
   - **Warning details:** `Spill level 1`, `4 spilled thread(s)`, wrote `2,674` pages to `tempdb` and read `2,674` pages back.
   - **Key Properties:**
     - *Estimated vs Actual Rows:* `15` estimated vs `60` actual (**400%**, i.e., 15 rows per thread × 4 threads).
     - *Number of Executions:* `4` (`Actual Rebinds: 4`, `Actual Rewinds: 0`).
     - *Estimated Cost:* Operator `8.67338` (`I/O: 0.0056306`, `CPU: 8.35973`), Subtree `16.8114`.
     - *Estimated Row Size:* `53 B`.
     - *Order By:* `Expr1002 Descending`.

4. **Clustered Index Seek (`[identity].[StudentProfiles].[PK_StudentProfiles]`) — Cost: 0% (`0.006s`)**
   - **What it does:** Jumps directly to each student row using `sp.Id = i.StudentId` (**Seek Predicate**) to fetch `StudentNumber`.
   - **Key Properties:**
     - *Estimated vs Actual Executions:* `16.0000727` estimated vs `60` actual.
     - *Actual Rows Read / Returned:* `60`.
     - *Estimated Cost:* Operator `0.0524708` (`I/O: 0.003125`, `CPU: 0.0001581`), Subtree `0.0524708`.
     - *Estimated Row Size:* `26 B`, *Ordered:* `True`.

5. **Nested Loops (Inner Join — Node ID 3) — Cost: 0% (`0.578s`)**
   - **What it does:** For each row coming out of the `Sort` (outer input), runs the `Clustered Index Seek` on `StudentProfiles` (inner input) and outputs matching rows.
   - **Key Properties:**
     - *Estimated vs Actual Rows:* `15` estimated vs `60` actual (**400%**).
     - *Number of Executions:* `4`.
     - *Estimated Cost:* Operator `0.0000292` (`CPU: 0.431218`, `I/O: 0`), Subtree `16.8639`.
     - *Estimated Row Size:* `62 B`.

6. **Parallelism — Gather Streams (Node ID 2) — Cost: 0% (`0.582s`)**
   - **What it does:** Merges the sorted streams from the 4 parallel worker threads into a single ordered stream (`Expr1002 DESC`).
   - **Key Properties:**
     - *Estimated vs Actual Rows:* `15` vs `15` (**100%**).
     - *Number of Executions:* `1`.
     - *Estimated Cost:* Operator `0.0286`, Subtree `16.8925`.
     - *Estimated Row Size:* `62 B`.

7. **Top (Node ID 1) — Cost: 0% (`0.582s`)**
   - **What it does:** Keeps only the first `15` rows (`Top Expression: (15)`) after the parallel streams are gathered.
   - **Key Properties:**
     - *Estimated vs Actual Rows:* `15` vs `15` (**100%**).
     - *Estimated Cost:* Operator `0` (`CPU: 0.0000015`), Subtree `16.8925`.
     - *Estimated Row Size:* `62 B`.

8. **Compute Scalar (Node ID 0 — Second) — Cost: 0%**
   - **What it does:** Calculates `Expr1003` (`Urgency`: `'Urgent'` / `'Normal'` `CASE` expression) **only for the final 15 rows** instead of all `406,031` rows.
   - **Key Properties:**
     - *Estimated Rows:* `15`.
     - *Estimated Cost:* Operator `0` (`CPU: 0.0000015`), Subtree `16.8925`.
     - *Estimated Row Size:* `61 B`.
     - *Output List:* `InvoiceNumber`, `StudentNumber`, `Expr1002`, `Expr1003`.

---

### 4. Where My Guess Was Wrong
1. **Parallelism & `tempdb` Spill:** I did not expect the query to run in **parallel across 4 threads** (`Parallelism — Gather Streams`) or for the `Sort` to **spill to `tempdb`** (`Spill level 1`, `2,674` pages) due to the underestimated row count (`206,324` vs `406,031`).
2. **Position of `Sort` vs `Join`:** I guessed the join would happen before the sort. In reality, SQL Server sorted `Invoices` **first** (keeping top 15 per thread = 60 rows total), **then** joined only those 60 rows with `StudentProfiles` — which is much cheaper.
3. **Split `Compute Scalar`:** Instead of one `Compute Scalar`, SQL Server split it into two: `Remaining` was calculated **early** (needed for `ORDER BY`), while `Urgency` (`CASE`) was postponed until **after `TOP (15)`** so it only runs 15 times.
4. **Separate `Top` Operator:** Instead of a single combined `Top N Sort`, SQL Server used a `Sort` per thread followed by `Gather Streams` and a separate `Top` operator.

## Task 7 — Make it faster

Before/after: take the plan and `SET STATISTICS IO` numbers from `Task6-9.sql` and paste them in the table.

| # | Problem (found in the plan) | Fix | Reads before → after |
|---|---|---|---|
| 7.1 | `YEAR()` / `MONTH()` wrap the column → the index cannot be searched → Index **Scan** | March as a range: `>= '2026-03-01' AND < '2026-04-01'` → Index **Seek** | `420003 → 6928` |
| 7.2 | `DATEDIFF(…, column, …)` — function on the column | Column alone on the left: `PaidAtUtc >= DATEADD(DAY,-30, today at 00:00)` (same rows, because DATEDIFF counts midnights) | `406052 → 12089` |
| 7.3 | `LEFT(LastName,3)` — function on the column | `LastName LIKE N'Abd%'` (prefix search can seek) | `420003 → 14780` |
| 7.4 | `Id + 1 = 50001` — calculation on the column | `Id = 50000` → Clustered Index Seek | `12058000 → 1` |
| 7.5 | `N'…'` is nvarchar, the column is varchar → data-type precedence converts the **column** (`CONVERT_IMPLICIT` warning on SELECT) → scan | Use a varchar value: `'LAB-INV-…'` | `700000 → 0` |
| 7.6 | `UPPER(Email)` — function on the column. The database collation is case-**in**sensitive (`_CI_`), so the function is not needed | `Email = @Email` | `420003 → 0` |
| 7.7 | `@x IS NULL OR col = @x` — one cached plan must work for NULL and for values, so it cannot seek | `OPTION (RECOMPILE)` (or dynamic SQL / `IF` branches) — plan is built for the real value | `420003 → 14782` |
| 7.8 | `CONVERT(varchar(10), CreatedAtUtc, 120) = '2026-03-15'` — converts the column | range: `>= '2026-03-15' AND < '2026-03-16'` | `420003 → 0` |


---

## Task 8 — When the Estimate Is Wrong

- **Setup:** Created `dbo.BigSort` (`1,000,000` rows) with `Id` (PK), `Category`, and `Payload` (`CHAR(200)`).
- **Before (Why it happened):** Copied rows into a **Table Variable (`@t`)** and sorted by `Category`. Table variables do not maintain row-count statistics (and under older compatibility / estimation rules the optimizer underestimates rows), so the `Sort` operator received a **memory grant** too small for the actual rows coming in.
- **What happened:** The `Sort` ran out of granted memory and spilled data to **`tempdb`** (`Sort Warning` / spill).
- **Spill level:**
  - **Spill level 1:** One extra pass — spilled rows are written to `tempdb` and read back once.
  - **Spill level 2+:** Multiple/recursive passes when even the spilled data exceeds pass limits (much worse).
  - **Spilled threads:** How many parallel worker threads spilled to `tempdb`.
- **Why it is slow:** Memory is much faster than disk; spilling adds `tempdb` writes/reads, extra I/O and CPU overhead, wait times, and contention on `tempdb`.
- **Fix:** Used a **Temporary Table (`#t`)** instead of `@t` (which has statistics so SQL Server estimates row counts accurately and grants proper memory). Re-running the sort shows **no spill warning**.

---

## Task 9 — One of Each

- **`SELECT DISTINCT Category FROM dbo.BigSort;` (no index on `Category`):**
  - **Operator used:** **Hash Match (Aggregate)** — builds an in-memory hash table of unique `Category` values as rows stream in, requiring a memory grant and no pre-sorted input.
  - **Cheaper alternative:** **Stream Aggregate** — scans already-sorted input and compares adjacent rows directly with no hash table or sort memory grant needed.
  - **What is needed for Stream Aggregate:** Input ordered by `Category` (for example, creating an index on `Category` so SQL Server can scan it in order instead of sorting or hashing).
- **`SELECT DISTINCT Id FROM dbo.BigSort;` (`Id` is Primary Key / Unique):**
  - Since `Id` is unique, there are no duplicate rows to eliminate; SQL Server can satisfy the query via an index/scan without needing expensive duplicate removal (or shows a trivial/streamed plan on the unique key).
---

## Task 10 — Numbers (INT/BIGINT IDENTITY) or GUIDs?

| | Numbers (`int`/`bigint`, IDENTITY/SEQUENCE) | GUIDs (`uniqueidentifier`) |
|---|---|---|
| Size | 4 or 8 bytes | 16 bytes — makes every index and every foreign key bigger (indexes copy the clustered key) |
| Insert speed | Always increasing → inserts at the end of the clustered index, no page splits | `NEWID()` is random → inserts all over the index, page splits, fragmentation, worse cache use. `NEWSEQUENTIALID()` or UUIDv7 helps |
| Generated by | The database only (needs a round trip to know the id) | Anywhere — application, mobile app, offline; no round trip, easy to create parent and children in one go |
| Merging / multi-database | Collisions when merging databases or in distributed systems | Globally unique, ideal for replication, microservices, merging data |
| Security | Guessable and sequential (`/orders/1001`) → enumeration attacks, leaks how many records exist | Not guessable (not a security control by itself, but it helps) |
| Readability | Easy to read, type, debug, sort | Long, hard to read |
| Sorting by creation | The id gives the order | Random GUIDs give no order |

**My answer:** use `int`/`bigint` for most internal tables (this LMS: users, invoices, enrollments) because they are small, fast, and keep the clustered index tight. Use GUIDs when ids must be created outside the database, when several systems or databases are merged, or when ids are public in URLs — preferably sequential GUIDs / UUIDv7, and often as an *extra* public column while the clustered key stays a `bigint`.

---

## Tasks 11–13 (short notes)
- **11.4:** `TRUNCATE TABLE` is the fastest way to empty a table: it deallocates pages instead of logging every deleted row, and resets the identity. It does not work if a foreign key points to the table, so the staging table has none.
- **12.1 / 12.2:** `OUTPUT INTO` records the changes **in the same statement**, so the change and its history succeed or fail together.
- **13:** one `MERGE`: `NOT MATCHED BY TARGET` inserts new active courses; `MATCHED` updates changed ones; courses that are no longer active (or no longer exist) are **hidden** (`IsVisible = 0`), never deleted. The conditions on each clause (`t.Title <> s.Title …`) make a third run change nothing, which is what makes the sync safe to run every night.
- **11.5:** `DROP … IF EXISTS`, in the right order (default constraint before its sequence, procedure before table). 

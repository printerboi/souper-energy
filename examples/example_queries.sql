-- ========================================
-- Complex Library Database (SQLite)
-- ========================================

-- Drop existing tables (for re-runs)
DROP TABLE IF EXISTS Reservations;
DROP TABLE IF EXISTS Loans;
DROP TABLE IF EXISTS Members;
DROP TABLE IF EXISTS Books;
DROP TABLE IF EXISTS Authors;

-- ========================================
-- Tables
-- ========================================

CREATE TABLE Authors (
    AuthorID INTEGER PRIMARY KEY,
    Name TEXT NOT NULL,
    Country TEXT CHECK (length(Country) >= 2)
);

CREATE TABLE Books (
    BookID INTEGER PRIMARY KEY,
    Title TEXT NOT NULL,
    Genre TEXT,
    PublishedYear INTEGER CHECK (PublishedYear > 0),
    AuthorID INTEGER NOT NULL,
    CopiesAvailable INTEGER DEFAULT 1 CHECK (CopiesAvailable >= 0),
    FOREIGN KEY (AuthorID) REFERENCES Authors(AuthorID)
);

CREATE TABLE Members (
    MemberID INTEGER PRIMARY KEY,
    Name TEXT NOT NULL,
    JoinDate TEXT DEFAULT (date('now')),
    Email TEXT UNIQUE
);

CREATE TABLE Loans (
    LoanID INTEGER PRIMARY KEY,
    BookID INTEGER NOT NULL,
    MemberID INTEGER NOT NULL,
    LoanDate TEXT DEFAULT (date('now')),
    DueDate TEXT,
    ReturnedDate TEXT,
    FOREIGN KEY (BookID) REFERENCES Books(BookID),
    FOREIGN KEY (MemberID) REFERENCES Members(MemberID)
);

CREATE TABLE Reservations (
    ReservationID INTEGER PRIMARY KEY,
    BookID INTEGER NOT NULL,
    MemberID INTEGER NOT NULL,
    ReservationDate TEXT DEFAULT (date('now')),
    FOREIGN KEY (BookID) REFERENCES Books(BookID),
    FOREIGN KEY (MemberID) REFERENCES Members(MemberID),
    UNIQUE (BookID, MemberID) -- No duplicate reservations per member/book
);

-- ========================================
-- Indexes
-- ========================================
CREATE INDEX idx_books_genre ON Books(Genre);
CREATE INDEX idx_loans_member ON Loans(MemberID);

-- ========================================
-- Triggers
-- ========================================

-- Prevent loaning a book if no copies are available
CREATE TRIGGER trg_prevent_loan_if_unavailable
BEFORE INSERT ON Loans
FOR EACH ROW
BEGIN
    SELECT CASE
        WHEN (SELECT CopiesAvailable FROM Books WHERE BookID = NEW.BookID) <= 0
        THEN RAISE(ABORT, 'No copies available for this book.')
    END;
END;

-- Reduce available copies when a loan is made
CREATE TRIGGER trg_reduce_copies_on_loan
AFTER INSERT ON Loans
FOR EACH ROW
BEGIN
    UPDATE Books
    SET CopiesAvailable = CopiesAvailable - 1
    WHERE BookID = NEW.BookID;
END;

-- Increase available copies when a book is returned
CREATE TRIGGER trg_increase_copies_on_return
AFTER UPDATE OF ReturnedDate ON Loans
FOR EACH ROW
WHEN NEW.ReturnedDate IS NOT NULL AND OLD.ReturnedDate IS NULL
BEGIN
    UPDATE Books
    SET CopiesAvailable = CopiesAvailable + 1
    WHERE BookID = NEW.BookID;
END;

-- ========================================
-- Sample Data
-- ========================================

INSERT INTO Authors (Name, Country) VALUES
('George Orwell', 'United Kingdom'),
('Jane Austen', 'United Kingdom'),
('Mark Twain', 'United States'),
('Haruki Murakami', 'Japan');

INSERT INTO Books (Title, Genre, PublishedYear, AuthorID, CopiesAvailable) VALUES
('1984', 'Dystopian', 1949, 1, 2),
('Animal Farm', 'Political Satire', 1945, 1, 1),
('Pride and Prejudice', 'Romance', 1813, 2, 3),
('Adventures of Huckleberry Finn', 'Adventure', 1884, 3, 2),
('Kafka on the Shore', 'Magical Realism', 2002, 4, 1);

INSERT INTO Members (Name, Email) VALUES
('Alice Smith', 'alice@example.com'),
('Bob Johnson', 'bob@example.com'),
('Charlie Brown', 'charlie@example.com');

INSERT INTO Loans (BookID, MemberID, LoanDate, DueDate) VALUES
(1, 1, date('now', '-10 days'), date('now', '+20 days')),
(3, 2, date('now', '-5 days'), date('now', '+25 days'));

INSERT INTO Reservations (BookID, MemberID) VALUES
(5, 3);

-- ========================================
-- Views
-- ========================================

CREATE VIEW vw_CurrentLoans AS
SELECT
    l.LoanID,
    b.Title,
    m.Name AS MemberName,
    l.LoanDate,
    l.DueDate,
    l.ReturnedDate
FROM Loans l
JOIN Books b ON l.BookID = b.BookID
JOIN Members m ON l.MemberID = m.MemberID
WHERE l.ReturnedDate IS NULL;

CREATE VIEW vw_BookAvailability AS
SELECT
    b.Title,
    a.Name AS Author,
    b.CopiesAvailable
FROM Books b
JOIN Authors a ON b.AuthorID = a.AuthorID;

-- ========================================
-- Example Queries
-- ========================================

-- 1. List all books with their authors and available copies
SELECT b.Title, a.Name AS Author, b.CopiesAvailable
FROM Books b
JOIN Authors a ON b.AuthorID = a.AuthorID;

-- 2. Find overdue loans
SELECT m.Name, b.Title, l.DueDate
FROM Loans l
JOIN Members m ON l.MemberID = m.MemberID
JOIN Books b ON l.BookID = b.BookID
WHERE l.DueDate < date('now') AND l.ReturnedDate IS NULL;

-- 3. Top authors by number of books in library
SELECT a.Name, COUNT(b.BookID) AS BookCount
FROM Authors a
JOIN Books b ON a.AuthorID = b.AuthorID
GROUP BY a.AuthorID
ORDER BY BookCount DESC;

-- 4. Members who have borrowed more than 1 book
SELECT m.Name, COUNT(l.LoanID) AS TotalLoans
FROM Members m
JOIN Loans l ON m.MemberID = l.MemberID
GROUP BY m.MemberID
HAVING COUNT(l.LoanID) > 1;

-- 5. Use window function to rank books by publication year
SELECT Title, PublishedYear,
       RANK() OVER (ORDER BY PublishedYear DESC) AS PubRank
FROM Books;

-- 6. Show all current loans via the view
SELECT * FROM vw_CurrentLoans;

-- 7. Show book availability via the view
SELECT * FROM vw_BookAvailability;

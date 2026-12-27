-- BIDEX schema for MySQL 8.0.16+ (older versions ignore CHECK). All tables are in 3NF.
CREATE DATABASE IF NOT EXISTS bidex CHARACTER SET utf8mb4;   -- the database
USE bidex;                                     -- following statements run inside it

CREATE TABLE categories (                        -- lookup table: each category name stored once
  name VARCHAR(80) PRIMARY KEY                   -- natural primary key
) ENGINE=InnoDB;                                 -- InnoDB gives transactions and foreign keys
INSERT INTO categories VALUES ('Electronics'),('Furniture'),('Office Supplies'),
  ('Industrial Equipment'),('Tools & Hardware'),('Raw Materials'),('Other');

CREATE TABLE users (                             -- every account
  id INT AUTO_INCREMENT PRIMARY KEY,             -- surrogate key
  name VARCHAR(120) NOT NULL,                    -- display name
  email VARCHAR(255) NOT NULL UNIQUE,            -- candidate key: one account per email
  password_hash CHAR(64) NOT NULL,               -- PBKDF2 output in hex, never the password
  salt CHAR(32) NOT NULL,                        -- random per user
  role VARCHAR(20) NOT NULL,                     -- CUSTOMER or DISTRIBUTOR
  company VARCHAR(200) NOT NULL DEFAULT '',      -- optional
  phone VARCHAR(30) NOT NULL DEFAULT '',         -- optional
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT ck_role CHECK (role IN ('CUSTOMER','DISTRIBUTOR'))   -- domain constraint
) ENGINE=InnoDB;

CREATE TABLE supplier_categories (               -- M:N between suppliers and categories (1NF: no lists)
  user_id INT NOT NULL,
  category VARCHAR(80) NOT NULL,
  PRIMARY KEY (user_id, category),               -- composite key prevents duplicates
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,   -- removed with the user
  FOREIGN KEY (category) REFERENCES categories(name)              -- must be a real category
) ENGINE=InnoDB;

CREATE TABLE requirements (                      -- what a customer wants to buy
  id INT AUTO_INCREMENT PRIMARY KEY,
  customer_id INT NOT NULL,                      -- owner
  product_name VARCHAR(200) NOT NULL,
  category VARCHAR(80) NOT NULL,
  quantity INT NOT NULL,
  unit VARCHAR(30) NOT NULL DEFAULT 'units',
  location VARCHAR(120) NOT NULL,
  budget DECIMAL(14,2) NULL,                     -- optional total budget, private to the owner
  description TEXT NOT NULL,
  deadline DATE NOT NULL,                        -- last day for quotations
  status VARCHAR(20) NOT NULL DEFAULT 'Open',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (customer_id) REFERENCES users(id),
  FOREIGN KEY (category) REFERENCES categories(name),
  CONSTRAINT ck_req_qty CHECK (quantity > 0),
  CONSTRAINT ck_req_budget CHECK (budget IS NULL OR budget > 0),
  CONSTRAINT ck_req_status CHECK (status IN ('Open','Closed','Awarded')),
  INDEX ix_req_status (status, deadline)         -- speeds up "open requirements" searches
) ENGINE=InnoDB;

CREATE TABLE quotations (                        -- a supplier's offer
  id INT AUTO_INCREMENT PRIMARY KEY,
  requirement_id INT NOT NULL,
  distributor_id INT NOT NULL,
  unit_price DECIMAL(12,2) NOT NULL,             -- total is derived in a view, not stored
  brand VARCHAR(120) NOT NULL,
  model VARCHAR(120) NOT NULL DEFAULT '',
  warranty_years INT NOT NULL,
  delivery_days INT NOT NULL,
  spec_match VARCHAR(10) NOT NULL DEFAULT 'Full',
  notes TEXT NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'Pending',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_one_quote (requirement_id, distributor_id),       -- one quote per supplier
  FOREIGN KEY (requirement_id) REFERENCES requirements(id),
  FOREIGN KEY (distributor_id) REFERENCES users(id),
  CONSTRAINT ck_price CHECK (unit_price > 0),
  CONSTRAINT ck_warranty CHECK (warranty_years BETWEEN 0 AND 50),
  CONSTRAINT ck_delivery CHECK (delivery_days BETWEEN 1 AND 730),
  CONSTRAINT ck_match CHECK (spec_match IN ('Full','Partial')),
  CONSTRAINT ck_q_status CHECK (status IN ('Pending','Accepted','Rejected'))
) ENGINE=InnoDB;

CREATE TABLE orders (                            -- only facts about the order itself
  id INT AUTO_INCREMENT PRIMARY KEY,
  quotation_id INT NOT NULL UNIQUE,              -- 1:1; customer, supplier, product come via joins
  platform_fee DECIMAL(14,2) NOT NULL,           -- stored because the fee rate may change later
  delivery_address VARCHAR(500) NOT NULL,
  payment_method VARCHAR(40) NOT NULL DEFAULT 'Credit / Debit Card',
  payment_terms VARCHAR(120) NOT NULL DEFAULT '30% advance, 70% on delivery',
  payment_status VARCHAR(20) NOT NULL DEFAULT 'Unpaid',
  status VARCHAR(20) NOT NULL DEFAULT 'Pending',
  expected_delivery DATE NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (quotation_id) REFERENCES quotations(id),
  CONSTRAINT ck_o_status CHECK (status IN ('Pending','In Progress','Delivered','Cancelled'))
) ENGINE=InnoDB;

CREATE TABLE reviews (                           -- customer's rating of a delivered order
  order_id INT PRIMARY KEY,                      -- at most one review per order
  stars TINYINT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (order_id) REFERENCES orders(id),
  CONSTRAINT ck_stars CHECK (stars BETWEEN 1 AND 5)
) ENGINE=InnoDB;

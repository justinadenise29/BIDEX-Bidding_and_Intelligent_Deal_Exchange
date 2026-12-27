# Database design

## ER diagram
```mermaid
erDiagram
    users ||--o{ requirements : posts
    users ||--o{ quotations : submits
    users ||--o{ supplier_categories : selects
    categories ||--o{ supplier_categories : includes
    categories ||--o{ requirements : classifies
    requirements ||--o{ quotations : receives
    quotations ||--o| orders : becomes
    orders ||--o| reviews : gets
```

## Relational schema (PK in bold, FK marked with ->)
- categories(**name**)
- users(**id**, name, email UNIQUE, password_hash, salt, role, company, phone, created_at)
- supplier_categories(**user_id** -> users, **category** -> categories)
- requirements(**id**, customer_id -> users, product_name, category -> categories, quantity, unit, location, budget, description, deadline, status, created_at)
- quotations(**id**, requirement_id -> requirements, distributor_id -> users, unit_price, brand, model, warranty_years, delivery_days, spec_match, notes, status, created_at; UNIQUE(requirement_id, distributor_id))
- orders(**id**, quotation_id -> quotations UNIQUE, platform_fee, delivery_address, payment_method, payment_terms, payment_status, status, expected_delivery, created_at)
- reviews(**order_id** -> orders, stars, created_at)

## Normalization
| Form | How it is met |
|---|---|
| 1NF | Every column holds one value. A supplier's category list became `supplier_categories`. |
| 2NF | The only composite key table has no other columns, so there are no partial dependencies. |
| 3NF | No column depends on another non-key column. `total_price`, `total_payable`, `rating` and the customer, supplier and product of an order are worked out in views. |

`platform_fee` and `expected_delivery` are stored on purpose: they record what was agreed when the order was placed.

## DBMS concepts used
| Concept | Where |
|---|---|
| Primary, foreign, unique, composite keys | `01_schema.sql` |
| NOT NULL, DEFAULT, CHECK constraints | `01_schema.sql` |
| Index | `ix_req_status` (InnoDB also indexes keys) |
| Joins, LEFT JOIN, aggregate, GROUP BY | `v_supplier_rating`, `v_orders` |
| Views | four views in `02_logic.sql` |
| Window functions | `v_quote_scores` |
| Triggers | `trg_quote_open`, `trg_order_status` |
| Stored procedure | `accept_quotation` |
| Transactions, commit, rollback, row locks | `accept_quotation`, `Db.saveCategories` |
| Access control (GRANT, least privilege) | `setup.sh`, `docker-compose.yml` |
| SQL injection prevention | `?` placeholders in `Db.java` |

## Queries to show in a demo
```sql
SELECT * FROM v_quote_scores WHERE requirement_id = 1 ORDER BY score DESC;
SELECT category, COUNT(*) AS requests, AVG(budget) FROM requirements GROUP BY category;
SELECT distributor, rating FROM v_supplier_rating ORDER BY rating DESC;
```

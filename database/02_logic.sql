-- Views, triggers and a stored procedure. Run after 01_schema.sql with the mysql client.
USE bidex;

-- View: quotations plus the derived total (unit price x requested quantity).
CREATE VIEW v_quotations AS
SELECT q.id, q.requirement_id, q.distributor_id, q.unit_price,
       CAST(q.unit_price * r.quantity AS DECIMAL(20,2)) AS total_price,  -- derived, never stored
       q.brand, q.model, q.warranty_years, q.delivery_days, q.spec_match, q.notes, q.status, q.created_at
FROM quotations q JOIN requirements r ON r.id = q.requirement_id;        -- join to get quantity

-- View: each supplier's average rating (aggregate with LEFT JOIN so new suppliers show 0).
CREATE VIEW v_supplier_rating AS
SELECT u.id AS distributor_id,
       IF(u.company = '', u.name, u.company) AS distributor,             -- display name
       COALESCE(AVG(rv.stars), 0) AS rating                              -- 0 when not rated
FROM users u
LEFT JOIN quotations q ON q.distributor_id = u.id
LEFT JOIN orders o ON o.quotation_id = q.id
LEFT JOIN reviews rv ON rv.order_id = o.id
WHERE u.role = 'DISTRIBUTOR'
GROUP BY u.id, u.name, u.company;

-- View: weighted score using window functions: price 50%, delivery 25%, warranty 15%, rating 10%.
CREATE VIEW v_quote_scores AS
SELECT q.*, s.distributor, s.rating,
  ROUND((0.50 * MIN(q.total_price) OVER w / q.total_price                -- cheapest gets full marks
       + 0.25 * MIN(q.delivery_days) OVER w / q.delivery_days            -- fastest gets full marks
       + 0.15 * COALESCE(q.warranty_years / NULLIF(MAX(q.warranty_years) OVER w, 0), 0)
       + 0.10 * s.rating / 5)
       * IF(q.spec_match = 'Full', 1, 0.9), 4) AS score                  -- 10% penalty for partial
FROM v_quotations q JOIN v_supplier_rating s ON s.distributor_id = q.distributor_id
WHERE q.status <> 'Rejected'                                             -- filtered before windows
WINDOW w AS (PARTITION BY q.requirement_id);                             -- compare within one request

-- View: an order with everything reached through its quotation.
CREATE VIEW v_orders AS
SELECT o.id, o.quotation_id, q.requirement_id, r.customer_id, q.distributor_id,
       r.product_name AS product, r.quantity, q.total_price AS amount, o.platform_fee,
       q.total_price + o.platform_fee AS total_payable,                  -- derived
       o.delivery_address, o.payment_method, o.payment_terms, o.payment_status, o.status,
       o.expected_delivery, o.created_at, rv.stars
FROM orders o
JOIN v_quotations q ON q.id = o.quotation_id
JOIN requirements r ON r.id = q.requirement_id
LEFT JOIN reviews rv ON rv.order_id = o.id;                              -- NULL until reviewed

DELIMITER //
-- Trigger: the database itself refuses quotes on closed or expired requirements.
CREATE TRIGGER trg_quote_open BEFORE INSERT ON quotations FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM requirements WHERE id = NEW.requirement_id
                 AND status = 'Open' AND deadline >= CURDATE() FOR SHARE) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '409:Requirement is not open for quotations';
  END IF;
END//

-- Trigger: only legal order status moves are allowed.
CREATE TRIGGER trg_order_status BEFORE UPDATE ON orders FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status AND NOT (
       (OLD.status = 'Pending' AND NEW.status IN ('In Progress','Cancelled')) OR
       (OLD.status = 'In Progress' AND NEW.status IN ('Delivered','Cancelled'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '409:That order status change is not allowed';
  END IF;
END//

-- Procedure: accept one quote, reject the rest and award, as one transaction with a row lock.
CREATE PROCEDURE accept_quotation(IN p_quote INT, IN p_customer INT)
BEGIN
  DECLARE v_req INT;
  DECLARE v_owner INT;
  DECLARE v_status VARCHAR(20);
  DECLARE v_qstatus VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;   -- undo on any error
  START TRANSACTION;
  SET v_req = (SELECT requirement_id FROM quotations WHERE id = p_quote);
  IF v_req IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '404:Quotation not found';
  END IF;
  SELECT customer_id, status INTO v_owner, v_status
    FROM requirements WHERE id = v_req FOR UPDATE;                       -- lock: one accept at a time
  IF v_owner <> p_customer THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '403:Not your requirement';
  END IF;
  SELECT status INTO v_qstatus FROM quotations WHERE id = p_quote FOR UPDATE;
  IF v_status = 'Awarded' OR v_qstatus <> 'Pending' THEN                 -- Closed is now allowed
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '409:Requirement already awarded';
  END IF;
  UPDATE quotations SET status = IF(id = p_quote, 'Accepted', 'Rejected') WHERE requirement_id = v_req;
  UPDATE requirements SET status = 'Awarded' WHERE id = v_req;
  COMMIT;                                                                -- all changes together
END//
DELIMITER ;

CREATE TABLE IF NOT EXISTS products (
    id    SERIAL PRIMARY KEY,
    name  TEXT NOT NULL,
    price NUMERIC(10,2) NOT NULL CHECK (price >= 0)
);

CREATE TABLE IF NOT EXISTS stock (
    product_id INT PRIMARY KEY REFERENCES products(id),
    quantity   INT NOT NULL CHECK (quantity >= 0)
);

CREATE TABLE IF NOT EXISTS orders (
    id         SERIAL PRIMARY KEY,
    product_id INT NOT NULL REFERENCES products(id),
    quantity   INT NOT NULL CHECK (quantity > 0),
    total      NUMERIC(10,2) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT now()
);

INSERT INTO products (id, name, price) VALUES
    (1, 'Keyboard', 4500.00),
    (2, 'Mouse', 1800.00),
    (3, 'Monitor', 32000.00)
ON CONFLICT (id) DO NOTHING;

SELECT setval(
    pg_get_serial_sequence('products', 'id'),
    COALESCE((SELECT MAX(id) FROM products), 1),
    true
);

INSERT INTO stock (product_id, quantity) VALUES
    (1, 20),
    (2, 50),
    (3, 5)
ON CONFLICT (product_id) DO NOTHING;

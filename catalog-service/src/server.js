const express = require("express");
const { Pool, types } = require("pg");

// Return PostgreSQL NUMERIC values as JS numbers in JSON responses.
types.setTypeParser(1700, (val) => parseFloat(val));

const port = Number(process.env.PORT || 3000);

const pool = new Pool({
  host: process.env.DB_HOST || "localhost",
  port: Number(process.env.DB_PORT || 5432),
  database: process.env.DB_NAME || "shopdb",
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
});

const app = express();
app.use(express.json());

app.use((req, res, next) => {
  res.on("finish", () => {
    console.log(`${req.method} ${req.originalUrl} ${res.statusCode}`);
  });
  next();
});

app.get("/health", async (_req, res) => {
  try {
    await pool.query("SELECT 1");
    res.json({ status: "ok" });
  } catch (err) {
    console.error("GET /health DB check failed:", err.message);
    res.status(503).json({ status: "error", error: "database unavailable" });
  }
});

app.get("/products", async (_req, res) => {
  try {
    const { rows } = await pool.query(
      "SELECT id, name, price FROM products ORDER BY id ASC"
    );
    res.json(rows);
  } catch (err) {
    console.error("GET /products failed:", err.message);
    res.status(500).json({ error: "internal error" });
  }
});

app.get("/products/:id", async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: "product id must be a positive integer" });
  }

  try {
    const { rows } = await pool.query(
      "SELECT id, name, price FROM products WHERE id = $1",
      [id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ error: "product not found" });
    }
    return res.json(rows[0]);
  } catch (err) {
    console.error(`GET /products/${id} failed:`, err.message);
    return res.status(500).json({ error: "internal error" });
  }
});

app.post("/products", async (req, res) => {
  const name = typeof req.body?.name === "string" ? req.body.name.trim() : "";
  const price = Number(req.body?.price);

  if (!name || !Number.isFinite(price) || price < 0) {
    return res.status(400).json({
      error: "body must include non-empty 'name' and non-negative numeric 'price'",
    });
  }

  try {
    const { rows } = await pool.query(
      "INSERT INTO products (name, price) VALUES ($1, $2) RETURNING id, name, price",
      [name, price]
    );
    return res.status(201).json(rows[0]);
  } catch (err) {
    console.error("POST /products failed:", err.message);
    return res.status(500).json({ error: "internal error" });
  }
});

const server = app.listen(port, () => {
  console.log(`catalog-service listening on :${port}`);
});

async function shutdown(signal) {
  console.log(`received ${signal}, shutting down`);
  server.close(async () => {
    await pool.end();
    process.exit(0);
  });
}

process.on("SIGTERM", () => shutdown("SIGTERM"));
process.on("SIGINT", () => shutdown("SIGINT"));

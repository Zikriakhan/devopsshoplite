import { useCallback, useEffect, useState } from "react";

const SERVICES = [
  { key: "catalog", label: "Catalog", url: "/api/catalog/health" },
  { key: "inventory", label: "Inventory", url: "/api/inventory/health" },
  { key: "orders", label: "Orders", url: "/api/orders/health" },
];

export default function App() {
  const [health, setHealth] = useState({});
  const [products, setProducts] = useState([]);
  const [stockByProduct, setStockByProduct] = useState({});
  const [orders, setOrders] = useState([]);
  const [productId, setProductId] = useState("");
  const [quantity, setQuantity] = useState(1);
  const [submitting, setSubmitting] = useState(false);
  const [feedback, setFeedback] = useState(null);
  const [loadError, setLoadError] = useState(null);

  const loadHealth = useCallback(async () => {
    const entries = await Promise.all(
      SERVICES.map(async (svc) => {
        try {
          const res = await fetch(svc.url);
          if (!res.ok) return [svc.key, "down"];
          const data = await res.json();
          return [svc.key, data.status === "ok" ? "ok" : "down"];
        } catch {
          return [svc.key, "down"];
        }
      })
    );
    setHealth(Object.fromEntries(entries));
  }, []);

  const loadStoreData = useCallback(async () => {
    setLoadError(null);
    try {
      const [prodRes, ordersRes] = await Promise.all([
        fetch("/api/catalog/products"),
        fetch("/api/orders/orders"),
      ]);

      if (!prodRes.ok) throw new Error(`Catalog returned ${prodRes.status}`);
      if (!ordersRes.ok) throw new Error(`Orders returned ${ordersRes.status}`);

      const prodList = await prodRes.json();
      const orderList = await ordersRes.json();

      const stockEntries = await Promise.all(
        prodList.map(async (p) => {
          try {
            const r = await fetch(`/api/inventory/stock/${p.id}`);
            if (!r.ok) return [p.id, null];
            const data = await r.json();
            return [p.id, data.quantity];
          } catch {
            return [p.id, null];
          }
        })
      );

      setProducts(prodList);
      setStockByProduct(Object.fromEntries(stockEntries));
      setOrders(orderList);
      setProductId((prev) => (prev || (prodList[0] ? String(prodList[0].id) : "")));
    } catch (err) {
      setLoadError(err.message || "Failed to load store data");
    }
  }, []);

  const refreshAll = useCallback(async () => {
    await Promise.all([loadHealth(), loadStoreData()]);
  }, [loadHealth, loadStoreData]);

  useEffect(() => {
    refreshAll();
  }, [refreshAll]);

  async function handleOrderSubmit(e) {
    e.preventDefault();
    setSubmitting(true);
    setFeedback(null);

    try {
      const res = await fetch("/api/orders/orders", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          productId: Number(productId),
          quantity: Number(quantity),
        }),
      });
      const data = await res.json().catch(() => ({}));

      if (!res.ok) {
        setFeedback({
          type: "error",
          text: data.error || `Order failed (HTTP ${res.status})`,
        });
      } else {
        setFeedback({
          type: "success",
          text: `Order #${data.id} placed — total ${Number(data.total).toLocaleString()}`,
        });
        await refreshAll();
      }
    } catch (err) {
      setFeedback({ type: "error", text: err.message || "Network error" });
    } finally {
      setSubmitting(false);
    }
  }

  const productName = (id) => {
    const match = products.find((p) => p.id === id);
    return match ? match.name : `Product #${id}`;
  };

  return (
    <div className="page">
      <header className="topbar">
        <div>
          <h1>ShopLite</h1>
          <p className="subtitle">Multi-service online shop</p>
        </div>
        <div className="status-bar" aria-label="Backend health status">
          {SERVICES.map((svc) => {
            const state = health[svc.key] || "checking";
            return (
              <span key={svc.key} className={`badge badge-${state}`}>
                <span className="dot" />
                {svc.label}: {state}
              </span>
            );
          })}
          <button type="button" className="btn-secondary" onClick={refreshAll}>
            Refresh
          </button>
        </div>
      </header>

      {loadError && <div className="alert alert-error">{loadError}</div>}

      <main className="grid">
        <section className="card">
          <h2>Products &amp; Live Stock</h2>
          {products.length === 0 ? (
            <p className="muted">No products available.</p>
          ) : (
            <table>
              <thead>
                <tr>
                  <th>ID</th>
                  <th>Product</th>
                  <th>Price</th>
                  <th>In Stock</th>
                </tr>
              </thead>
              <tbody>
                {products.map((p) => {
                  const qty = stockByProduct[p.id];
                  return (
                    <tr key={p.id}>
                      <td>{p.id}</td>
                      <td>{p.name}</td>
                      <td>{Number(p.price).toLocaleString()}</td>
                      <td>
                        {qty === null || qty === undefined ? (
                          <span className="muted">n/a</span>
                        ) : (
                          <span className={qty === 0 ? "stock-out" : "stock-ok"}>
                            {qty}
                          </span>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          )}
        </section>

        <section className="card">
          <h2>Place an Order</h2>
          <form onSubmit={handleOrderSubmit} className="order-form">
            <label>
              Product
              <select
                value={productId}
                onChange={(e) => setProductId(e.target.value)}
                required
              >
                {products.map((p) => (
                  <option key={p.id} value={p.id}>
                    {p.name} ({Number(p.price).toLocaleString()})
                  </option>
                ))}
              </select>
            </label>

            <label>
              Quantity
              <input
                type="number"
                min="1"
                step="1"
                value={quantity}
                onChange={(e) => setQuantity(e.target.value)}
                required
              />
            </label>

            <button type="submit" disabled={submitting || !productId}>
              {submitting ? "Placing order..." : "Submit Order"}
            </button>

            {feedback && (
              <div className={`alert alert-${feedback.type}`}>
                {feedback.text}
              </div>
            )}
          </form>
        </section>

        <section className="card card-wide">
          <h2>Past Orders</h2>
          {orders.length === 0 ? (
            <p className="muted">No orders placed yet.</p>
          ) : (
            <table>
              <thead>
                <tr>
                  <th>Order #</th>
                  <th>Product</th>
                  <th>Qty</th>
                  <th>Total</th>
                  <th>Placed At</th>
                </tr>
              </thead>
              <tbody>
                {orders.map((o) => (
                  <tr key={o.id}>
                    <td>{o.id}</td>
                    <td>{productName(o.productId)}</td>
                    <td>{o.quantity}</td>
                    <td>{Number(o.total).toLocaleString()}</td>
                    <td>{new Date(o.createdAt).toLocaleString()}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </section>
      </main>
    </div>
  );
}

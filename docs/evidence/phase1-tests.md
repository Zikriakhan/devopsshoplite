# Phase 1 Verification Evidence

## Docker Image Sizes (`docker images`)

| Image | Budget | DISK USAGE | CONTENT SIZE | Status |
| --- | --- | --- | --- | --- |
| `shop-proxy:1.0.0` | 60 MB | 21.7 MB | 6.13 MB | Pass |
| `shop-frontend:1.0.0` | 60 MB | 21.9 MB | 6.18 MB | Pass |
| `shop-catalog:1.0.0` | 200 MB | 190 MB | 50.5 MB | Pass |
| `shop-inventory:1.0.0` | 30 MB | 21.3 MB | 4.8 MB | Pass |
| `shop-orders:1.0.0` | 300 MB | 160 MB | 64.8 MB | Pass |

```text
IMAGE                  ID             DISK USAGE   CONTENT SIZE   EXTRA
shop-catalog:1.0.0     dc615d6c28df        190MB         50.5MB   U
shop-frontend:1.0.0    c566d931041c       21.9MB         6.18MB   U
shop-inventory:1.0.0   ba3538276077       21.3MB          4.8MB   U
shop-orders:1.0.0      b149ce7ef407        160MB         64.8MB   U
shop-proxy:1.0.0       517e6859a0ad       21.7MB         6.13MB   U
```

## Phase 1 Isolation & Functional Tests

> Note: Run locally with `--resolve shoplite.test:80:127.0.0.1` where `shoplite.test` was not yet added to the Windows hosts file.

### Test 1 — The app loads by name

```bash
curl -sI --resolve shoplite.test:80:127.0.0.1 http://shoplite.test
```

```text
HTTP/1.1 200 OK
Server: nginx/1.27.5
Date: Tue, 01 Dec 2026 07:52:22 GMT
Content-Type: text/html
Content-Length: 393
Connection: keep-alive
Last-Modified: Tue, 01 Dec 2026 07:38:09 GMT
ETag: "6b0e7961-189"
Accept-Ranges: bytes
```

### Test 2 — APIs work through the proxy and the frontend

```bash
curl -sS --resolve shoplite.test:80:127.0.0.1 http://shoplite.test/api/catalog/products
```

```json
[{"id":1,"name":"Keyboard","price":4500},{"id":2,"name":"Mouse","price":1800},{"id":3,"name":"Monitor","price":32000}]
```

### Test 3 — An order works end to end

```bash
curl -sS -w "\nHTTP_CODE:%{http_code}\n" -X POST --resolve shoplite.test:80:127.0.0.1 http://shoplite.test/api/orders/orders -H "Content-Type: application/json" -d '{"productId":1,"quantity":2}'
curl -sS --resolve shoplite.test:80:127.0.0.1 http://shoplite.test/api/inventory/stock/1
```

```text
{"id":1,"productId":1,"quantity":2,"total":9000.00,"createdAt":"2026-12-01T07:52:23.942981"}
HTTP_CODE:201
{"productId":1,"quantity":18}
```

### Test 4 — Only the proxy is published

```bash
curl -sS http://localhost:3000
curl -sS http://localhost:8081
curl -sS http://localhost:8082
docker ps --format '{{.Names}} {{.Ports}}'
```

```text
curl: (7) Failed to connect to localhost port 3000 after 2249 ms: Could not connect to server
curl: (7) Failed to connect to localhost port 8081 after 2231 ms: Could not connect to server
curl: (7) Failed to connect to localhost port 8082 after 2221 ms: Could not connect to server
proxy 0.0.0.0:80->80/tcp, [::]:80->80/tcp
frontend 80/tcp
orders 8082/tcp
inventory 8081/tcp
catalog 3000/tcp
postgres 5432/tcp
```

### Test 5 — The proxy can't reach the backends

```bash
docker run --rm --network edge-net busybox wget -T 3 -qO- http://catalog:3000/health
```

```text
wget: bad address 'catalog:3000'
```

### Test 6 — The frontend network can't see Postgres

```bash
docker run --rm --network frontend-net busybox wget -T 3 -qO- http://postgres:5432
```

```text
wget: bad address 'postgres:5432'
```

### Test 7 — Backends reach each other on `backend-net`

```bash
docker run --rm --network backend-net busybox wget -qO- http://catalog:3000/health
```

```text
{"status":"ok"}
```

### Test 8 — Postgres has no internet

```bash
docker exec postgres wget -T 5 -qO- https://example.com
```

```text
wget: bad address 'example.com'
```

### Test 9 — Data survives a restart

```bash
./scripts/down.sh
./scripts/up.sh
curl -sS --resolve shoplite.test:80:127.0.0.1 http://shoplite.test/api/orders/orders
```

```text
Stopping and removing containers...
Removing networks...
Keeping volume pgdata (pass --purge to delete data).
Created network: edge-net
Created network: frontend-net
Created network: backend-net
Starting postgres...
postgres is healthy
Starting backend services (tag: 1.0.0)...
catalog is healthy
inventory is healthy
orders is healthy
Starting frontend (tag: 1.0.0)...
frontend is healthy
Starting proxy (tag: 1.0.0)...
proxy is healthy
ShopLite is up at http://shoplite.test
[{"id":1,"productId":1,"quantity":2,"total":9000.00,"createdAt":"2026-12-01T07:52:23.942981"}]
```

### Test 10 — Only `--purge` deletes data

```bash
./scripts/down.sh --purge
./scripts/up.sh
curl -sS --resolve shoplite.test:80:127.0.0.1 http://shoplite.test/api/orders/orders
curl -sS --resolve shoplite.test:80:127.0.0.1 http://shoplite.test/api/inventory/stock/1
```

```text
Stopping and removing containers...
Removing networks...
Removing volume pgdata...
Created network: edge-net
Created network: frontend-net
Created network: backend-net
Created volume: pgdata
Starting postgres...
postgres is healthy
Starting backend services (tag: 1.0.0)...
catalog is healthy
inventory is healthy
orders is healthy
Starting frontend (tag: 1.0.0)...
frontend is healthy
Starting proxy (tag: 1.0.0)...
proxy is healthy
ShopLite is up at http://shoplite.test
[]
{"productId":1,"quantity":20}
```

### Test 11 — Only the domain is served

```bash
curl -v http://127.0.0.1
curl -v -H 'Host: other.test' http://127.0.0.1
```

```text
*   Trying 127.0.0.1:80...
* Connected to 127.0.0.1 (127.0.0.1) port 80
> GET / HTTP/1.1
> Host: 127.0.0.1
* Empty reply from server
curl: (52) Empty reply from server

*   Trying 127.0.0.1:80...
* Connected to 127.0.0.1 (127.0.0.1) port 80
> GET / HTTP/1.1
> Host: other.test
* Empty reply from server
curl: (52) Empty reply from server
```

## Network Inspection (`docker network inspect edge-net frontend-net backend-net`)

```json
[
    {
        "Name": "edge-net",
        "Id": "0103d18e7e0eec8b9af10d6e5ae956b616cd945c397233644c196cdd36613590",
        "Created": "2026-12-01T07:54:05.665000109Z",
        "Scope": "local",
        "Driver": "bridge",
        "EnableIPv4": true,
        "EnableIPv6": false,
        "IPAM": {
            "Driver": "default",
            "Options": {},
            "Config": [
                {
                    "Subnet": "172.19.0.0/16",
                    "Gateway": "172.19.0.1"
                }
            ]
        },
        "Internal": false,
        "Containers": {
            "213c7e9d2763356065215fb6398c6f396f27bf5a690c1b9f5a5c0aa9f9015059": {
                "Name": "frontend",
                "IPv4Address": "172.19.0.2/16"
            },
            "ed26ae56b020af59687c61938bda193492c3e84b3bb4b4f93a1df423540b517a": {
                "Name": "proxy",
                "IPv4Address": "172.19.0.3/16"
            }
        }
    },
    {
        "Name": "frontend-net",
        "Id": "8f7903995738bc46f46deb54739ffebc2706a77d7def4b2ecaf472e68aa6525c",
        "Created": "2026-12-01T07:54:06.718944572Z",
        "Scope": "local",
        "Driver": "bridge",
        "EnableIPv4": true,
        "EnableIPv6": false,
        "IPAM": {
            "Driver": "default",
            "Options": {},
            "Config": [
                {
                    "Subnet": "172.20.0.0/16",
                    "Gateway": "172.20.0.1"
                }
            ]
        },
        "Internal": false,
        "Containers": {
            "213c7e9d2763356065215fb6398c6f396f27bf5a690c1b9f5a5c0aa9f9015059": {
                "Name": "frontend",
                "IPv4Address": "172.20.0.5/16"
            },
            "3c90408a14ace4d502796d191bf489c7e65fd10b01430de0b02c6b4739d12048": {
                "Name": "inventory",
                "IPv4Address": "172.20.0.3/16"
            },
            "be2507f929cc71cc4603356529c49580f28878fb4c3c38a71d8b5a61778dd678": {
                "Name": "orders",
                "IPv4Address": "172.20.0.4/16"
            },
            "ddbffb46dcb006cdfbb3b3fa455c8e1391990f0b5de5cb06372e0f559eb48de2": {
                "Name": "catalog",
                "IPv4Address": "172.20.0.2/16"
            }
        }
    },
    {
        "Name": "backend-net",
        "Id": "4ea4973847ca83a4ba0ef34cf3c9c050891d6f298fbe6b0c370c0fbd7bd849a9",
        "Created": "2026-12-01T07:54:07.967065428Z",
        "Scope": "local",
        "Driver": "bridge",
        "EnableIPv4": true,
        "EnableIPv6": false,
        "IPAM": {
            "Driver": "default",
            "Options": {},
            "Config": [
                {
                    "Subnet": "172.21.0.0/16",
                    "Gateway": "172.21.0.1"
                }
            ]
        },
        "Internal": true,
        "Containers": {
            "3c90408a14ace4d502796d191bf489c7e65fd10b01430de0b02c6b4739d12048": {
                "Name": "inventory",
                "IPv4Address": "172.21.0.4/16"
            },
            "be2507f929cc71cc4603356529c49580f28878fb4c3c38a71d8b5a61778dd678": {
                "Name": "orders",
                "IPv4Address": "172.21.0.5/16"
            },
            "cabca24bd3e592c37a1189c3d61d6ebb838cb03bb66f2d6e187834b9c7123440": {
                "Name": "postgres",
                "IPv4Address": "172.21.0.2/16"
            },
            "ddbffb46dcb006cdfbb3b3fa455c8e1391990f0b5de5cb06372e0f559eb48de2": {
                "Name": "catalog",
                "IPv4Address": "172.21.0.3/16"
            }
        }
    }
]
```

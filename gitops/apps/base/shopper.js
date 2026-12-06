// Synthetic shopper: steady, realistic traffic through the public gateway, all day.
// A canary is judged on real requests, so every environment needs some. This keeps every
// route busy (browse, stock, checkout, payment lookup) at a low, constant rate.
import http from "k6/http";
import { sleep } from "k6";

const BASE_URL = __ENV.BASE_URL || "http://muk-gateway.envoy-gateway-system.svc.cluster.local";
const SKUS = ["NW-1001", "NW-1002", "NW-1003", "NW-1004", "NW-1005", "NW-1006"];
const FOREVER = "87600h";

export const options = {
  discardResponseBodies: false,
  scenarios: {
    browse: {
      executor: "constant-arrival-rate",
      exec: "browse",
      rate: 6,
      timeUnit: "1s",
      duration: FOREVER,
      preAllocatedVUs: 4,
      maxVUs: 20,
    },
    checkout: {
      executor: "constant-arrival-rate",
      exec: "checkout",
      rate: 1,
      timeUnit: "4s",
      duration: FOREVER,
      preAllocatedVUs: 2,
      maxVUs: 10,
    },
  },
};

const pick = () => SKUS[Math.floor(Math.random() * SKUS.length)];

export function browse() {
  const sku = pick();
  http.get(`${BASE_URL}/api/products`, { tags: { route: "products" } });
  http.get(`${BASE_URL}/api/products/${sku}`, { tags: { route: "product" } });
  http.get(`${BASE_URL}/api/stock/${sku}`, { tags: { route: "stock" } });
}

export function checkout() {
  const body = JSON.stringify({ customer_id: "synthetic-shopper", items: [{ sku: pick(), quantity: 1 }] });
  const placed = http.post(`${BASE_URL}/api/orders`, body, {
    headers: { "Content-Type": "application/json" },
    tags: { route: "place-order" },
  });
  if (placed.status !== 202) return;
  const orderId = placed.json("order_id");
  sleep(2);
  http.get(`${BASE_URL}/api/orders/${orderId}`, { tags: { route: "order" } });
  http.get(`${BASE_URL}/api/payments/${orderId}`, { tags: { route: "payment" } });
}

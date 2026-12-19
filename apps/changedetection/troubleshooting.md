### Port 5000 is busy

Set CHANGEDETECTION_PORT=5001 in .env and run `docker compose up -d --wait`. Update the tunnel or proxy destination to port 5001. The container still listens on 5000.

### The preview misses a price

Compare the page source with the rendered page. If the price exists in HTML, clear the selector and narrow it again. If a script fetches the price later, use a public data endpoint or configure a browser fetcher.

### The dashboard does not refresh

Try the SSH tunnel. If updates work there, check WebSocket forwarding at the proxy. Otherwise inspect `docker compose logs --tail=80 changedetection` locally and redact URLs and credentials before sharing logs.

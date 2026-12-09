# scale-and-label

The price is made in exactly one place; the ledger total is the labels added up, not a second calculation.

Article: [one-place-a-price-is-made](https://makemind.dev/en/field/one-place-a-price-is-made)

## What is here

- `scale_server/` — Dart MCP server (`mcp_server` from pub.dev). It holds the data and the tools and serves the app's pages as `ui://` resources.
- `scale.mbd/` — the app as a folder of JSON: `manifest.json` and the pages under `ui/`. No build step.
- `captures/` — screenshots taken from AppPlayer by `verify.py`.
- `verify.py`, `verify.sh` — the check.

## Open it in AppPlayer

Add a server app with command `dart`, arguments `run <absolute path>/scale_server/bin/server.dart`. The server finds its own files from where it is, so no working folder is needed. The server serves its pages; the player draws them.

## Verify

```bash
bash verify.sh
```

Needs AppPlayer with the debug MCP on (see `tools/README.md`). The script builds what needs building, drives the player through the screens above, asserts the claim at the top of this file, and writes `captures/`.

# Sample data

| Path | What it is |
|------|------------|
| `artifacts/src/edge-agent-1.0.0/` | Initial release deployed by `site.yml` |
| `artifacts/src/edge-agent-1.1.0/` | Normal update for `rolling_update.yml` |
| `artifacts/src/edge-agent-1.2.0/` | **Intentionally broken** for `display` mode. Shows batch stop + automatic rollback |

The `artifacts` container packs each directory into `edge-agent-<version>.tar.gz`
plus a `.sha256` file at startup and serves them on `http://artifacts.lab.test:8000`.
No binary files are committed.

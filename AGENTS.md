# Repository guidance

- Read `docs/requirements.md` and `docs/architecture.md` before changing article delivery, Flutter embedding, or drawing code.
- Keep exploratory builds under `experiments/`. Record the build flags, browser, device, cache state, and serving conditions with benchmark results.
- Compare equivalent content and demo interactions. Report article visibility and demo readiness separately and label measurements that use a proxy for paint or input readiness.
- Use the project-local `cf` via `mise exec -- ./node_modules/.bin/cf`. Check current Cloudflare documentation and the CLI help. Use a dry run for deployment verification and obtain user authorization before publishing or changing Cloudflare resources.

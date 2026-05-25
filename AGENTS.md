# Instructions for all agents

<!-- brick-agent-instructions:v1 -->

## Brick Memory

- Read `.agents/brick/AGENT_USAGE.md` for Brick command workflows and example memory payloads.
- Run `./brick setup` if Brick tooling, generated directories, or Git configuration appear incomplete.
- Before relying on Brick retrieval, check whether `.agents/brick/config.local.json` has `embedding.url` and `embedding.model`, or whether `BRICK_EMBEDDING_URL` and `BRICK_EMBEDDING_MODEL` are set. If both sources are missing, report that Brick search is keyword-only until semantic retrieval is configured and `./brick rebuild` is run.
- Search memory before relying on assumptions: `./brick memory search "<query>"`.
- Add or update memory only through Brick commands; do not hand-edit canonical memory files unless the user explicitly asks.
- Treat memory candidates that contain secrets or possible PII as blocked until Brick validates or the user confirms public content.
- Keep generated Brick state under `.agents/brick/index/` and `.agents/brick/conflicts/` out of Git.

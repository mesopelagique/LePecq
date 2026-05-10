# MCP Roadmap (step 3)

> **Status: not implemented yet.** This file describes the MCP server LePecq plans to expose once `ds.Doc` is populated by [DocsIndexer](Classes/DocsIndexer.md).

## Scope

LePecq's index covers 4D's official developer docs (`commands`, `API`, `Concepts`, `Menus`, …) across versions and languages.

## Server shape

- 4D will host the MCP server via a small handler class wired through 4D's HTTP server (or a long-running `serve` worker).
- Tools dispatch on `name` and validate `input` against a JSON-schema-like shape stored alongside the registration.
- Results are returned as JSON objects; long bodies use the `text` content type.

## Planned tools

### `search`

Hybrid search across `ds.Doc` — vector cosine on `vector` plus a fallback `Query` on `title`/`body`. Returns ranked top-N.

| Param | Type | Required | Description |
|-------|------|----------|-------------|
| `query` | string | yes | Free-text query. Embedded once and compared against indexed vectors. |
| `lang` | string | no (default `en`) | Filter by language. |
| `version` | string | no (default latest) | Filter by 4D version (`21-R3`, `20-R2`, …). |
| `kind` | string | no | Restrict to `command`, `API`, `Concepts`, … |
| `limit` | int | no (default 20) | Max results. |

Returns: `[{ uri, title, summary, kind, version, lang, score }]`
 

### `read_document`

Returns the full `body` of one indexed page.

| Param | Type | Required | Description |
|-------|------|----------|-------------|
| `uri` | string | yes | Stable per-page key as stored in `Doc.uri`. |
| `lang` | string | no (default `en`) | |
| `version` | string | no (default latest) | |

Returns: `{ uri, lang, version, kind, title, summary, body, sourceFile }`.
 

### `list_languages`

Enumerate which languages are indexed and how many docs per language.

Params: none.

Returns: `[{ lang, total, latestVersion, lastIndexed }]`.
 

### `list_versions`

Enumerate distinct values of `Doc.version` with counts. Useful for the LLM to ground "for version X" queries.

Params: none.

Returns: `[{ version, total }]`.

 
### `list_kinds`

Enumerate distinct `Doc.kind` values with counts (`commands`, `API`, `Concepts`, …).

Params: none.

Returns: `[{ kind, total }]`.

C 
### `search_commands`

Convenience wrapper: `search` restricted to `kind = "commands"`. Useful when the model is specifically looking for a 4D command.

| Param | Type | Required | Description |
|-------|------|----------|-------------|
| `query` | string | yes | |
| `lang` | string | no | |
| `version` | string | no | |
| `limit` | int | no (default 20) | |

Returns: same shape as `search`.
 
## Open questions for step 3

- Transport: stdio (matches Claude Code's default) or HTTP/SSE? 4D's web server is comfortable with HTTP; stdio would need a small Node/Bun shim.
- Auth: the MCP server will be local-only at first. No tokens.
- Caching: the embedding for incoming `query` strings can be cached by hash — most LLM clients will reissue the same query.
- "Latest version" resolution: detect at startup by `ds.Doc.all().orderBy("version desc").first().version`, or take it from a settings file.

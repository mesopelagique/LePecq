# LePecq

Downloads the `static-doc-<lang>.zip` bundles from https://github.com/4d/docs/releases/tag/latest, indexes each page into a 4D database with a vector embedding, and (soon) exposes the index to LLM tools via MCP.

Component namespace: `cs.lepecq.*`

## Roadmap

1. **Download + cache** — fetch the per-language bundles into a local cache with ETag/sha256 dedup. *(done — see [DocsDownloader](Documentation/Classes/DocsDownloader.md))*
2. **Index** — load extracted Docusaurus chunks into `ds.Doc`, embed with AIKit OpenAI, skip-on-unchanged via sha256. *(done — see [DocsIndexer](Documentation/Classes/DocsIndexer.md))*
3. **MCP server** — expose `search` / `read_document` / `list_*` tools. *(planned — see [MCPRoadmap](Documentation/MCPRoadmap.md))*

## Classes

- [DocsDownloader](Documentation/Classes/DocsDownloader.md) — `cs.lepecq.DocsDownloader.me`. Singleton; downloads `static-doc-<lang>.zip` for `en`, `es`, `fr`, `ja`, `pt` into a platform-specific cache. Supports custom output folder and skip-unzip.
- [DocsIndexer](Documentation/Classes/DocsIndexer.md) — `cs.lepecq.DocsIndexer.me`. Singleton; walks extracted webpack chunks, upserts `ds.Doc`, batch-embeds dirty rows.
- [DocPageParser](Documentation/Classes/DocPageParser.md) — `cs.lepecq.DocPageParser`. Stateless; extracts metadata + body text from a single Docusaurus JS chunk.
- [Embedder](Documentation/Classes/Embedder.md) — `cs.lepecq.Embedder`. AIKit OpenAI wrapper with retry/backoff.

## `Doc` table

The single table in this project. `(uri, lang, version, sectionIndex)` is the logical idempotency key — the same conceptual page (e.g. `commands/zip-read-archive`) is indexed once per 4D version that ships it.

| Field | Type | Indexed | Purpose |
|-------|------|---------|---------|
| `ID` | Long, autoseq, PK | yes | |
| `uri` | Alpha 255 | yes | stable per-page key, e.g. `commands/zip-read-archive` (no leading `/`, no version prefix) |
| `lang` | Alpha 4 | yes | `en`, `es`, `fr`, `ja`, `pt` |
| `version` | Alpha 16 | yes | `21-R3`, `20-R2`, `19`, … (from Docusaurus metadata) |
| `kind` | Alpha 32 | yes | first uri segment: `commands`, `API`, `Concepts`, `Menus`, … |
| `title` | Alpha 255 | – | page title |
| `summary` | Text | – | metadata `description` (short) |
| `body` | Text | – | JSX-extracted page text |
| `sourceFile` | Alpha 255 | – | path inside the extracted bundle (traceability) |
| `contentHash` | Alpha 64 | yes | sha256 of `(title \| LF \| summary \| LF \| body)` — used for skip-on-unchanged |
| `vector` | 4D.Vector | – | embedding |
| `vector_dirty` | Boolean | yes | matches the 4D-Embedding-Studio convention |
| `sectionIndex` | Long | yes | `0` = whole-page row; reserved for a future per-section split |

## Dependencies

- The **AIKit** 4D component (provides `cs.AIKit.OpenAI`) 
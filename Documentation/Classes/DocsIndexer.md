# DocsIndexer

Singleton orchestrator that turns extracted Docusaurus chunks into rows in `ds.Doc` with a vector embedding per page. Idempotent: a sha256 of the canonical content is stored on each row, so re-runs only re-parse + re-embed pages that actually changed.

Public access: `cs.lepecq.DocsIndexer.me`

## Pipeline

For each requested language:

1. Resolve `<cacheRoot>/<lang>/extracted/static-doc-<lang>/static-doc-<lang>/assets/js/` (auto-runs [DocsDownloader.download](DocsDownloader.md) if the folder is missing).
2. For each `*.js` file in `assets/js/`:
   - Hand it to [DocPageParser.parse](DocPageParser.md). Skip if `Null` (non-page chunk).
   - Compute `sha256(title \| LF \| summary \| LF \| body)`.
   - Look up `ds.Doc` by `(uri, lang, version, sectionIndex=0)`.
     - **No row** → insert; mark `vector_dirty = True`.
     - **Same `contentHash`, vector present, not dirty, not `force`** → skip.
     - **Otherwise** → update fields, set `contentHash`, set `vector_dirty = True`.

After all languages are upserted, run a single embedding pass across the database:

3. Server-side filter `ds.Doc.query("vector = null OR vector_dirty = true")`.
4. Chunk by `batchSize`, build text as `title \| LF \| summary \| LF \| body` truncated to `maxChars`, call [Embedder.embedBatch](Embedder.md).
5. Save each entity with the new vector and `vector_dirty = False`.

## API

### `index(options : Object) : Object`

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `langs` | Collection of Text | `["en"]` | Language codes to index. |
| `force` | Boolean | `False` | Bypass the contentHash dedup; re-upsert and re-embed every page. |
| `outputFolder` | `4D.Folder` | DocsDownloader cache | Override the cache root (passed through to DocsDownloader if a download is needed). |
| `model` | Text | `"text-embedding-3-small"` | Embedding model alias. |
| `client` | `cs.AIKit.OpenAI` | `cs.AIKit.OpenAI.new()` | Pre-built AIKit client. |
| `batchSize` | Integer | `50` | Number of pages per `embedBatch` call. |
| `maxChars` | Integer | `8000` | Per-row character cap before embedding (~2k tokens for `text-embedding-3-small`). |

### Returned `IndexResult`

| Field | Description |
|-------|-------------|
| `langs` | Echo of the requested languages. |
| `considered` | Total `*.js` files visited. |
| `parsed` | Files that yielded a doc payload. |
| `upserted` | Rows inserted or updated in `ds.Doc`. |
| `skipped` | Rows whose `contentHash` matched and already had a fresh vector. |
| `embedded` | Rows that received a fresh vector this run. |
| `errors` | Collection of `{ scope, … , message }` for upsert / embed / save failures. |

## Examples

```4d
// Default: english only, default model, batchSize 50
var $r : Object
$r:=cs:C1710.lepecq.DocsIndexer.me.index(Null:C1517)

// Multilingual, smaller batches
$r:=cs:C1710.lepecq.DocsIndexer.me.index(New object:C1471(\
    "langs"; ["en"; "fr"]; \
    "batchSize"; 20))

// Force a full re-embed (e.g. after switching model)
$r:=cs:C1710.lepecq.DocsIndexer.me.index(New object:C1471(\
    "langs"; ["en"]; \
    "force"; True:C214; \
    "model"; "text-embedding-3-large"))
```

## Idempotency notes

- The dedup key is `(uri, lang, version, sectionIndex)`. `sectionIndex` is `0` for whole-page rows; reserved for a future per-section split.
- `vector_dirty` is set whenever `contentHash` changes or `vector` is `Null`. The embedding pass clears it on successful save. If you want to force a single page to re-embed, set `vector_dirty = True` and save — next `index()` call will pick it up.
- Same `(uri, lang)` may exist under multiple `version` rows (different docs across 4D releases). They're independent embeddings.

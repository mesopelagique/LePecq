# DocPageParser

Stateless parser for the Docusaurus webpack chunks shipped inside `static-doc-<lang>.zip` (downloaded by [DocsDownloader](DocsDownloader.md)).

Public access: `cs.lepecq.DocPageParser.new()`

## Why a JS parser?

The 4D documentation site is a Docusaurus single-page app. After extraction, the only HTML file is a shell `index.html`; every doc page lives as a webpack chunk under `assets/js/<hash>.js`. Each chunk contains:

1. A `JSON.parse('{...}')` block with rich metadata: `id`, `title`, `description`, `source`, `slug`, `permalink`, `version`, `frontMatter`, `tags`, `sidebar`.
2. A render function whose body holds the page's text content as a tree of `(0,r.jsx)(n.tag, {children:"..."})` calls.

This parser pulls the JSON metadata via a hand-rolled JS-string scanner (handles `\'`, `\\`, `\n`, `\t` escapes) and extracts a flat body text by collecting every `children:"..."` literal plus any bare quoted string inside `children:[...]` arrays.

The body is **not** a faithful Markdown reconstruction — it's a plain-text approximation good enough for vector embedding and full-text matching.

## API

### `parse(file : 4D.File ; langRoot : 4D.Folder) : Object`

| Argument | Type | Description |
|----------|------|-------------|
| `file` | `4D.File` | A `*.js` chunk from `<extracted>/static-doc-<lang>/static-doc-<lang>/assets/js/`. |
| `langRoot` | `4D.Folder` | The `<extracted>/static-doc-<lang>/static-doc-<lang>` folder, used to compute `sourceFile` as a relative path. |

Returns the parsed payload, or `Null` when the file is not a doc page (no `JSON.parse('{...}')` block, missing `permalink`, JSON parse failure, etc.).

#### Returned payload

| Field | Type | Description |
|-------|------|-------------|
| `uri` | Text | Stable per-page key, e.g. `commands/dom-get-xml-document-ref`. Computed by stripping the leading `/` and the `<version>/` prefix from `permalink`. |
| `kind` | Text | First segment of `uri` (e.g. `commands`, `API`, `Concepts`, `Menus`). |
| `title` | Text | From metadata `title`. |
| `summary` | Text | From metadata `description` (typically the first ~50 chars of the source markdown). |
| `body` | Text | JSX-extracted text content. |
| `version` | Text | From metadata `version` (e.g. `21-R3`, `20-R2`, `19`). |
| `sourceFile` | Text | File path relative to `langRoot`. |
| `permalink` | Text | Original `permalink` from metadata. |
| `slug` | Text | Original `slug` from metadata. |

## Notes on duplication

The same page exists as multiple chunks — one per 4D version (`18`, `19`, `20`, `20-R2`, `21`, `21-R2`, `21-R3`, …). Use `(uri, lang, version)` as your idempotency key in `ds.Doc`; that's how [DocsIndexer](DocsIndexer.md) upserts.

## Example

```4d
var $parser : cs:C1710.lepecq.DocPageParser:=cs:C1710.lepecq.DocPageParser.new()

var $langRoot : 4D:C1709.Folder
$langRoot:=cs:C1710.lepecq.DocsDownloader.me.cacheRoot.folder("en").folder("extracted").folder("static-doc-en").folder("static-doc-en")

var $jsFile : 4D:C1709.File:=$langRoot.folder("assets").folder("js").file("200ef9cd.a898722d.js")

var $payload : Object:=$parser.parse($jsFile; $langRoot)
// -> { uri: "commands/dom-get-xml-document-ref"; kind: "commands";
//      title: "DOM Get XML document ref"; ...; version: "21-R3" }
```

## Limitations

- Non-page chunks (webpack runtime, `main.*.js`, vendor bundles) return `Null` — caller can iterate the whole `assets/js/` folder without filtering.
- Unicode escapes (`\uXXXX`) inside the JS string are passed through to `JSON Parse` unchanged, which handles them correctly.
- The body extractor concatenates with single-space separators. Markdown structure (lists, code blocks, tables) is lost — acceptable for vector search; not suitable for re-rendering.
- A future v2 may swap this approximation for fetching the raw `.md` source via `metadata.source` (`@site/versioned_docs/...`) from `https://raw.githubusercontent.com/4d/docs/main/`.

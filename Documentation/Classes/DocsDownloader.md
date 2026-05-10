# DocsDownloader

Singleton that downloads the [4D documentation static-site bundles](https://github.com/4d/docs/releases/tag/latest) into a local cache, with `ETag` + sha256 dedup so repeated calls don't re-fetch unchanged archives.

Public access: `cs.lepecq.DocsDownloader.me`

## Supported languages

`en`, `es`, `fr`, `ja`, `pt` — matching the asset names `static-doc-<lang>.zip` published on the GitHub release.

## Cache layout

By default, files land under a platform-specific user cache directory derived from `fk user preferences folder` (4D has no `fk system cache folder` constant):

| Platform | Default root |
|----------|--------------|
| macOS    | `~/Library/Caches/<prefName>/LePecq/4d-docs/` |
| Windows  | `%LOCALAPPDATA%\<prefName>\LePecq\4d-docs\` |
| Other    | `$HOME/.cache/<prefName>/LePecq/4d-docs/` |

Inside that root, each language gets its own folder:

```
<root>/<lang>/
    static-doc-<lang>.zip
    static-doc-<lang>.zip.etag       # last response ETag
    static-doc-<lang>.zip.sha256     # local sha256 of the zip
    extracted/                       # populated by ZIP Read archive
```

Pass `outputFolder` in the options object to override the root.

## API

### `download(options : Object) : Collection`

Downloads (or refreshes) the bundles for the requested languages and returns one result object per language.

#### `options`

| Field | Type | Default | Description |
|-------|------|---------|-------------|
| `langs` | Collection of Text | `["en"]` | Language codes to download. Unknown codes return a `failed` result with no HTTP call. |
| `outputFolder` | `4D.Folder` | system cache root | Root folder to populate. Auto-created if missing. |
| `skipUnzip` | Boolean | `False` | When `True`, the zip is fetched and cached but not extracted. `extractedFolder` in the result is `Null`. |

`options` itself is optional — passing `Null` is equivalent to `{}`.

#### Result objects

Each entry in the returned collection has the shape:

| Field | Type | Description |
|-------|------|-------------|
| `lang` | Text | The language code. |
| `status` | Text | One of `"downloaded"`, `"skipped"`, `"failed"`. |
| `zipFile` | `4D.File` | The cached zip file. `Null` only on failures before the path was resolved. |
| `extractedFolder` | `4D.Folder` \| `Null` | The extraction target. `Null` when `skipUnzip` is true. |
| `etag` | Text | ETag returned/kept for this asset. May be empty if the server didn't send one. |
| `sha256` | Text | Hex sha256 of the cached zip. |
| `error` | Text | Present only when `status = "failed"`. |

#### Status semantics

- `"downloaded"` — the server returned `200`, the bytes differ from the cached zip (or no cache existed), the zip was rewritten, sidecars updated, and (unless `skipUnzip`) `extracted/` was wiped and refilled.
- `"skipped"` — either the server replied `304 Not Modified` (we sent `If-None-Match: <prior etag>`) **or** it sent `200` but the new sha256 matches the prior one. The cached zip is reused. Extraction is re-run only if `extracted/` is missing or empty.
- `"failed"` — language unsupported, transport error, or non-2xx/304 status. `error` carries the reason.

## Examples

```4d
// English only — default
var $results : Collection
$results:=cs:C1710.lepecq.DocsDownloader.me.download(Null:C1517)

// Multiple languages
$results:=cs:C1710.lepecq.DocsDownloader.me.download({langs: ["en"; "fr"]})

// Custom output folder, skip extraction (e.g. a packaging job)
$results:=cs:C1710.lepecq.DocsDownloader.me.download({\
    langs: ["en"]; \
    outputFolder: Folder:C1567("/PACKAGE/Cache"); \
    skipUnzip: True})
```

## Notes

- `4D.HTTPRequest` follows up to 5 redirects automatically, so the GitHub `releases/download/latest/...` URL transparently resolves to the underlying CDN.
- ETag is sent as `If-None-Match`; if the redirect chain strips it, the sha256 fallback still prevents needless re-extraction.
- Sidecars are kept next to the zip even when `skipUnzip` is true, so a later call without `skipUnzip` can extract from the already-cached zip without re-downloading.
- All paths are resolved through `4D.File` / `4D.Folder` — no `COPY DOCUMENT` calls.

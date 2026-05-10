# Embedder

Thin wrapper around `cs.AIKit.OpenAI.embeddings.create` with retry/backoff on rate-limits.

Public access: `cs.lepecq.Embedder.new(options)`

## Prerequisites

- The **AIKit** 4D component installed and visible from this project.
- An OpenAI API key configured wherever the default `cs.AIKit.OpenAI.new()` reads it from. To use a pre-built client (e.g. with custom credentials), pass `client` in the options.

## Constructor

`cs.lepecq.Embedder.new($options : Object)`

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `client` | `cs.AIKit.OpenAI` | `cs.AIKit.OpenAI.new()` | Pre-built AIKit client. |
| `model` | Text | `"text-embedding-3-small"` | OpenAI embedding model alias. |
| `maxRetries` | Integer | `3` | Retry attempts on rate-limit errors. |
| `backoffMs` | Integer | `500` | Base backoff in ms; doubled per attempt. Honors server `Retry-After` when present. |

## API

### `embed(text : Text) : 4D.Vector`

Embeds a single text. Returns a `4D.Vector`. Throws (`throw {componentSignature: "lepecq", ...}`) on critical errors or after retries are exhausted.

### `embedBatch(texts : Collection) : Collection`

Embeds many texts in one API call. Returns a collection of `4D.Vector` in the **same order** as the input. An empty/`Null` input returns `[]`.

## Error shape

Thrown error objects look like:

```json
{
  "componentSignature": "lepecq",
  "isCriticalAPIError": true,
  "model": "text-embedding-3-small",
  "errorCode": "401",
  "message": "Incorrect API key provided",
  "errors": [...]
}
```

`isCriticalAPIError` is set on non-retryable failures (auth, bad request); absent on retry exhaustion.

## Example

```4d
var $emb : cs:C1710.lepecq.Embedder
$emb:=cs:C1710.lepecq.Embedder.new({model: "text-embedding-3-small"})

var $vec : 4D:C1709.Vector:=$emb.embed("DOM Get XML document ref")

var $vectors : Collection
$vectors:=$emb.embedBatch(["page 1 text"; "page 2 text"; "page 3 text"])
```

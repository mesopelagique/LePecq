# LePecq

Downloads the `static-doc-<lang>.zip` bundles from https://github.com/4d/docs/releases/tag/latest

Component namespace: `cs.lepecq.*`

## Classes

- [DocsDownloader](Documentation/Classes/DocsDownloader.md) — `cs.lepecq.DocsDownloader.me`. Singleton; downloads `static-doc-<lang>.zip` for `en`, `es`, `fr`, `ja`, `pt` into a platform-specific cache. Supports custom output folder and skip-unzip.

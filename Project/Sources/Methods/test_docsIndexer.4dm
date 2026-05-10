//%attributes = {}
// Smoke test for cs.lepecq.DocsIndexer.
//
// Prereq: AIKit component installed and an OpenAI API key configured for the
// default cs.AIKit.OpenAI client (or pass a pre-built client via {client: ...}).
//
// Run from the method editor (no parameters). Indexes English docs and prints
// the IndexResult.

var $indexer:=cs:C1710.DocsIndexer.me

// Small batchSize keeps API calls visible in logs while iterating.
var $options : Object:={langs: ["en"]; batchSize: 20; model: "embed"}
var $result:=$indexer.index($options)

LOG EVENT:C667(Into 4D diagnostic log:K38:8; \
"[DocsIndexer] "+JSON Stringify:C1217($result; *); \
Information message:K38:1)

ALERT:C41(JSON Stringify:C1217($result; *))

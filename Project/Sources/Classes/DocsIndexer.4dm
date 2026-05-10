// Singleton orchestrator: walks the extracted Docusaurus webpack chunks for each
// requested language, parses metadata + body via DocPageParser, upserts into ds.Doc,
// and embeds dirty rows in batches via Embedder. Idempotent — sha256 of
// (title|summary|body) is stored on the row so re-runs only embed pages that changed.

property _embedder : cs:C1710.Embedder

singleton Class constructor
	// no constructor state — embedder is built per index() call
	
	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// $options:
	//   .langs       : Collection of lang codes ; defaults to ["en"]
	//   .force       : Boolean ; bypass contentHash dedup, re-embed everything
	//   .outputFolder: 4D.Folder override for the cache root (passed through to DocsDownloader)
	//   .model       : Text embedding model alias (default "text-embedding-3-small")
	//   .client      : cs.AIKit.OpenAI override (otherwise default new())
	//   .batchSize   : Integer chunk size for embedBatch (default 50)
	//   .maxChars    : Integer per-row character cap before embedding (default 8000)
	//
	// Returns IndexResult: { langs ; considered ; parsed ; upserted ; skipped ; embedded ; errors }
Function index($options : Object) : Object
	
	$options:=$options || New object:C1471()
	
	var $langs : Collection
	If (($options.langs#Null:C1517) && ($options.langs.length>0))
		$langs:=$options.langs
	Else 
		$langs:=["en"]
	End if 
	
	var $force : Boolean:=Bool:C1537($options.force)
	var $batchSize : Integer:=($options.batchSize#Null:C1517) ? Num:C11($options.batchSize) : 50
	var $maxChars : Integer:=($options.maxChars#Null:C1517) ? Num:C11($options.maxChars) : 8000
	
	// Embedder lifecycle: rebuilt per call so callers can switch models/clients
	This:C1470._embedder:=cs:C1710.Embedder.new(New object:C1471(\
		"client"; $options.client; \
		"model"; $options.model))
	
	var $result : Object:=New object:C1471(\
		"langs"; $langs; \
		"considered"; 0; \
		"parsed"; 0; \
		"upserted"; 0; \
		"skipped"; 0; \
		"embedded"; 0; \
		"errors"; New collection:C1472())
	
	var $lang : Text
	For each ($lang; $langs)
		
		var $jsFolder : 4D:C1709.Folder:=This:C1470._resolveJsFolder($lang; $options.outputFolder)
		
		If ($jsFolder=Null:C1517) || (Not:C34($jsFolder.exists))
			// Try chaining the downloader once
			cs:C1710.DocsDownloader.me.download(New object:C1471(\
				"langs"; New collection:C1472($lang); \
				"outputFolder"; $options.outputFolder))
			$jsFolder:=This:C1470._resolveJsFolder($lang; $options.outputFolder)
		End if 
		
		If ($jsFolder=Null:C1517) || (Not:C34($jsFolder.exists))
			$result.errors.push(New object:C1471("scope"; "lang"; "lang"; $lang; "message"; "no extracted js folder"))
		Else 
			var $langStats : Object:=This:C1470._indexLanguage($lang; $jsFolder; $force)
			$result.considered+=$langStats.considered
			$result.parsed+=$langStats.parsed
			$result.upserted+=$langStats.upserted
			$result.skipped+=$langStats.skipped
			$result.errors.combine($langStats.errors)
		End if 
		
	End for each 
	
	var $embedStats : Object:=This:C1470._embedDirty($batchSize; $maxChars)
	$result.embedded:=$embedStats.embedded
	$result.errors.combine($embedStats.errors)
	
	return $result
	
	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
	// Resolve <root>/<lang>/extracted/static-doc-<lang>/static-doc-<lang>/assets/js
Function _resolveJsFolder($lang : Text; $outputFolder : 4D:C1709.Folder) : 4D:C1709.Folder
	
	var $root : 4D:C1709.Folder
	If ($outputFolder=Null:C1517)
		$root:=cs:C1710.DocsDownloader.me.cacheRoot
	Else 
		$root:=$outputFolder
	End if 
	
	var $inner : Text:="static-doc-"+$lang
	return $root.folder($lang).folder("extracted").folder($inner).folder($inner).folder("assets").folder("js")
	
	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
Function _langRoot($jsFolder : 4D:C1709.Folder) : 4D:C1709.Folder
	
	// jsFolder = .../assets/js -> walk up 3 to .../static-doc-<lang>/static-doc-<lang>
	return $jsFolder.parent.parent
	
	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
Function _indexLanguage($lang : Text; $jsFolder : 4D:C1709.Folder; $force : Boolean) : Object
	
	var $stats : Object:=New object:C1471(\
		"considered"; 0; \
		"parsed"; 0; \
		"upserted"; 0; \
		"skipped"; 0; \
		"errors"; New collection:C1472())
	
	var $parser : cs:C1710.DocPageParser:=cs:C1710.DocPageParser.new()
	var $langRoot : 4D:C1709.Folder:=This:C1470._langRoot($jsFolder)
	var $files : Collection:=$jsFolder.files()
	
	var $f : 4D:C1709.File
	For each ($f; $files)
		
		If ($f.extension=".js")
			
			$stats.considered+=1
			var $payload : Object:=$parser.parse($f; $langRoot)
			
			If ($payload#Null:C1517)
				
				$stats.parsed+=1
				This:C1470._upsertOne($lang; $payload; $force; $stats)
				
			End if 
		End if 
		
	End for each 
	
	return $stats
	
	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
Function _upsertOne($lang : Text; $payload : Object; $force : Boolean; $stats : Object)
	
	var $hashSrc : Text:=$payload.title+Char:C90(10)+$payload.summary+Char:C90(10)+$payload.body
	var $newHash : Text:=Generate digest:C1147($hashSrc; SHA256 digest:K66:4)
	
	var $existing : 4D:C1709.Entity
	$existing:=ds:C1482.Doc.query("uri = :1 AND lang = :2 AND version = :3 AND sectionIndex = 0"; \
		$payload.uri; $lang; $payload.version).first()
	
	var $entity : 4D:C1709.Entity
	var $isNew : Boolean
	
	If ($existing=Null:C1517)
		$entity:=ds:C1482.Doc.new()
		$entity.uri:=$payload.uri
		$entity.lang:=$lang
		$entity.version:=$payload.version
		$entity.sectionIndex:=0
		$isNew:=True:C214
	Else 
		If (Not:C34($force)) && ($existing.contentHash=$newHash) && ($existing.vector#Null:C1517) && (Not:C34(Bool:C1537($existing.vector_dirty)))
			$stats.skipped+=1
			return 
		End if 
		$entity:=$existing
		$isNew:=False:C215
	End if 
	
	$entity.kind:=$payload.kind
	$entity.title:=$payload.title
	$entity.summary:=$payload.summary
	$entity.body:=$payload.body
	$entity.sourceFile:=$payload.sourceFile
	If ($isNew) || ($entity.contentHash#$newHash) || ($entity.vector=Null:C1517)
		$entity.contentHash:=$newHash
		$entity.vector_dirty:=True:C214
	End if 
	
	var $status : Object:=$entity.save()
	If ($status.success)
		$stats.upserted+=1
	Else 
		$stats.errors.push(New object:C1471(\
			"scope"; "upsert"; \
			"uri"; $payload.uri; \
			"lang"; $lang; \
			"version"; $payload.version; \
			"message"; String:C10($status.statusText)))
	End if 
	
	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
Function _embedDirty($batchSize : Integer; $maxChars : Integer) : Object
	
	var $stats : Object:=New object:C1471("embedded"; 0; "errors"; New collection:C1472())
	
	var $sel : 4D:C1709.EntitySelection
	$sel:=ds:C1482.Doc.query("vector = null OR vector_dirty = true")
	var $total : Integer:=$sel.length
	
	If ($total=0)
		return $stats
	End if 
	
	var $i : Integer:=0
	While ($i<$total)
		
		var $end : Integer:=$i+$batchSize
		If ($end>$total)
			$end:=$total
		End if 
		var $chunk : 4D:C1709.EntitySelection:=$sel.slice($i; $end)
		
		var $texts : Collection:=New collection:C1472()
		var $entities : Collection:=New collection:C1472()
		var $e : 4D:C1709.Entity
		For each ($e; $chunk)
			var $txt : Text:=String:C10($e.title)+Char:C90(10)+String:C10($e.summary)+Char:C90(10)+String:C10($e.body)
			If (Length:C16($txt)>$maxChars)
				$txt:=Substring:C12($txt; 1; $maxChars)
			End if 
			$texts.push($txt)
			$entities.push($e)
		End for each 
		
		var $vectors : Collection
		var $batchOk : Boolean:=True:C214
		Try
			$vectors:=This:C1470._embedder.embedBatch($texts)
		Catch
			$batchOk:=False:C215
			var $err : Object:=Last errors:C1799[0]
			$stats.errors.push(New object:C1471(\
				"scope"; "embedBatch"; \
				"chunkStart"; $i; \
				"chunkSize"; $entities.length; \
				"message"; String:C10($err.message)))
		End try
		
		If ($batchOk) && (($vectors=Null:C1517) || ($vectors.length#$entities.length))
			$batchOk:=False:C215
			var $got : Integer:=($vectors=Null:C1517) ? 0 : $vectors.length
			$stats.errors.push(New object:C1471(\
				"scope"; "embedBatch"; \
				"message"; "vector count mismatch: got "+String:C10($got)+" expected "+String:C10($entities.length)))
		End if 
		
		If ($batchOk)
			var $j : Integer:=0
			For each ($e; $entities)
				$e.vector:=$vectors[$j]
				$e.vector_dirty:=False:C215
				var $status : Object:=$e.save()
				If ($status.success)
					$stats.embedded+=1
				Else 
					$stats.errors.push(New object:C1471(\
						"scope"; "save"; \
						"uri"; String:C10($e.uri); \
						"lang"; String:C10($e.lang); \
						"version"; String:C10($e.version); \
						"message"; String:C10($status.statusText)))
				End if 
				$j+=1
			End for each 
		End if 
		
		$i:=$end
		
	End while 
	
	return $stats
	
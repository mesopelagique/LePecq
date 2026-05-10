property supportedLangs : Collection
property releaseBase : Text
property cacheRoot : 4D:C1709.Folder

singleton Class constructor

	This:C1470.supportedLangs:=["en"; "es"; "fr"; "ja"; "pt"]
	This:C1470.releaseBase:="https://github.com/4d/docs/releases/download/latest"
	This:C1470.cacheRoot:=This:C1470._systemCacheFolder().folder("LePecq").folder("4d-docs")
	If (Not:C34(This:C1470.cacheRoot.exists))
		This:C1470.cacheRoot.create()
	End if

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Public entry point.
	//
	// $options is optional and may contain:
	//   .langs : Collection of lang codes; defaults to ["en"] when Null/empty.
	//   .outputFolder : 4D.Folder root for the cache; defaults to the system-cache root.
	//   .skipUnzip : Boolean; if true, the zip is downloaded but not extracted.
	//
	// Returns Collection of per-language result objects:
	//   {lang : Text; status : Text ("downloaded"|"skipped"|"failed");
	//    zipFile : 4D.File; extractedFolder : 4D.Folder|Null;
	//    etag : Text; sha256 : Text; error? : Text}
Function download($options : Object) : Collection

	If ($options=Null:C1517)
		$options:=New object:C1471()
	End if

	var $toFetch : Collection
	If (($options.langs=Null:C1517) || ($options.langs.length=0))
		$toFetch:=["en"]
	Else
		$toFetch:=$options.langs
	End if

	var $root : 4D:C1709.Folder
	If ($options.outputFolder=Null:C1517)
		$root:=This:C1470.cacheRoot
	Else
		$root:=$options.outputFolder
		If (Not:C34($root.exists))
			$root.create()
		End if
	End if

	var $skipUnzip : Boolean:=Bool:C1537($options.skipUnzip)

	var $results : Collection:=[]
	var $lang : Text
	For each ($lang; $toFetch)
		$results.push(This:C1470._downloadOne($lang; $root; $skipUnzip))
	End for each

	return $results

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _downloadOne($lang : Text; $root : 4D:C1709.Folder; $skipUnzip : Boolean) : Object

	var $result : Object
	$result:=New object:C1471(\
		"lang"; $lang; \
		"status"; ""; \
		"zipFile"; Null:C1517; \
		"extractedFolder"; Null:C1517; \
		"etag"; ""; \
		"sha256"; "")

	If (This:C1470.supportedLangs.indexOf($lang)<0)
		$result.status:="failed"
		$result.error:="unsupported language: "+$lang
		return $result
	End if

	var $langFolder : 4D:C1709.Folder:=$root.folder($lang)
	If (Not:C34($langFolder.exists))
		$langFolder.create()
	End if

	var $zipName : Text:="static-doc-"+$lang+".zip"
	var $zipFile : 4D:C1709.File:=$langFolder.file($zipName)
	var $extracted : 4D:C1709.Folder:=$langFolder.folder("extracted")

	$result.zipFile:=$zipFile
	If (Not:C34($skipUnzip))
		$result.extractedFolder:=$extracted
	End if

	var $priorEtag : Text:=This:C1470._readSidecar($langFolder; $lang; "etag")
	var $priorSha : Text:=This:C1470._readSidecar($langFolder; $lang; "sha256")

	var $headers : Object:=New object:C1471()
	If (($priorEtag#"") && ($zipFile.exists))
		$headers["If-None-Match"]:=$priorEtag
	End if

	var $reqOptions : Object:=New object:C1471(\
		"method"; "GET"; \
		"headers"; $headers; \
		"dataType"; "blob")

	var $url : Text:=This:C1470.releaseBase+"/"+$zipName
	var $request : 4D:C1709.HTTPRequest:=4D:C1709.HTTPRequest.new($url; $reqOptions)
	$request.wait()

	If (($request.errors#Null:C1517) && ($request.errors.length>0))
		$result.status:="failed"
		$result.error:=$request.errors[0].message
		return $result
	End if

	If ($request.response=Null:C1517)
		$result.status:="failed"
		$result.error:="no response"
		return $result
	End if

	var $status : Integer:=$request.response.status

	Case of

			// ________________________________________________________________________________
		: ($status=304)

			$result.status:="skipped"
			$result.etag:=$priorEtag
			$result.sha256:=$priorSha

			// Extract if missing or empty (unless caller asked to skip)
			If (Not:C34($skipUnzip))
				If (Not:C34($extracted.exists)) || (This:C1470._isEmpty($extracted))
					This:C1470._extract($langFolder; $lang)
				End if
			End if

			// ________________________________________________________________________________
		: (($status>=200) && ($status<300))

			var $body : Blob
			$body:=$request.response.body

			var $newSha : Text:=Generate digest:C1147($body; SHA256 digest:K66:4)
			var $etag : Text:=This:C1470._headerValue($request.response.headers; "etag")

			var $unchanged : Boolean
			$unchanged:=($newSha=$priorSha) && ($zipFile.exists)
			If (Not:C34($skipUnzip))
				$unchanged:=$unchanged && ($extracted.exists) && (Not:C34(This:C1470._isEmpty($extracted)))
			End if

			If ($unchanged)
				$result.status:="skipped"
				$result.etag:=$etag
				$result.sha256:=$newSha
				If ($etag#$priorEtag)
					This:C1470._writeSidecars($langFolder; $lang; $etag; $newSha)
				End if
			Else
				$zipFile.setContent($body)
				This:C1470._writeSidecars($langFolder; $lang; $etag; $newSha)
				If (Not:C34($skipUnzip))
					This:C1470._extract($langFolder; $lang)
				End if
				$result.status:="downloaded"
				$result.etag:=$etag
				$result.sha256:=$newSha
			End if

			// ________________________________________________________________________________
		Else

			$result.status:="failed"
			$result.error:="HTTP "+String:C10($status)+" "+String:C10($request.response.statusText)
	End case

	return $result

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Reads sidecar `<zipName>.<suffix>` next to the zip. Returns "" if absent.
Function _readSidecar($langFolder : 4D:C1709.Folder; $lang : Text; $suffix : Text) : Text

	var $f : 4D:C1709.File:=$langFolder.file("static-doc-"+$lang+".zip."+$suffix)
	If ($f.exists)
		return $f.getText()
	End if
	return ""

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _writeSidecars($langFolder : 4D:C1709.Folder; $lang : Text; $etag : Text; $sha256 : Text)

	$langFolder.file("static-doc-"+$lang+".zip.etag").setText($etag)
	$langFolder.file("static-doc-"+$lang+".zip.sha256").setText($sha256)

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Case-insensitive header lookup. Response headers should already be lowercase
	// per 4D 19 R8+, but we tolerate either by checking both.
Function _headerValue($headers : Object; $name : Text) : Text

	If ($headers=Null:C1517)
		return ""
	End if
	var $v : Variant
	$v:=$headers[$name]
	If ($v=Null:C1517)
		$v:=$headers[Lowercase:C14($name)]
	End if
	If ($v=Null:C1517)
		return ""
	End if
	If (Value type:C1509($v)=Is collection:K8:32)
		If ($v.length=0)
			return ""
		End if
		return String:C10($v[0])
	End if
	return String:C10($v)

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _isEmpty($folder : 4D:C1709.Folder) : Boolean

	If (Not:C34($folder.exists))
		return True:C214
	End if
	return ($folder.files().length=0) && ($folder.folders().length=0)

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Platform-aware system cache folder. 4D has no `fk system cache folder` constant,
	// so derive from `fk user preferences folder` and remap to the OS cache location.
Function _systemCacheFolder() : 4D:C1709.Folder

	var $pref : 4D:C1709.Folder
	$pref:=Folder:C1567(fk user preferences folder:K87:10)
	Case of
		: (Is Windows:C1573)
			return $pref.parent.parent.folder("Local").folder($pref.name)
		: (Is macOS:C1572)
			return $pref.parent.parent.folder("Caches").folder($pref.name)
		Else
			return Folder:C1567(fk home folder:K87:24).folder(".cache").folder($pref.name)
	End case

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Wipes <langFolder>/extracted/ and re-extracts the zip into it.
Function _extract($langFolder : 4D:C1709.Folder; $lang : Text)

	var $zipFile : 4D:C1709.File:=$langFolder.file("static-doc-"+$lang+".zip")
	If (Not:C34($zipFile.exists))
		return
	End if

	var $extracted : 4D:C1709.Folder:=$langFolder.folder("extracted")
	If ($extracted.exists)
		$extracted.delete(Delete with contents)
	End if
	$extracted.create()

	var $archive : 4D:C1709.ZipArchive:=ZIP Read archive:C1637($zipFile)
	$archive.root.copyTo($extracted)

// Stateless parser for the Docusaurus webpack chunks shipped inside `static-doc-<lang>.zip`.
//
// Each chunk is a JS file at `<extracted>/static-doc-<lang>/static-doc-<lang>/assets/js/<hash>.js`.
// Page chunks contain a `JSON.parse('{...}')` block (frontmatter + slug + permalink + version)
// and a render function whose body holds the page's text content embedded inside JSX
// `children:"..."` patterns. We extract both, derive a stable per-page uri/kind, and return
// a payload ready for `ds.Doc` upsert.
//
// Returns Null when the file is not a page (no metadata block) or parsing failed.

Class constructor
	// no state
	
	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// $file       : the .js chunk file inside <extracted>/.../assets/js/
	// $langRoot   : <extracted>/<lang> (used to compute sourceFile relative path)
	// Returns: { uri ; kind ; title ; summary ; body ; version ; sourceFile ; permalink ; slug }
	//          or Null
Function parse($file : 4D:C1709.File; $langRoot : 4D:C1709.Folder) : Object
	
	If (($file=Null:C1517) || (Not:C34($file.exists)))
		return Null:C1517
	End if 
	
	var $text : Text
	$text:=$file.getText("UTF-8")
	If (Length:C16($text)<32)
		return Null:C1517
	End if 
	
	var $meta : Object:=This:C1470._extractMetadata($text)
	If ($meta=Null:C1517)
		return Null:C1517
	End if 
	
	var $permalink : Text:=String:C10($meta.permalink)
	var $slug : Text:=String:C10($meta.slug)
	var $version : Text:=String:C10($meta.version)
	If (Length:C16($permalink)=0)
		return Null:C1517
	End if 
	
	// Normalize uri: strip leading "/", strip leading "<version>/" if present
	var $uri : Text:=$permalink
	If (Length:C16($uri)>0) && ($uri[[1]]="/")
		$uri:=Substring:C12($uri; 2)
	End if 
	If (Length:C16($version)>0)
		var $verPrefix : Text:=$version+"/"
		If (Position:C15($verPrefix; $uri)=1)
			$uri:=Substring:C12($uri; Length:C16($verPrefix)+1)
		End if 
	End if 
	
	// kind = first segment of normalized uri (e.g. "commands", "API", "Concepts", "Menus")
	var $kind : Text:=""
	var $slashAt : Integer:=Position:C15("/"; $uri)
	If ($slashAt>0)
		$kind:=Substring:C12($uri; 1; $slashAt-1)
	Else 
		$kind:=$uri
	End if 
	
	var $title : Text:=String:C10($meta.title)
	var $summary : Text:=String:C10($meta.description)
	var $body : Text:=This:C1470._extractBody($text)
	
	var $sourceFile : Text:=""
	If ($langRoot#Null:C1517)
		var $rootPath : Text:=$langRoot.path
		If (Position:C15($rootPath; $file.path)=1)
			$sourceFile:=Substring:C12($file.path; Length:C16($rootPath)+1)
		Else 
			$sourceFile:=$file.path
		End if 
	End if 
	
	return New object:C1471(\
		"uri"; $uri; \
		"kind"; $kind; \
		"title"; $title; \
		"summary"; $summary; \
		"body"; $body; \
		"version"; $version; \
		"sourceFile"; $sourceFile; \
		"permalink"; $permalink; \
		"slug"; $slug)
	
	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
	// Pull the metadata object embedded as `JSON.parse('{...}')`. The single-quoted JS string
	// uses `\'` to escape an inner apostrophe and `\\` for backslash; we unescape minimally
	// before handing off to JSON Parse.
Function _extractMetadata($text : Text) : Object
	
	var $marker : Text:="JSON.parse('"
	var $start : Integer:=Position:C15($marker; $text)
	If ($start=0)
		return Null:C1517
	End if 
	$start:=$start+Length:C16($marker)
	
	var $jsonStr : Text:=""
	var $i : Integer:=$start
	var $len : Integer:=Length:C16($text)
	var $ch : Text
	var $done : Boolean:=False:C215
	While (($i<=$len) && (Not:C34($done)))
		$ch:=$text[[$i]]
		If ($ch="\\")
			$i+=1
			If ($i>$len)
				$done:=True:C214
			Else 
				$ch:=$text[[$i]]
				Case of 
					: ($ch="'")
						$jsonStr:=$jsonStr+"'"
					: ($ch="\\")
						$jsonStr:=$jsonStr+"\\\\"  // keep as JSON-escape
					: ($ch="n")
						$jsonStr:=$jsonStr+"\\n"
					: ($ch="r")
						$jsonStr:=$jsonStr+"\\r"
					: ($ch="t")
						$jsonStr:=$jsonStr+"\\t"
					: ($ch="\"")
						$jsonStr:=$jsonStr+"\\\""
					Else 
						// pass through (e.g. \uXXXX, \/)
						$jsonStr:=$jsonStr+"\\"+$ch
				End case 
				$i+=1
			End if 
		Else 
			If ($ch="'")
				$done:=True:C214
				$i+=1
			Else 
				$jsonStr:=$jsonStr+$ch
				$i+=1
			End if 
		End if 
	End while 
	
	If (Length:C16($jsonStr)=0)
		return Null:C1517
	End if 
	
	var $meta : Variant
	$meta:=JSON Parse:C1218($jsonStr)
	If (Value type:C1509($meta)#Is object:K8:27)
		return Null:C1517
	End if 
	return $meta
	
	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
	// Approximate body extraction: collect every JSX text leaf, i.e. strings of the shape
	// `children:"..."` and bare quoted strings that appear as children within JSX arrays
	// (`,"text",`). Good enough for vector search; not a faithful Markdown reconstruction.
Function _extractBody($text : Text) : Text
	
	var $parts : Collection:=[]
	
	// Pass 1: every `children:"..."` literal
	var $marker : Text:="children:\""
	var $start : Integer:=1
	var $hit : Integer
	var $end : Integer
	var $chunk : Text
	$hit:=Position:C15($marker; $text; $start)
	While ($hit>0)
		$start:=$hit+Length:C16($marker)
		$end:=This:C1470._findUnescapedQuote($text; $start)
		If ($end>$start)
			$chunk:=Substring:C12($text; $start; $end-$start)
			If (Length:C16($chunk)>0)
				$parts.push(This:C1470._unescapeJS($chunk))
			End if 
			$start:=$end+1
		Else 
			$start+=1
		End if 
		$hit:=Position:C15($marker; $text; $start)
	End while 
	
	// Pass 2: bare children strings inside `children:[...]` arrays (e.g. `,"Hello ",(0,r.jsx)(...`).
	// Pattern: `,"..."` where the opening `,` is followed by a quoted string with no preceding
	// alpha char (which would mean it's a key). We reuse a regex.
	var $found : Boolean:=True:C214
	var $pos : Collection:=[]
	ARRAY INTEGER:C220($posA; 0)
	var $lens : Collection:=[]
	ARRAY INTEGER:C220($lensA; 0)
	var $reStart : Integer:=1
	$found:=Match regex:C1019(",\"([^\"\\\\]*(?:\\\\.[^\"\\\\]*)*)\""; $text; $reStart; $posA; $lensA)
	ARRAY TO COLLECTION:C1563($pos; $posA)
	ARRAY TO COLLECTION:C1563($lens; $lensA)
	While ($found)
		var $captured : Text:=Substring:C12($text; $pos[1]; $lens[1])
		If (Length:C16($captured)>=2)
			$parts.push(This:C1470._unescapeJS($captured))
		End if 
		$reStart:=$pos[0]+$lens[0]
		If ($reStart>Length:C16($text))
			$found:=False:C215
		Else 
			$pos:=[]
			$lens:=[]
			$found:=Match regex:C1019(",\"([^\"\\\\]*(?:\\\\.[^\"\\\\]*)*)\""; $text; $reStart; $posA; $lensA)
			ARRAY TO COLLECTION:C1563($pos; $posA)
			ARRAY TO COLLECTION:C1563($lens; $lensA)
		End if 
	End while 
	
	return $parts.join(" ")
	
	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
	// Position of the next unescaped `"` at or after $from; 0 if none.
Function _findUnescapedQuote($text : Text; $from : Integer) : Integer
	
	var $i : Integer:=$from
	var $len : Integer:=Length:C16($text)
	var $ch : Text
	While ($i<=$len)
		$ch:=$text[[$i]]
		If ($ch="\\")
			$i+=2
		Else 
			If ($ch="\"")
				return $i
			End if 
			$i+=1
		End if 
	End while 
	return 0
	
	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
	// Minimal JS string unescape covering the cases the docusaurus build emits.
Function _unescapeJS($s : Text) : Text
	
	var $out : Text:=$s
	$out:=Replace string:C233($out; "\\\""; "\"")
	$out:=Replace string:C233($out; "\\'"; "'")
	$out:=Replace string:C233($out; "\\n"; Char:C90(10))
	$out:=Replace string:C233($out; "\\r"; Char:C90(13))
	$out:=Replace string:C233($out; "\\t"; Char:C90(9))
	$out:=Replace string:C233($out; "\\/"; "/")
	$out:=Replace string:C233($out; "\\\\"; "\\")
	return $out
	
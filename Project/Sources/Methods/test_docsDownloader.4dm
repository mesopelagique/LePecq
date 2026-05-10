//%attributes = {}
// Smoke test for cs.DocsDownloader.
// Run from the method editor (no parameters) -> downloads/refreshes the
// english static-doc bundle and prints the per-language result collection.
//
// To test other languages, edit the line below, e.g. ["en"; "fr"].

var $results:=cs:C1710.DocsDownloader.me.download({langs: ["en"; "fr"]})
// Other shapes:
//   .download(Null)                                // default: en only, extract on
//   .download({})                                  // same as above
//   .download({langs: ["en"]; skipUnzip: True})    // download zip, leave it packed
//   .download({langs: ["en"]; outputFolder: Folder("/PACKAGE/MyCache")})

var $printable : Collection:=[]
var $line : Object
For each ($line; $results)
	var $copy : Object:=OB Copy:C1225($line)
	If ($copy.zipFile#Null:C1517)
		$copy.zipFile:=$copy.zipFile.path
	End if
	If ($copy.extractedFolder#Null:C1517)
		$copy.extractedFolder:=$copy.extractedFolder.path
	End if
	$printable.push($copy)
	LOG EVENT:C667(Into 4D diagnostic log:K38:8; \
		"[DocsDownloader] "+JSON Stringify:C1217($copy); \
		Information message:K38:1)
End for each

ALERT:C41(JSON Stringify:C1217($printable; *))

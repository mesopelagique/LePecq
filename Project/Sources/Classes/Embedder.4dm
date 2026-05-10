// Thin wrapper around cs.AIKit.OpenAI embeddings with retry/backoff on rate-limits.
// Modeled on 4D-Embedding-Studio/Project/Sources/Classes/Processor.4dm but trimmed:
// model is a property (not per-call), and we don't depend on _Logger.

property client : cs:C1710.AIKit.OpenAI
property model : Text
property maxRetries : Integer
property backoffMs : Integer

Class constructor($options : Object)

	$options:=$options || New object:C1471()

	This:C1470.client:=$options.client || cs:C1710.AIKit.OpenAI.new()
	This:C1470.model:=Length:C16(String:C10($options.model))>0 ? String:C10($options.model) : "text-embedding-3-small"
	This:C1470.maxRetries:=($options.maxRetries#Null:C1517) ? Num:C11($options.maxRetries) : 3
	This:C1470.backoffMs:=($options.backoffMs#Null:C1517) ? Num:C11($options.backoffMs) : 500

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Single text -> 4D.Vector. Throws on fatal/exhausted errors.
Function embed($text : Text) : 4D:C1709.Vector

	return This:C1470._createWithRetry($text).vector

	// === === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Many texts -> Collection of 4D.Vector (same order as inputs). Empty input returns [].
Function embedBatch($texts : Collection) : Collection

	If (($texts=Null:C1517) || ($texts.length=0))
		return []
	End if
	return This:C1470._createWithRetry($texts).vectors

	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
Function _shouldRetry($result : Object) : Boolean

	If (($result.errors=Null:C1517) || ($result.errors.length=0))
		return False:C215
	End if
	return $result.errors.reduce(Formula:C1597($1.accumulate:=$1.accumulate || Bool:C1537($1.value.isRateLimitError)); False:C215)

	// *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
Function _createWithRetry($input : Variant) : Object

	var $attempt : Integer:=0
	var $result : Object

	While ($attempt<=This:C1470.maxRetries)

		$result:=This:C1470.client.embeddings.create($input; This:C1470.model)

		If ($result.success)
			return $result
		End if

		If (Not:C34(This:C1470._shouldRetry($result)))
			var $fatalCode : Text:=""
			var $fatalMsg : Text:=""
			If (($result.errors#Null:C1517) && ($result.errors.length>0))
				$fatalCode:=String:C10($result.errors[0].status)
				$fatalMsg:=String:C10($result.errors[0].message)
			End if
			throw:C1805({componentSignature: "lepecq"; \
				isCriticalAPIError: True:C214; \
				model: This:C1470.model; \
				errorCode: $fatalCode; \
				message: $fatalMsg; \
				errors: $result.errors})
		End if

		// Retryable — honor Retry-After hint, else exponential backoff
		var $retryAfterSec : Integer:=Num:C11($result._retryAfterValue)
		var $delayMs : Integer
		If ($retryAfterSec>0)
			$delayMs:=$retryAfterSec*1000
		Else
			$delayMs:=This:C1470.backoffMs*(2^$attempt)
		End if

		LOG EVENT:C667(Into 4D diagnostic log:K38:8; \
			"[Embedder] rate-limit retry "+String:C10($attempt+1)+"/"+String:C10(This:C1470.maxRetries)+\
			" model="+This:C1470.model+" delay="+String:C10($delayMs)+"ms"; \
			Warning message:K38:2)

		DELAY PROCESS:C323(Current process:C322; $delayMs*60/1000)  // ticks ≈ ms*60/1000
		$attempt+=1

	End while

	var $retryCode : Text:=""
	If (($result#Null:C1517) && ($result.errors#Null:C1517) && ($result.errors.length>0))
		$retryCode:=String:C10($result.errors[0].status)
	End if
	throw:C1805({componentSignature: "lepecq"; \
		errorCode: $retryCode; \
		message: "Embedding API unreachable after "+String:C10(This:C1470.maxRetries)+" retries"; \
		errors: $result.errors})
	return $result

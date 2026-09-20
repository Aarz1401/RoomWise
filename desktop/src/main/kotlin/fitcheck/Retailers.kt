package fitcheck

import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import java.net.URI
import java.net.http.*
import java.time.Duration
import java.time.Instant
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

enum class Retailer(val label:String,val domain:String) {
    AMAZON("Amazon UAE","amazon.ae"), NOON("Noon UAE","noon.com"), TEMU("Temu","temu.com");
    fun accepts(url:String):Boolean = runCatching {
        val u=URI(url);val host=u.host?.lowercase().orEmpty()
        u.scheme=="https" && u.userInfo==null && (host==domain || host.endsWith(".$domain")) &&
            when(this) {
                AMAZON -> Regex("/(?:dp|gp/product)/[A-Z0-9]{10}(?:[/?]|$)",RegexOption.IGNORE_CASE).containsMatchIn(u.path+"/")
                NOON -> u.path.contains("/uae-en/") && (u.path.contains("/p/") || u.path.contains("/p"))
                TEMU -> Regex("(?:-g-\\d+|/goods\\.html)").containsMatchIn(u.path)
            }
    }.getOrDefault(false)
}
data class Listing(val id:String,val retailer:Retailer,val title:String,val url:String,val snippet:String,val imageUrl:String?=null)
interface RetailerProvider {
    suspend fun search(store:Retailer,request:Preferences):List<Listing>
    suspend fun extract(listing:Listing):String
}
class TavilyProvider(private val key:String):RetailerProvider {
    private val http=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).followRedirects(HttpClient.Redirect.NEVER).build()
    private suspend fun post(endpoint:String,body:JsonObject):JsonObject = withTimeout(30_000) {
        require(key.isNotBlank()) {"Tavily key required"}
        val request=HttpRequest.newBuilder(URI("https://api.tavily.com/$endpoint"))
            .timeout(Duration.ofSeconds(25)).header("Content-Type","application/json")
            .header("Authorization","Bearer $key").POST(HttpRequest.BodyPublishers.ofString(body.toString())).build()
        val response=suspendCancellableCoroutine<HttpResponse<java.io.InputStream>> { c ->
            val future=http.sendAsync(request,HttpResponse.BodyHandlers.ofInputStream())
            c.invokeOnCancellation {future.cancel(true)}
            future.whenComplete {r,e -> if(e!=null) {if(c.isActive)c.resumeWithException(IllegalStateException("Retrieval failed"))} else if(c.isActive) c.resume(r) else r.body().close() }
        }
        response.body().use { input ->
            check(response.statusCode() in 200..299) {"Retrieval HTTP ${response.statusCode()}"}
            val bytes=runInterruptible(Dispatchers.IO) {input.readNBytes(2_000_001)}
            check(bytes.size<=2_000_000) {"Response too large"}
            Json.parseToJsonElement(bytes.decodeToString()).jsonObject
        }
    }
    override suspend fun search(store:Retailer,request:Preferences):List<Listing> {
        val query=listOfNotNull(request.colour,request.category,request.requiredFeatures.joinToString(" "),request.budget?.let {"under ${request.currency} $it"},"UAE assembled dimensions").joinToString(" ").take(500)
        val response=post("search",buildJsonObject {
            put("query",query);put("max_results",4);put("search_depth","basic");put("topic","general")
            put("country","united arab emirates");put("include_answer",false);put("include_raw_content",false);put("include_images",true)
            putJsonArray("include_domains") {add(store.domain)}
        })
        return response["results"]?.jsonArray.orEmpty().mapNotNull { value ->
            val o=value.jsonObject;val url=o.string("url")?:return@mapNotNull null
            if(!store.accepts(url)) return@mapNotNull null
            val title=o.string("title")?:return@mapNotNull null
            if(!Regex("chair|كرسي",RegexOption.IGNORE_CASE).containsMatchIn(title+" "+o.string("content"))) return@mapNotNull null
            val image=(o["images"] as? JsonArray)?.firstOrNull()?.let { if(it is JsonPrimitive) it.contentOrNull else (it as? JsonObject)?.string("url") }?.takeIf {it.startsWith("https://")}
            Listing("${store.name}-${url.hashCode()}",store,title.take(300),url,o.string("content").orEmpty().take(6000),image)
        }.distinctBy {it.url}.take(2)
    }
    override suspend fun extract(listing:Listing):String {
        require(listing.retailer.accepts(listing.url))
        val response=post("extract",buildJsonObject {putJsonArray("urls") {add(listing.url)};put("extract_depth","basic");put("format","text")})
        return response["results"]?.jsonArray?.firstOrNull()?.jsonObject?.string("raw_content")?.take(25000)
            ?.takeIf {it.isNotBlank()} ?: error("No extracted page")
    }
}
private fun JsonObject.string(key:String)=(get(key) as? JsonPrimitive)?.contentOrNull

/** Conservative extraction: ambiguous facts are withheld, never invented by an LLM. */
fun extractProduct(listing:Listing,text:String,request:Preferences):Product {
    val issues=mutableListOf<String>()
    val lines=text.lines().map {it.trim()}.filter {it.isNotBlank()}
    val priceMatches=Regex("\\bAED\\s*([0-9][0-9,]*(?:\\.[0-9]{1,2})?)\\b",RegexOption.IGNORE_CASE).findAll(text).toList()
    val prices=priceMatches.mapNotNull {it.groupValues[1].replace(",","").toDoubleOrNull()}.filter {it.isFinite() && it>=0}.distinct()
    val price=prices.singleOrNull()
    if(prices.size>1) issues.add("Conflicting AED prices; selected offer price unknown")
    if(price==null && prices.isEmpty()) issues.add("No explicit AED price extracted")
    val sizeLines=lines.filter {Regex("assembled|product dimensions|overall dimensions",RegexOption.IGNORE_CASE).containsMatchIn(it) &&
        !Regex("packag|carton|shipping|box dimensions",RegexOption.IGNORE_CASE).containsMatchIn(it)}
    val sizes=sizeLines.mapNotNull { line -> parseLabelledSize(line)?.let {SizeEvidence(it,line)} }.distinctBy {it.size}
    val size=sizes.singleOrNull()
    if(sizes.size>1) issues.add("Conflicting assembled dimensions; verify selected variant")
    if(size==null) issues.add("Assembled dimensions missing or ambiguous; enter manually")
    fun explicit(label:String):String? = lines.mapNotNull {Regex("^${Regex.escape(label)}\\s*[:：]\\s*(.{1,160})$",RegexOption.IGNORE_CASE).matchEntire(it)?.groupValues?.get(1)}.distinct().singleOrNull()
    val variant=explicit("Model")?:explicit("Model number")
    // Conservative feature evidence from explicit facts only. Review/marketing comfort claims are not verified.
    val requested=(request.requiredFeatures+request.preferredFeatures+listOfNotNull(request.colour)).distinct()
    val features=requested.map { feature ->
        val evidence=when(feature.lowercase()) {
            "armrests" -> lines.filter {Regex("^(?:armrests?|armrest type)\\s*:",RegexOption.IGNORE_CASE).containsMatchIn(it)}.distinct().singleOrNull()
            "black","white","grey","blue","red" -> lines.filter {Regex("^(?:color|colour)\\s*:",RegexOption.IGNORE_CASE).containsMatchIn(it)}.distinct().singleOrNull()
            else -> null
        }
        val state=if(evidence==null) EvidenceStatus.UNKNOWN else when {
            feature=="armrests" && Regex("\\b(no|none|without)\\b",RegexOption.IGNORE_CASE).containsMatchIn(evidence) -> EvidenceStatus.UNSUPPORTED
            feature=="armrests" && Regex("\\b(yes|fixed|adjustable|padded|flip.up)\\b",RegexOption.IGNORE_CASE).containsMatchIn(evidence) -> EvidenceStatus.SUPPORTED
            feature!="armrests" && evidence.substringAfter(":").trim().equals(feature,true) -> EvidenceStatus.SUPPORTED
            else -> EvidenceStatus.UNKNOWN
        }
        Feature(feature,state,evidence.orEmpty())
    }
    issues.add("Verify selected variant and current offer on retailer page. Listings are compared as alternatives, not identical products.")
    return Product(listing.id,listing.retailer.label,listing.title,listing.url,listing.imageUrl,price,if(price!=null) "AED" else null,
        Instant.now().toString(),variant,explicit("Sold by"),size,features,explicit("Delivery cost"),explicit("Availability"),issues,
        (priceMatches.map {it.value}+sizeLines+features.map {it.source}+listOf(text.take(3500))).filter {it.isNotBlank()}.distinct().joinToString("\n").take(7000))
}
fun parseLabelledSize(text:String):Dimensions? {
    if(Regex("packag|carton|shipping|box dimensions",RegexOption.IGNORE_CASE).containsMatchIn(text)) return null
    fun value(label:String):Double? {
        val all=Regex("\\b$label\\s*[:=]?\\s*(\\d+(?:\\.\\d+)?)\\s*(cm|mm|m|inches|inch|in)\\b",RegexOption.IGNORE_CASE).findAll(text).toList()
        if(all.size!=1) return null
        return runCatching {metres(all[0].groupValues[1].toDouble(),all[0].groupValues[2])}.getOrNull()
    }
    val w=value("width")?:return null;val d=value("depth")?:return null;val h=value("height")?:return null
    return Dimensions(w,d,h).takeIf {it.valid()}
}
/** Isolated store failures never discard successful store results. */
suspend fun retrieveStores(provider:RetailerProvider,request:Preferences,onStore:(String,StoreResult)->Unit) = supervisorScope {
    Retailer.entries.map { store -> async {
        val products=mutableListOf<Product>()
        try {
            withTimeout(70_000) {
                val listings=provider.search(store,request)
                for(listing in listings) {
                    try {products.add(extractProduct(listing,provider.extract(listing),request))}
                    catch(e:CancellationException) {throw e}
                    catch(_:Exception) { /* Continue other candidates; do not invent product facts. */ }
                    onStore(store.label,StoreResult(products.toList(),"Retrieving…"))
                }
            }
            onStore(store.label,StoreResult(products.toList(),if(products.isEmpty()) "No verified results" else "${products.size} retrieved listings"))
        } catch(_:TimeoutCancellationException) {onStore(store.label,StoreResult(products.toList(),"Retrieval timed out"))}
        catch(e:CancellationException) {throw e}
        catch(_:Exception) {onStore(store.label,StoreResult(products.toList(),"Retrieval error"))}
    } }.awaitAll()
}

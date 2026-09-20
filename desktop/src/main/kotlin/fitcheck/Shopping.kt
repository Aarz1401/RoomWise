package fitcheck

import androidx.compose.runtime.*
import androidx.compose.material3.*
import androidx.compose.foundation.layout.*
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.input.PasswordVisualTransformation
import kotlinx.coroutines.*
import java.io.File

private fun loadLaptopLocalCredentials(): Map<String, String> {
    val candidates = listOfNotNull(
        System.getProperty("roomwise.config")?.takeIf { it.isNotBlank() }?.let(::File),
        System.getenv("ROOMWISE_CONFIG_PATH")?.takeIf { it.isNotBlank() }?.let(::File),
        File(System.getProperty("user.dir"), "config.local.properties"),
        System.getProperty("user.home")?.let { File(it, "RoomWise/config.local.properties") }
    ).distinctBy { it.absolutePath }
    val file = candidates.firstOrNull { it.isFile } ?: return emptyMap()
    return runCatching {
        file.useLines { lines ->
            lines.map(String::trim)
                .filter { it.isNotEmpty() && !it.startsWith("#") && '=' in it }
                .mapNotNull { line ->
                    val (rawKey, rawValue) = line.split('=', limit = 2)
                    val key = rawKey.trim()
                    val value = rawValue.trim().removeSurrounding("\"").removeSurrounding("'").trim()
                    if (key in setOf("OPENAI_API_KEY", "TAVILY_API_KEY") && value.isNotEmpty()) key to value else null
                }
                .toMap()
        }
    }.getOrDefault(emptyMap())
}

class RuntimeConfig {
    private val localCredentials = loadLaptopLocalCredentials()
    private val initialLlmKey = System.getenv("FITCHECK_LLM_KEY")?.trim()?.takeIf { it.isNotEmpty() }
        ?: localCredentials["OPENAI_API_KEY"].orEmpty()
    var provider by mutableStateOf(
        System.getenv("FITCHECK_PROVIDER")?.trim()?.takeIf { it.isNotEmpty() }
            ?: if (initialLlmKey.isNotEmpty()) "openai" else "fixture"
    )
    var model by mutableStateOf(
        System.getenv("FITCHECK_MODEL")?.trim()?.takeIf { it.isNotEmpty() }
            ?: if (provider == "openai") "gpt-4o" else ""
    )
    var llmKey by mutableStateOf(initialLlmKey)
    var tavilyKey by mutableStateOf(
        System.getenv("FITCHECK_TAVILY_KEY")?.trim()?.takeIf { it.isNotEmpty() }
            ?: localCredentials["TAVILY_API_KEY"].orEmpty()
    )
}
@Composable fun ConnectionDialog(c:RuntimeConfig,dismiss:()->Unit) {
    AlertDialog(onDismissRequest=dismiss,title={Text("Desktop connections")},text={Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {
        Text("Keys are for shopping features only. Environment values take precedence; otherwise this demo loads the repository's tracked config.local.properties file. Keys are not bundled into Release iOS builds.")
        OutlinedTextField(c.provider,{c.provider=it.trim()},label={Text("LLM provider: fixture / openai / anthropic")})
        OutlinedTextField(c.model,{c.model=it.trim()},label={Text("Provider model ID (e.g. gpt-4o or claude-3-5-sonnet-20241022)")})
        OutlinedTextField(c.llmKey,{c.llmKey=it},label={Text("Application LLM key")},visualTransformation=PasswordVisualTransformation())
        OutlinedTextField(c.tavilyKey,{c.tavilyKey=it},label={Text("Tavily search key")},visualTransformation=PasswordVisualTransformation())
        Text("Saved mode never calls providers. Live search needs Tavily; natural-language AI uses the selected provider. Clear keys after your demo.")
    }},confirmButton={Button(onClick=dismiss) {Text("Done")}},dismissButton={TextButton(onClick={c.llmKey="";c.tavilyKey=""}) {Text("Clear keys")}})
}
data class StoreResult(val products:List<Product>,val status:String)
class ShoppingSession(val room:Room,val saved:Boolean,val config:RuntimeConfig,val log:(String)->Unit,
    val onStore:(String,StoreResult)->Unit,val onPreview:(String,Pose)->Unit) {
    suspend fun run(prompt:String):Preferences {
        require(Regex("chair|كرسي",RegexOption.IGNORE_CASE).containsMatchIn(prompt)) {"Describe a chair request"}
        if(!saved) {
            require(config.tavilyKey.isNotBlank()) {"Configure Tavily"}
            val tools=ShoppingTools(room,TavilyProvider(config.tavilyKey),log,onStore,onPreview)
            if(config.provider=="anthropic") {
                require(config.llmKey.isNotBlank() && config.model.isNotBlank())
                log("Started Koog shopping agent (Anthropic)")
                try {AnthropicShoppingAgent(config.llmKey,config.model).run(prompt,tools)}
                catch(_:TimeoutCancellationException) {log("Agent time limit reached; completing bounded retailer retrieval")}
                catch(e:CancellationException) {throw e}
                catch(_:Exception) {log("Agent connection failed; preserving completed results")}
            } else if(config.provider=="openai") {
                require(config.llmKey.isNotBlank() && config.model.isNotBlank())
                log("Started Koog shopping agent (OpenAI)")
                try {OpenAIShoppingAgent(config.llmKey,config.model).run(prompt,tools)}
                catch(_:TimeoutCancellationException) {log("Agent time limit reached; completing bounded retailer retrieval")}
                catch(e:CancellationException) {throw e}
                catch(_:Exception) {log("Agent connection failed; preserving completed results")}
            }
            if(tools.preferences==null) {
                val fallback=parseFixtureRequest(prompt)
                tools.set_preferences(kotlinx.serialization.json.Json.encodeToString(Preferences.serializer(),fallback))
                log("Used limited local request parser; verify displayed preferences")
            }
            tools.read_room_summary()
            tools.finishRetrieval()
            return tools.preferences!!
        }
        val request=parseFixtureRequest(prompt)
        log("Parsed demo request using fixture parser (no LLM)")
        for(store in listOf("Amazon UAE","Noon UAE","Temu")) {
            delay(100)
            val p=demoProducts().filter {it.retailer==store}
            onStore(store,StoreResult(p,"Saved fixture"));log("Loaded $store fixture")
            p.filter {it.previewSize()==null}.forEach {log("Dimensions missing: ${it.title}")}
        }
        return request
    }
}

package fitcheck

import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import java.awt.FileDialog
import java.awt.Frame
import java.awt.Desktop
import java.net.URI
import java.io.File
import kotlin.math.*

// RoomWise Design System Tokens
private val WarmBg = Color(0xFFF9FAF6)
private val SurfaceWhite = Color(0xFFFFFFFF)
private val SageSurface = Color(0xFFEFF4EE)
private val SageBorder = Color(0xFFD6E2D8)
private val Forest = Color(0xFF1B3B2B)
private val ForestDark = Color(0xFF12261C)
private val ForestLight = Color(0xFF2B5C43)
private val TextPrimary = Color(0xFF14241B)
private val TextMuted = Color(0xFF5A6F62)
private val AmberWarning = Color(0xFFC06D20)
private val AmberBg = Color(0xFFFDF6EE)
private val OpeningGold = Color(0xFFD49A3D)
private val ObjectGrey = Color(0xFFBAC7C3)
private val ObjectGreyBorder = Color(0xFFA1B3AE)

fun fmt(d: Double) = "%.2f".format(d)

fun requirementFailures(p: Product, r: Preferences): Int =
    (r.requiredFeatures + listOfNotNull(r.colour)).count { name ->
        p.features.none { it.name.equals(name, true) && it.status == EvidenceStatus.SUPPORTED }
    } + (if (r.maxWidth != null && (p.previewSize()?.width ?: Double.MAX_VALUE) > r.maxWidth!!) 1 else 0) +
        (if (r.maxDepth != null && (p.previewSize()?.depth ?: Double.MAX_VALUE) > r.maxDepth!!) 1 else 0)

@Composable
fun FitCheck() = RoomWiseApp()

@Composable
fun RoomWiseApp() {
    var room by remember { mutableStateOf<Room?>(null) }
    var products by remember { mutableStateOf(emptyList<Product>()) }
    var selectedId by remember { mutableStateOf<String?>(null) }
    var pose by remember { mutableStateOf(Pose(2.5, 2.0)) }
    var prompt by remember { mutableStateOf("Find a black office chair with armrests under AED 400.") }
    var request by remember { mutableStateOf(Preferences()) }
    var status by remember { mutableStateOf("Scan your room on iPhone, or explore the sample room.") }
    var saved by remember { mutableStateOf(true) }
    var stores by remember { mutableStateOf(emptyMap<String, String>()) }
    val activity = remember { mutableStateListOf<String>() }
    var showActivity by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    var job by remember { mutableStateOf<Job?>(null) }
    var manualFor by remember { mutableStateOf<Product?>(null) }
    var settings by remember { mutableStateOf(false) }
    val config = remember { RuntimeConfig() }
    val selected = products.find { it.id == selectedId }
    val dimensions = selected?.previewSize()

    fun log(s: String) {
        activity.add(s)
        if (activity.size > 40) activity.removeAt(0)
    }

    fun reset() {
        val points = room?.let { it.boundary.ifEmpty { it.walls.flatMap(::wallEnds) } }.orEmpty()
        pose = if (points.isEmpty()) Pose() else Pose(points.map { it.x }.average(), points.map { it.z }.average())
    }

    fun importRoomFile() {
        FileDialog(null as Frame?, "Import RoomWise room scan", FileDialog.LOAD).apply {
            file = "*.json"
            isVisible = true
            if (file != null) try {
                val f = File(directory, file)
                require(f.length() <= 5_000_000)
                room = decodeRoom(f.readText())
                reset()
                status = "Room imported · ${room!!.objects.size} recognized objects"
                log("Imported room scan: ${room!!.name}")
            } catch (_: Exception) {
                status = "Import rejected: invalid room JSON. Previous room unchanged."
            }
            dispose()
        }
    }

    fun loadSampleRoom() {
        room = demoRoom()
        products = demoProducts()
        saved = true
        request = parseFixtureRequest(prompt)
        selectedId = products.first().id
        reset()
        stores = mapOf("Amazon UAE" to "Saved fixture", "Noon UAE" to "Saved fixture", "Temu" to "Saved fixture")
        status = "Sample room loaded · 3 synthetic chair fixtures"
        log("Loaded sample room and 3 synthetic product fixtures")
    }

    MaterialTheme(
        colorScheme = lightColorScheme(
            primary = Forest,
            onPrimary = Color.White,
            background = WarmBg,
            surface = SurfaceWhite,
            onSurface = TextPrimary,
            surfaceVariant = SageSurface,
            outline = SageBorder
        )
    ) {
        Surface(Modifier.fillMaxSize(), color = WarmBg) {
            Column(Modifier.padding(horizontal = 24.dp, vertical = 18.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {

                // ── HEADER ──
                Row(
                    Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    // Typographic Brand Mark
                    Box(
                        Modifier.size(36.dp).background(Forest, RoundedCornerShape(10.dp)),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("rw", color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 17.sp)
                    }
                    Column {
                        Text("RoomWise", fontSize = 24.sp, fontWeight = FontWeight.Bold, color = Forest)
                        Text("Find it. Compare it. See it in your space.", color = TextMuted, fontSize = 12.sp)
                    }

                    Spacer(Modifier.weight(1f))

                    // Workflow Indicator
                    Row(
                        Modifier.background(SageSurface, RoundedCornerShape(20.dp)).padding(horizontal = 14.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text("1. Your room", fontSize = 12.sp, fontWeight = if (room != null) FontWeight.Bold else FontWeight.Normal, color = if (room != null) Forest else TextMuted)
                        Text("→", fontSize = 12.sp, color = TextMuted)
                        Text("2. Discover", fontSize = 12.sp, fontWeight = if (products.isNotEmpty()) FontWeight.Bold else FontWeight.Normal, color = if (products.isNotEmpty()) Forest else TextMuted)
                        Text("→", fontSize = 12.sp, color = TextMuted)
                        Text("3. Preview", fontSize = 12.sp, fontWeight = if (selectedId != null) FontWeight.Bold else FontWeight.Normal, color = if (selectedId != null) Forest else TextMuted)
                    }

                    // Top Action Buttons
                    OutlinedButton(
                        onClick = { settings = true },
                        enabled = job?.isActive != true,
                        shape = RoundedCornerShape(8.dp),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = Forest)
                    ) {
                        Text("Connections")
                    }

                    if (room != null) {
                        OutlinedButton(
                            onClick = { importRoomFile() },
                            enabled = job?.isActive != true,
                            shape = RoundedCornerShape(8.dp)
                        ) {
                            Text("Replace scan")
                        }
                    } else {
                        OutlinedButton(
                            onClick = { importRoomFile() },
                            enabled = job?.isActive != true,
                            shape = RoundedCornerShape(8.dp)
                        ) {
                            Text("Import iPhone scan")
                        }
                        Button(
                            onClick = { loadSampleRoom() },
                            enabled = job?.isActive != true,
                            shape = RoundedCornerShape(8.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Forest)
                        ) {
                            Text("Explore sample room")
                        }
                    }
                }

                // ── MAIN TWO-COLUMN WORKSPACE ──
                Row(horizontalArrangement = Arrangement.spacedBy(20.dp), modifier = Modifier.weight(1f)) {

                    // ── LEFT: ROOM PREVIEW PANEL (~60%) ──
                    Column(Modifier.weight(1.4f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Card(
                            Modifier.weight(1f).fillMaxWidth(),
                            shape = RoundedCornerShape(16.dp),
                            colors = CardDefaults.cardColors(containerColor = SurfaceWhite),
                            border = BorderStroke(1.dp, SageBorder)
                        ) {
                            Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                // Room title & scan badge
                                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                                    Column {
                                        Text("YOUR ROOM · TOP VIEW (METRES)", fontWeight = FontWeight.Bold, color = TextMuted, fontSize = 11.sp, letterSpacing = 0.8.sp)
                                        Text(room?.name ?: "No room loaded yet", fontSize = 20.sp, fontWeight = FontWeight.SemiBold, color = TextPrimary)
                                    }
                                    if (room?.savedDemo == true) {
                                        Box(Modifier.background(SageSurface, RoundedCornerShape(6.dp)).padding(horizontal = 10.dp, vertical = 4.dp)) {
                                            Text("SAMPLE ROOM", color = Forest, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                        }
                                    } else if (room != null) {
                                        Box(Modifier.background(Forest, RoundedCornerShape(6.dp)).padding(horizontal = 10.dp, vertical = 4.dp)) {
                                            Text("IPHONE SCAN", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }

                                // Floor plan canvas or empty state
                                if (room != null) {
                                    RoomCanvas(room!!, dimensions, pose, { pose = it }, Modifier.weight(1f).fillMaxWidth())
                                    // Compact Legend
                                    Row(
                                        Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.SpaceBetween
                                    ) {
                                        Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
                                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                                                Box(Modifier.size(10.dp).background(ObjectGrey, RoundedCornerShape(2.dp)))
                                                Text("Existing furniture", fontSize = 11.sp, color = TextMuted)
                                            }
                                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                                                Box(Modifier.size(10.dp).border(1.5.dp, Forest, RoundedCornerShape(2.dp)))
                                                Text("Candidate chair", fontSize = 11.sp, color = TextMuted)
                                            }
                                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                                                Box(Modifier.width(12.dp).height(3.dp).background(OpeningGold))
                                                Text("Openings", fontSize = 11.sp, color = TextMuted)
                                            }
                                        }
                                        Text("Dimension preview · not exact visual replica", fontSize = 11.sp, color = TextMuted)
                                    }
                                } else {
                                    Box(
                                        Modifier.weight(1f).fillMaxWidth().background(SageSurface, RoundedCornerShape(12.dp)).padding(32.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                                            Text("Scan your room on iPhone, AirDrop the exported file, and import it here.", color = TextMuted, fontSize = 15.sp)
                                            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                                Button(
                                                    onClick = { importRoomFile() },
                                                    shape = RoundedCornerShape(8.dp),
                                                    colors = ButtonDefaults.buttonColors(containerColor = Forest)
                                                ) {
                                                    Text("Import iPhone scan")
                                                }
                                                OutlinedButton(
                                                    onClick = { loadSampleRoom() },
                                                    shape = RoundedCornerShape(8.dp)
                                                ) {
                                                    Text("Explore sample room")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Selected product preview controls
                        Card(
                            Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(16.dp),
                            colors = CardDefaults.cardColors(containerColor = SurfaceWhite),
                            border = BorderStroke(1.dp, SageBorder)
                        ) {
                            Column(Modifier.fillMaxWidth().padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                if (selected != null && room != null) {
                                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                                        Text(selected.title, fontWeight = FontWeight.Bold, fontSize = 15.sp, maxLines = 1, modifier = Modifier.weight(1f))
                                        selected.dimensions?.origin?.let {
                                            Box(Modifier.background(SageSurface, RoundedCornerShape(4.dp)).padding(horizontal = 6.dp, vertical = 2.dp)) {
                                                Text(it, fontSize = 11.sp, color = Forest, fontWeight = FontWeight.Medium)
                                            }
                                        }
                                    }

                                    if (dimensions != null) {
                                        Text("W ${fmt(dimensions.width)} m × D ${fmt(dimensions.depth)} m · H ${fmt(dimensions.height)} m", fontSize = 13.sp, color = TextPrimary)

                                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                            Text("Rotation ${(pose.yaw * 180 / PI).roundToInt()}°", modifier = Modifier.width(95.dp), fontSize = 13.sp)
                                            Slider(
                                                value = ((pose.yaw * 180 / PI).toFloat() + 360) % 360,
                                                onValueChange = { pose = pose.copy(yaw = it * PI / 180) },
                                                valueRange = 0f..359f,
                                                modifier = Modifier.weight(1f),
                                                colors = SliderDefaults.colors(thumbColor = Forest, activeTrackColor = Forest)
                                            )
                                            OutlinedButton(
                                                onClick = {
                                                    val deg = (((pose.yaw * 180 / PI).roundToInt() + 90) % 360).toDouble()
                                                    pose = pose.copy(yaw = deg * PI / 180)
                                                },
                                                shape = RoundedCornerShape(8.dp),
                                                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                            ) {
                                                Text("+90°", fontSize = 12.sp)
                                            }
                                            TextButton(
                                                onClick = { reset(); log("Reset chair placement") },
                                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 4.dp)
                                            ) {
                                                Text("Reset", fontSize = 12.sp)
                                            }
                                        }

                                        val check = checkPlacement(room!!, dimensions, pose)
                                        Box(
                                            Modifier.fillMaxWidth().background(
                                                if (check.fits) Forest.copy(alpha = 0.08f) else AmberBg,
                                                RoundedCornerShape(8.dp)
                                            ).padding(horizontal = 12.dp, vertical = 8.dp)
                                        ) {
                                            Text(
                                                check.explanation(),
                                                color = if (check.fits) Forest else AmberWarning,
                                                fontSize = 12.sp,
                                                fontWeight = FontWeight.Medium
                                            )
                                        }
                                    } else {
                                        Text("Assembled dimensions missing — click 'Add size & preview' on the card.", color = TextMuted, fontSize = 13.sp)
                                    }
                                } else {
                                    Text("Select a chair from the shopping panel to preview its dimensions in your room.", color = TextMuted, fontSize = 13.sp)
                                }
                            }
                        }
                    }

                    // ── RIGHT: SHOPPING & DISCOVERY PANEL (~40%) ──
                    Column(Modifier.weight(1.0f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("What would make this space yours?", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Forest)
                        Text("Search Amazon UAE, Noon UAE, and Temu with real dimensions.", color = TextMuted, fontSize = 12.sp)

                        OutlinedTextField(
                            value = prompt,
                            onValueChange = { prompt = it.take(2000) },
                            modifier = Modifier.fillMaxWidth(),
                            minLines = 2,
                            maxLines = 3,
                            shape = RoundedCornerShape(12.dp),
                            placeholder = { Text("e.g., Find a black office chair with armrests under AED 400.") }
                        )

                        // Mode toggle & search button
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Switch(
                                checked = saved,
                                onCheckedChange = { saved = it },
                                enabled = job?.isActive != true,
                                colors = SwitchDefaults.colors(checkedThumbColor = Forest, checkedTrackColor = SageSurface)
                            )
                            Text(
                                if (saved) "Sample mode (fixtures)" else "Live search",
                                modifier = Modifier.weight(1f),
                                color = Forest,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium
                            )
                            if (job?.isActive == true) {
                                TextButton(onClick = { job?.cancel(); status = "Cancelled. Completed results remain visible." }) {
                                    Text("Cancel", color = AmberWarning)
                                }
                            }
                            Button(
                                enabled = room != null && job?.isActive != true,
                                onClick = {
                                    products = emptyList()
                                    selectedId = null
                                    stores = emptyMap()
                                    activity.clear()
                                    job = scope.launch {
                                        try {
                                            val service = ShoppingSession(
                                                room!!, saved, config, ::log,
                                                onStore = { name, result ->
                                                    stores = stores + (name to result.status)
                                                    products = products.filter { it.retailer != name } + result.products
                                                },
                                                onPreview = { id, p -> selectedId = id; pose = p }
                                            )
                                            request = service.run(prompt)
                                            status = "Compared ${products.size} candidates. Unknown facts remain unknown."
                                        } catch (e: CancellationException) {
                                            throw e
                                        } catch (_: Exception) {
                                            status = "Connection or request failed. Check Connections dialog; completed results are preserved."
                                            log("Request failed (credential-safe error)")
                                        }
                                    }
                                },
                                shape = RoundedCornerShape(8.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = Forest)
                            ) {
                                Text(if (job?.isActive == true) "Searching…" else "Find my chair")
                            }
                        }

                        // Store status indicators
                        if (stores.isNotEmpty()) {
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
                                stores.forEach { (store, stat) ->
                                    Box(Modifier.background(SageSurface, RoundedCornerShape(6.dp)).padding(horizontal = 8.dp, vertical = 3.dp)) {
                                        Text("$store: $stat", fontSize = 10.sp, color = Forest, fontWeight = FontWeight.Medium)
                                    }
                                }
                            }
                        }

                        // Status message
                        Text(status, fontSize = 12.sp, color = TextMuted)

                        // Products list
                        Column(
                            Modifier.weight(1f).verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            val ranked = products.sortedWith(
                                compareBy<Product> { requirementFailures(it, request) }
                                    .thenBy { budgetStatus(it, request) != EvidenceStatus.SUPPORTED }
                                    .thenBy { p -> room?.let { rr -> p.previewSize()?.let { checkPlacement(rr, it, pose).fits } } != true }
                                    .thenBy { if (it.currency == request.currency) it.price ?: Double.MAX_VALUE else Double.MAX_VALUE }
                            )
                            val lowest = products.filter { it.currency == request.currency && it.price != null }.minOfOrNull { it.price!! }

                            ranked.forEach { p ->
                                ProductCard(
                                    p = p,
                                    selected = p.id == selectedId,
                                    r = request,
                                    lowest = p.price != null && p.price == lowest,
                                    select = {
                                        selectedId = p.id
                                        log("Preview selected: ${p.title.take(60)}")
                                        if (p.previewSize() == null) manualFor = p else log("Checked footprint against current room")
                                    },
                                    manual = { manualFor = p }
                                )
                            }
                        }

                        // Collapsible Activity panel
                        Card(
                            Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = SageSurface)
                        ) {
                            Column(Modifier.fillMaxWidth().padding(10.dp)) {
                                Row(
                                    Modifier.fillMaxWidth().clickable { showActivity = !showActivity },
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text("ACTIVITY & TOOL CALLS (${activity.size})", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Forest)
                                    Text(if (showActivity) "▲ Hide" else "▼ Show", fontSize = 11.sp, color = TextMuted)
                                }
                                if (showActivity) {
                                    Spacer(Modifier.height(6.dp))
                                    Column(Modifier.heightIn(max = 110.dp).verticalScroll(rememberScrollState())) {
                                        activity.takeLast(10).forEach { Text("• $it", fontSize = 11.sp, color = TextPrimary) }
                                        if (activity.isEmpty()) Text("Ready", fontSize = 11.sp, color = TextMuted)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        if (manualFor != null) {
            ManualDimensions(manualFor!!, dismiss = { manualFor = null }) { d, source ->
                val p = manualFor!!
                products = products.map { if (it.id == p.id) it.copy(dimensions = SizeEvidence(d, source, "user-provided")) else it }
                selectedId = p.id
                manualFor = null
                log("Applied user-provided assembled dimensions")
            }
        }
        if (settings) ConnectionDialog(config) { settings = false }
    }
}

@Composable
fun ProductCard(
    p: Product,
    selected: Boolean,
    r: Preferences,
    lowest: Boolean,
    select: () -> Unit,
    manual: () -> Unit
) {
    Card(
        Modifier.fillMaxWidth().border(
            if (selected) 2.dp else 1.dp,
            if (selected) Forest else SageBorder,
            RoundedCornerShape(14.dp)
        ),
        shape = RoundedCornerShape(14.dp),
        colors = CardDefaults.cardColors(containerColor = SurfaceWhite)
    ) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text(p.retailer.uppercase(), fontSize = 11.sp, color = Forest, fontWeight = FontWeight.ExtraBold, letterSpacing = 0.5.sp)
                Box(Modifier.background(if (p.savedDemo) SageSurface else Forest.copy(alpha = 0.1f), RoundedCornerShape(4.dp)).padding(horizontal = 6.dp, vertical = 2.dp)) {
                    Text(if (p.savedDemo) "SAMPLE FIXTURE" else "LIVE RETRIEVED", fontSize = 10.sp, color = Forest, fontWeight = FontWeight.Bold)
                }
            }

            Text(p.title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = TextPrimary)

            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(p.price?.let { "${p.currency ?: "AED"} ${fmt(it)}" } ?: "Price unknown", fontSize = 19.sp, fontWeight = FontWeight.Bold, color = Forest)
                if (lowest) {
                    Text("Lowest observed price", fontSize = 11.sp, color = ForestLight, fontWeight = FontWeight.Medium)
                }
            }

            val d = p.previewSize()
            val dimOrigin = p.dimensions?.origin ?: "listing"
            Text(
                d?.let { "W ${fmt(it.width)} × D ${fmt(it.depth)} × H ${fmt(it.height)} m · $dimOrigin" }
                    ?: "Assembled dimensions missing",
                fontSize = 12.sp,
                color = if (d != null) TextPrimary else AmberWarning,
                fontWeight = if (d != null) FontWeight.Normal else FontWeight.Medium
            )

            // Features evidence line
            val reqFeatures = (r.requiredFeatures + r.preferredFeatures + listOfNotNull(r.colour)).distinct()
            if (reqFeatures.isNotEmpty()) {
                Text(
                    reqFeatures.joinToString(" · ") { name ->
                        val f = p.features.find { it.name.equals(name, true) }
                        "$name: ${f?.status ?: EvidenceStatus.UNKNOWN}"
                    },
                    fontSize = 11.sp,
                    color = TextMuted
                )
            }

            var evidence by remember(p.id) { mutableStateOf(false) }

            // Action Buttons
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Button(
                    onClick = select,
                    shape = RoundedCornerShape(8.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Forest),
                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)
                ) {
                    Text(if (d == null) "Add size & preview" else "Preview in room", fontSize = 12.sp)
                }
                if (d != null) {
                    OutlinedButton(
                        onClick = manual,
                        shape = RoundedCornerShape(8.dp),
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 6.dp)
                    ) {
                        Text("Edit size", fontSize = 12.sp)
                    }
                }
                TextButton(
                    onClick = { evidence = !evidence },
                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp)
                ) {
                    Text(if (evidence) "Details ▲" else "Details ▼", fontSize = 12.sp, color = TextMuted)
                }
                if (!p.savedDemo) {
                    TextButton(
                        onClick = { runCatching { Desktop.getDesktop().browse(URI(p.url)) } },
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp)
                    ) {
                        Text("Store ↗", fontSize = 12.sp, color = Forest)
                    }
                }
            }

            if (evidence) {
                Column(Modifier.background(SageSurface, RoundedCornerShape(8.dp)).padding(10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("Model/Variant: ${p.variant ?: "unknown"} · Seller: ${p.seller ?: "unknown"}", fontSize = 11.sp, color = TextMuted)
                    Text("Delivery: ${p.delivery ?: "unknown"} · Availability: ${p.availability ?: "unknown"}", fontSize = 11.sp, color = TextMuted)
                    if (p.issues.isNotEmpty()) Text(p.issues.joinToString(" · "), fontSize = 11.sp, color = AmberWarning)
                    Text("Retrieved: ${p.retrievedAt}", fontSize = 10.sp, color = TextMuted)
                    Text("URL: ${p.url}", fontSize = 10.sp, color = TextMuted)
                    val dimSource = p.dimensions?.source
                    if (!dimSource.isNullOrBlank()) Text("Size source: $dimSource", fontSize = 10.sp, color = TextMuted)
                }
            }
        }
    }
}

@Composable
fun RoomCanvas(room: Room, d: Dimensions?, pose: Pose, change: (Pose) -> Unit, modifier: Modifier) {
    val textMeasurer = rememberTextMeasurer()
    val points = room.walls.flatMap(::wallEnds) + room.boundary + room.objects.flatMap { footprint(it.dimensions, it.pose) }
    val minX = (points.minOfOrNull { it.x } ?: -2.0) - .5
    val minZ = (points.minOfOrNull { it.z } ?: -2.0) - .5
    val maxX = (points.maxOfOrNull { it.x } ?: 2.0) + .5
    val maxZ = (points.maxOfOrNull { it.z } ?: 2.0) + .5
    var scale by remember { mutableStateOf(1f) }
    var origin by remember { mutableStateOf(Offset.Zero) }
    val latestPose by rememberUpdatedState(pose)
    var dragging by remember { mutableStateOf(false) }

    Canvas(
        modifier.background(SageSurface, RoundedCornerShape(12.dp)).pointerInput(room, d) {
            detectDragGestures(
                onDragStart = { offset ->
                    dragging = d != null && inside(Point((offset.x - origin.x) / scale + minX, (offset.y - origin.y) / scale + minZ), footprint(d, latestPose))
                },
                onDragEnd = { dragging = false }
            ) { event, delta ->
                if (dragging) {
                    event.consume()
                    change(latestPose.copy(x = latestPose.x + delta.x / scale, z = latestPose.z + delta.y / scale))
                }
            }
        }
    ) {
        scale = min(size.width / (maxX - minX).toFloat(), (size.height - 30).coerceAtLeast(1f) / (maxZ - minZ).toFloat())
        origin = Offset(((size.width - (maxX - minX) * scale) / 2).toFloat(), 0f)

        fun pt(p: Point) = origin + Offset(((p.x - minX) * scale).toFloat(), ((p.z - minZ) * scale).toFloat())
        fun path(points: List<Point>) = Path().apply {
            points.forEachIndexed { i, p ->
                val q = pt(p)
                if (i == 0) moveTo(q.x, q.y) else lineTo(q.x, q.y)
            }
            close()
        }

        // Background Grid (0.5m)
        for (x in floor(minX * 2).toInt()..ceil(maxX * 2).toInt()) drawLine(Color(0xFFDEE6DF), pt(Point(x / 2.0, minZ)), pt(Point(x / 2.0, maxZ)), 1f)
        for (z in floor(minZ * 2).toInt()..ceil(maxZ * 2).toInt()) drawLine(Color(0xFFDEE6DF), pt(Point(minX, z / 2.0)), pt(Point(maxX, z / 2.0)), 1f)

        // Walls
        room.walls.forEach {
            val e = wallEnds(it)
            drawLine(ForestDark, pt(e[0]), pt(e[1]), 5f)
        }

        // Openings (doors/windows)
        room.openings.forEach {
            val e = wallEnds(it)
            drawLine(OpeningGold, pt(e[0]), pt(e[1]), 6f)
        }

        // Recognized Furniture Objects
        room.objects.forEach {
            val p = path(footprint(it.dimensions, it.pose))
            drawPath(p, ObjectGrey)
            drawPath(p, ObjectGreyBorder, style = Stroke(1.5f))
        }

        fun label(text: String, x: Float, y: Float) {
            drawText(textMeasurer, text, topLeft = Offset(x, y), style = TextStyle(color = Forest, fontSize = 11.sp, fontWeight = FontWeight.Medium))
        }

        // Candidate Preview Chair
        if (d != null) {
            val p = path(footprint(d, pose))
            drawPath(p, Forest.copy(alpha = .18f))
            drawPath(p, Forest, style = Stroke(3.5f))

            // Orientation line
            val centre = pt(Point(pose.x, pose.z))
            val end = pt(Point(pose.x + cos(pose.yaw) * d.width / 2, pose.z + sin(pose.yaw) * d.width / 2))
            drawLine(Forest, centre, end, 2.5f)
            label("W ${fmt(d.width)}m  D ${fmt(d.depth)}m", centre.x - 55, centre.y - 22)
        }

        // Scale bar
        drawLine(Forest, Offset(16f, size.height - 18), Offset(16f + scale, size.height - 18), 3f)
        label("1 m · grid 0.5 m", 16f, size.height - 30)
    }
}

@Composable
fun ManualDimensions(p: Product, dismiss: () -> Unit, save: (Dimensions, String) -> Unit) {
    var width by remember { mutableStateOf("") }
    var depth by remember { mutableStateOf("") }
    var height by remember { mutableStateOf("") }
    var source by remember { mutableStateOf("") }
    val d = runCatching {
        Dimensions(metres(width.toDouble(), "cm"), metres(depth.toDouble(), "cm"), metres(height.toDouble(), "cm"))
    }.getOrNull()?.takeIf { it.valid() }

    AlertDialog(
        onDismissRequest = dismiss,
        title = { Text("Add assembled chair dimensions", fontWeight = FontWeight.Bold, color = Forest) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("${p.title}\n\nEnter assembled dimensions (not package dimensions). Values will be marked 'user-provided'.", fontSize = 13.sp, color = TextMuted)
                OutlinedTextField(width, { width = it }, label = { Text("Width (cm)") }, shape = RoundedCornerShape(8.dp))
                OutlinedTextField(depth, { depth = it }, label = { Text("Depth (cm)") }, shape = RoundedCornerShape(8.dp))
                OutlinedTextField(height, { height = it }, label = { Text("Height (cm)") }, shape = RoundedCornerShape(8.dp))
                OutlinedTextField(source, { source = it.take(4000) }, label = { Text("Pasted source notes / measurements") }, shape = RoundedCornerShape(8.dp))
            }
        },
        confirmButton = {
            Button(
                enabled = d != null && source.isNotBlank(),
                onClick = { save(d!!, source) },
                shape = RoundedCornerShape(8.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Forest)
            ) {
                Text("Use these dimensions")
            }
        },
        dismissButton = {
            TextButton(onClick = dismiss) { Text("Cancel", color = TextMuted) }
        }
    )
}

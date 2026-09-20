package fitcheck

import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.*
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

private val Ink=Color(0xFF192D35)
private val Teal=Color(0xFF007C78)
private val Muted=Color(0xFF62757A)
fun fmt(d:Double)="%.2f".format(d)
fun requirementFailures(p:Product,r:Preferences):Int = (r.requiredFeatures+listOfNotNull(r.colour)).count { name -> p.features.none { it.name.equals(name,true) && it.status==EvidenceStatus.SUPPORTED } } +
    (if(r.maxWidth!=null && (p.previewSize()?.width?:Double.MAX_VALUE)>r.maxWidth!!) 1 else 0) + (if(r.maxDepth!=null && (p.previewSize()?.depth?:Double.MAX_VALUE)>r.maxDepth!!) 1 else 0)

@Composable fun FitCheck() {
    var room by remember { mutableStateOf<Room?>(null) }
    var products by remember { mutableStateOf(emptyList<Product>()) }
    var selectedId by remember { mutableStateOf<String?>(null) }
    var pose by remember { mutableStateOf(Pose(2.5,2.0)) }
    var prompt by remember { mutableStateOf("Find a comfortable black office chair with armrests under AED 400 for this room.") }
    var request by remember { mutableStateOf(Preferences()) }
    var status by remember { mutableStateOf("Import a room scan or load the saved demo.") }
    var saved by remember { mutableStateOf(true) }
    var stores by remember { mutableStateOf(emptyMap<String,String>()) }
    val activity=remember { mutableStateListOf<String>() }
    val scope=rememberCoroutineScope()
    var job by remember { mutableStateOf<Job?>(null) }
    var manualFor by remember { mutableStateOf<Product?>(null) }
    var settings by remember { mutableStateOf(false) }
    val config=remember { RuntimeConfig() }
    val selected=products.find { it.id==selectedId }
    val dimensions=selected?.previewSize()
    fun log(s:String) { activity.add(s); if(activity.size>40) activity.removeAt(0) }
    fun reset() {
        val points=room?.let { it.boundary.ifEmpty { it.walls.flatMap(::wallEnds) } }.orEmpty()
        pose=if(points.isEmpty()) Pose() else Pose(points.map { it.x }.average(),points.map { it.z }.average())
    }
    MaterialTheme(colorScheme=lightColorScheme(primary=Teal,background=Color(0xFFF5F6F2),surface=Color.White,onSurface=Ink)) {
    Surface(Modifier.fillMaxSize(),color=MaterialTheme.colorScheme.background) {
        Column(Modifier.padding(24.dp),verticalArrangement=Arrangement.spacedBy(16.dp)) {
            Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
                Text("FitCheck",fontSize=30.sp,fontWeight=FontWeight.Bold,color=Ink)
                Text("Know the size. See the fit.",color=Muted,modifier=Modifier.weight(1f))
                OutlinedButton(onClick={settings=true},enabled=job?.isActive!=true) { Text("Connections") }
                OutlinedButton(onClick={
                    FileDialog(null as Frame?,"Import FitCheck room",FileDialog.LOAD).apply {
                        file="*.json";isVisible=true
                        if(file!=null) try {
                            val f=File(directory,file);require(f.length()<=5_000_000)
                            room=decodeRoom(f.readText());reset();status="Room imported · ${room!!.objects.size} recognized objects";log("Imported room JSON")
                        } catch(_:Exception) {status="Import rejected: invalid or unsupported room JSON. Previous room unchanged."}
                        dispose()
                    }
                },enabled=job?.isActive!=true) {Text("Import room")}
                Button(onClick={
                    room=demoRoom();products=demoProducts();saved=true;request=parseFixtureRequest(prompt);selectedId=products.first().id;reset()
                    stores=mapOf("Amazon UAE" to "Saved fixture", "Noon UAE" to "Saved fixture", "Temu" to "Saved fixture")
                    status="Saved synthetic demo · no real offers";log("Loaded saved room and 3 synthetic product fixtures")
                },enabled=job?.isActive!=true) {Text("Load saved demo")}
            }
            Row(horizontalArrangement=Arrangement.spacedBy(20.dp),modifier=Modifier.weight(1f)) {
                Column(Modifier.weight(1.1f).fillMaxHeight(),verticalArrangement=Arrangement.spacedBy(12.dp)) {
                    Card(Modifier.weight(1f).fillMaxWidth(),colors=CardDefaults.cardColors(containerColor=Color.White)) {
                        Column(Modifier.padding(20.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
                            Text("YOUR ROOM     /     TOP VIEW · METRES",fontWeight=FontWeight.Bold,color=Muted,fontSize=12.sp)
                            Text(room?.name?:"A real room is the starting point",fontSize=22.sp,fontWeight=FontWeight.SemiBold)
                            Text(if(room?.savedDemo==true) "SAVED DEMO GEOMETRY" else if(room!=null) "IMPORTED ROOMPLAN SCAN" else "Scan with your LiDAR iPhone, then share the room JSON.",color=Teal,fontSize=12.sp)
                            if(room!=null) RoomCanvas(room!!,dimensions,pose,{pose=it},Modifier.weight(1f).fillMaxWidth())
                            else Box(Modifier.weight(1f).fillMaxWidth().background(Color(0xFFF2F6F4)),contentAlignment=Alignment.Center) {Text("Import room → Describe chair → Compare → Preview",color=Muted)}
                            Text("Grey = existing objects · Teal outline = chair · Gold = openings",fontSize=12.sp,color=Muted)
                            Text("Dimension preview, not an exact visual replica.",fontSize=12.sp,color=Muted)
                        }
                    }
                    Card(colors=CardDefaults.cardColors(containerColor=Color.White)) {
                        Column(Modifier.fillMaxWidth().padding(16.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
                            Text(selected?.title?:"Select a chair to preview",fontWeight=FontWeight.Bold)
                            if(dimensions!=null && room!=null) {
                                Text("W ${fmt(dimensions.width)} m × D ${fmt(dimensions.depth)} m · H ${fmt(dimensions.height)} m")
                                Text("Dimensions: ${selected?.dimensions?.origin}",fontSize=12.sp,color=Muted)
                                Row(verticalAlignment=Alignment.CenterVertically) {
                                    Text("Rotation ${(pose.yaw*180/PI).roundToInt()}°",modifier=Modifier.width(100.dp))
                                    Slider(value=((pose.yaw*180/PI).toFloat()+360)%360,onValueChange={pose=pose.copy(yaw=it*PI/180)},valueRange=0f..359f,modifier=Modifier.weight(1f))
                                    TextButton(onClick={reset();log("Reset chair placement")}) {Text("Reset")}
                                }
                                val check=checkPlacement(room!!,dimensions,pose)
                                Text(check.explanation(),color=if(check.fits) Teal else Color(0xFF9B531F),fontSize=13.sp)
                            } else Text("Assembled width, depth and height are required for preview.",color=Muted,fontSize=13.sp)
                        }
                    }
                }
                Column(Modifier.weight(1f).fillMaxHeight(),verticalArrangement=Arrangement.spacedBy(10.dp)) {
                    Text("Find a chair for this room",fontSize=23.sp,fontWeight=FontWeight.SemiBold)
                    OutlinedTextField(value=prompt,onValueChange={prompt=it.take(2000)},modifier=Modifier.fillMaxWidth(),minLines=2,maxLines=4,label={Text("Describe your chair")})
                    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                        Switch(checked=saved,onCheckedChange={saved=it},enabled=job?.isActive!=true)
                        Text(if(saved) "Saved-data mode" else "Live retailer search",modifier=Modifier.weight(1f),color=Teal)
                        if(job?.isActive==true) TextButton(onClick={job?.cancel();status="Cancelled. Completed results remain visible."}) {Text("Cancel")}
                        Button(enabled=room!=null && job?.isActive!=true,onClick={
                            products=emptyList();selectedId=null;stores=emptyMap();activity.clear()
                            job=scope.launch {
                                try {
                                    val service=ShoppingSession(room!!,saved,config,::log,
                                        onStore={name,result -> stores=stores+(name to result.status);products=products.filter { it.retailer!=name }+result.products},
                                        onPreview={id,p ->selectedId=id;pose=p})
                                    request=service.run(prompt)
                                    status="Compared ${products.size} candidates. Unknown facts remain unknown."
                                } catch(e:CancellationException) {throw e}
                                catch(_:Exception) {status="Connection or request failed. Check Connections; completed results are preserved.";log("Request failed (credential-safe error)")}
                            }
                        }) {Text(if(job?.isActive==true) "Searching…" else "Find chairs")}
                    }
                    Text(status,fontSize=12.sp,color=Muted)
                    if(stores.isNotEmpty()) Text(stores.entries.joinToString(" • ") {"${it.key}: ${it.value}"},fontSize=12.sp,color=Teal)
                    if(products.isNotEmpty()) Text("${request.category} · ${request.budget?.let { "Budget ${request.currency} $it" } ?: "Budget unspecified"} · ${request.colour ?: "Colour unspecified"}\nRequired: ${request.requiredFeatures.joinToString().ifEmpty { "none" }} · Preferred: ${request.preferredFeatures.joinToString().ifEmpty { "none" }}\n${request.unknowns.joinToString()}",fontSize=12.sp,color=Muted)
                    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(10.dp)) {
                        val ranked=products.sortedWith(compareBy<Product> { requirementFailures(it,request) }.thenBy { budgetStatus(it,request)!=EvidenceStatus.SUPPORTED }.thenBy { p -> room?.let { rr -> p.previewSize()?.let {checkPlacement(rr,it,pose).fits} }!=true }.thenBy { if(it.currency==request.currency) it.price?:Double.MAX_VALUE else Double.MAX_VALUE })
                        val lowest=products.filter { it.currency==request.currency && it.price!=null }.minOfOrNull { it.price!! }
                        ranked.forEach { p -> ProductCard(p,p.id==selectedId,request,p.price!=null && p.price==lowest,
                            select={selectedId=p.id;log("Preview selected: ${p.title.take(80)}");if(p.previewSize()==null) manualFor=p else log("Checked footprint against current room")},manual={manualFor=p}) }
                    }
                    Card(colors=CardDefaults.cardColors(containerColor=Color(0xFFE9EFEB))) {
                        Column(Modifier.fillMaxWidth().padding(12.dp)) {
                            Text("ACTIVITY · ACTUAL OPERATIONS",fontSize=11.sp,fontWeight=FontWeight.Bold)
                            Column(Modifier.heightIn(max=94.dp).verticalScroll(rememberScrollState())) {
                                activity.takeLast(8).forEach {Text("• $it",fontSize=12.sp)}
                                if(activity.isEmpty()) Text("Ready",fontSize=12.sp)
                            }
                        }
                    }
                }
            }
        }
    }
    if(manualFor!=null) ManualDimensions(manualFor!!,dismiss={manualFor=null}) { d,source ->
        val p=manualFor!!;products=products.map {if(it.id==p.id) it.copy(dimensions=SizeEvidence(d,source,"user-provided")) else it};selectedId=p.id;manualFor=null;log("Applied user-provided assembled dimensions")
    }
    if(settings) ConnectionDialog(config) {settings=false}
    }
}

@Composable fun ProductCard(p:Product,selected:Boolean,r:Preferences,lowest:Boolean,select:()->Unit,manual:()->Unit) {
    Card(Modifier.fillMaxWidth().border(if(selected) 2.dp else 1.dp,if(selected) Teal else Color(0xFFDDE4E0),RoundedCornerShape(12.dp)),colors=CardDefaults.cardColors(containerColor=Color.White)) {
        Column(Modifier.padding(14.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
            Text("${p.retailer.uppercase()} · ${if(p.savedDemo) "SAVED SYNTHETIC FIXTURE" else "LIVE RETRIEVED DATA"}",fontSize=10.sp,color=Teal,fontWeight=FontWeight.Bold)
            Text(p.title,fontSize=17.sp,fontWeight=FontWeight.SemiBold)
            Text(p.price?.let {"${p.currency?:"Currency unknown"} ${fmt(it)}"}?:"Price unknown",fontSize=20.sp,fontWeight=FontWeight.Bold)
            Text("Budget: ${budgetStatus(p,r)} · ${requirementFailures(p,r)} requirements unverified/unmet",fontSize=12.sp,color=Muted)
            if(lowest) Text("Lowest observed price among these results${if(p.savedDemo) " (fixtures)" else ""}",fontSize=11.sp,color=Teal)
            val d=p.previewSize()
            Text(d?.let {"W ${fmt(it.width)} × D ${fmt(it.depth)} × H ${fmt(it.height)} m · ${p.dimensions!!.origin}"}?:"Assembled dimensions missing — preview needs your input",fontSize=12.sp)
            Text((r.requiredFeatures+r.preferredFeatures+listOfNotNull(r.colour)).distinct().joinToString(" · ") { name -> val f=p.features.find {it.name.equals(name,true)};"$name: ${f?.status?:EvidenceStatus.UNKNOWN}" },fontSize=11.sp)
            var evidence by remember(p.id) {mutableStateOf(false)}
            Row(horizontalArrangement=Arrangement.spacedBy(4.dp)) {
                Button(onClick=select) {Text(if(d==null) "Enter size" else "Preview")}
                if(d!=null) TextButton(onClick=manual) {Text("Edit size")}
                TextButton(onClick={evidence=!evidence}) {Text("Sources")}
                if(!p.savedDemo) TextButton(onClick={runCatching { Desktop.getDesktop().browse(URI(p.url)) }}) {Text("Listing ↗")}
            }
            if(evidence) {
                Text("Variant: ${p.variant?:"unknown"} · Seller: ${p.seller?:"unknown"}\nDelivery: ${p.delivery?:"unknown"} · Availability: ${p.availability?:"unknown"}",fontSize=11.sp,color=Muted)
                if(p.issues.isNotEmpty()) Text(p.issues.joinToString(" · "),fontSize=11.sp,color=Color(0xFF98601D))
                Text("Retrieved ${p.retrievedAt}\n${p.url}\n${p.dimensions?.source.orEmpty()}\n${p.source}",fontSize=11.sp,color=Muted)
                p.features.filter {it.source.isNotBlank()}.forEach {Text("${it.name}: ${it.source}",fontSize=11.sp,color=Muted)}
            }
        }
    }
}

@Composable fun RoomCanvas(room:Room,d:Dimensions?,pose:Pose,change:(Pose)->Unit,modifier:Modifier) {
    val textMeasurer=rememberTextMeasurer()
    val points=room.walls.flatMap(::wallEnds)+room.boundary+room.objects.flatMap {footprint(it.dimensions,it.pose)}
    val minX=(points.minOfOrNull {it.x}?:-2.0)-.5;val minZ=(points.minOfOrNull {it.z}?:-2.0)-.5
    val maxX=(points.maxOfOrNull {it.x}?:2.0)+.5;val maxZ=(points.maxOfOrNull {it.z}?:2.0)+.5
    var scale by remember {mutableStateOf(1f)}
    var origin by remember {mutableStateOf(Offset.Zero)}
    val latestPose by rememberUpdatedState(pose)
    var dragging by remember {mutableStateOf(false)}
    Canvas(modifier.background(Color(0xFFF6F8F5),RoundedCornerShape(12.dp)).pointerInput(room,d) {
        detectDragGestures(onDragStart={ offset -> dragging=d!=null && inside(Point((offset.x-origin.x)/scale+minX,(offset.y-origin.y)/scale+minZ),footprint(d,latestPose)) },onDragEnd={dragging=false}) {event,delta ->
            if(dragging) {event.consume();change(latestPose.copy(x=latestPose.x+delta.x/scale,z=latestPose.z+delta.y/scale))}
        }
    }) {
        scale=min(size.width/(maxX-minX).toFloat(),(size.height-30).coerceAtLeast(1f)/(maxZ-minZ).toFloat())
        origin=Offset(((size.width-(maxX-minX)*scale)/2).toFloat(),0f)
        fun pt(p:Point)=origin+Offset(((p.x-minX)*scale).toFloat(),((p.z-minZ)*scale).toFloat())
        fun path(points:List<Point>)=Path().apply {points.forEachIndexed {i,p ->val q=pt(p);if(i==0) moveTo(q.x,q.y) else lineTo(q.x,q.y)};close()}
        for(x in floor(minX*2).toInt()..ceil(maxX*2).toInt()) drawLine(Color(0xFFE3EAE5),pt(Point(x/2.0,minZ)),pt(Point(x/2.0,maxZ)),1f)
        for(z in floor(minZ*2).toInt()..ceil(maxZ*2).toInt()) drawLine(Color(0xFFE3EAE5),pt(Point(minX,z/2.0)),pt(Point(maxX,z/2.0)),1f)
        room.walls.forEach {val e=wallEnds(it);drawLine(Ink,pt(e[0]),pt(e[1]),5f)}
        room.openings.forEach {val e=wallEnds(it);drawLine(Color(0xFFCB9D51),pt(e[0]),pt(e[1]),6f)}
        room.objects.forEach {drawPath(path(footprint(it.dimensions,it.pose)),Color(0xFFBAC7C3))}
        fun label(text:String,x:Float,y:Float) {
            drawText(textMeasurer,text,topLeft=Offset(x,y),style=TextStyle(color=Teal,fontSize=11.sp))
        }
        if(d!=null) {
            val p=path(footprint(d,pose));drawPath(p,Teal.copy(alpha=.15f));drawPath(p,Teal,style=Stroke(3f))
            val centre=pt(Point(pose.x,pose.z));val end=pt(Point(pose.x+cos(pose.yaw)*d.width/2,pose.z+sin(pose.yaw)*d.width/2))
            drawLine(Teal,centre,end,2f);label("W ${fmt(d.width)}m  D ${fmt(d.depth)}m",centre.x-55,centre.y-20)
        }
        drawLine(Ink,Offset(16f,size.height-20),Offset(16f+scale,size.height-20),3f)
        label("1 m · grid 0.5 m",16f,size.height-28)
    }
}

@Composable fun ManualDimensions(p:Product,dismiss:()->Unit,save:(Dimensions,String)->Unit) {
    var width by remember {mutableStateOf("")};var depth by remember {mutableStateOf("")};var height by remember {mutableStateOf("")};var source by remember {mutableStateOf("")}
    val d=runCatching {Dimensions(metres(width.toDouble(),"cm"),metres(depth.toDouble(),"cm"),metres(height.toDouble(),"cm"))}.getOrNull()?.takeIf {it.valid()}
    AlertDialog(onDismissRequest=dismiss,title={Text("Assembled chair dimensions")},text={Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {
        Text("${p.title}\nUse assembled dimensions, not package dimensions. Values will be labelled user-provided.")
        OutlinedTextField(width,{width=it},label={Text("Width (cm)")});OutlinedTextField(depth,{depth=it},label={Text("Depth (cm)")});OutlinedTextField(height,{height=it},label={Text("Height (cm)")})
        OutlinedTextField(source,{source=it.take(4000)},label={Text("Pasted specifications / measurement note")})
    }},confirmButton={Button(enabled=d!=null && source.isNotBlank(),onClick={save(d!!,source)}) {Text("Use these dimensions")}},dismissButton={TextButton(onClick=dismiss) {Text("Cancel")}})
}

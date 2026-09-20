package fitcheck
import androidx.compose.material3.*
import androidx.compose.ui.window.*
fun main() = application { Window(onCloseRequest = ::exitApplication, title = "FitCheck") { MaterialTheme { Text("FitCheck • Import room → Describe chair → Compare → Preview") } } }

package fitcheck
import androidx.compose.material3.*
import androidx.compose.ui.window.*
fun main() = application { Window(onCloseRequest = ::exitApplication, title = "FitCheck", state = rememberWindowState(width = androidx.compose.ui.unit.Dp(1320f), height = androidx.compose.ui.unit.Dp(880f))) { MaterialTheme { FitCheck() } } }

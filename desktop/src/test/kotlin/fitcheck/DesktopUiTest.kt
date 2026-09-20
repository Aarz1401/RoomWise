package fitcheck

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.foundation.layout.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.graphics.toAwtImage
import org.junit.Rule
import org.junit.Test
import java.io.File
import javax.imageio.ImageIO

class DesktopUiTest {
    @get:Rule val ui = createComposeRule()
    @Test fun savedDemoRendersAndSelectsDimensionPreview() {
        ui.setContent { RoomWiseApp() }
        ui.onAllNodesWithText("Explore sample room").onFirst().performClick()
        ui.waitForIdle()
        ui.onNodeWithText("SAMPLE ROOM").assertExists()
        ui.onNodeWithText("W 0.62 m × D 0.64 m · H 1.12 m").assertExists()
        ui.onNodeWithText("Reset").performClick()
        ui.onNodeWithText("Dimension preview · not exact visual replica").assertExists()
        val image = ui.onRoot().captureToImage().toAwtImage()
        File("build").mkdirs(); ImageIO.write(image, "png", File("build/ui-smoke.png"))
    }
}

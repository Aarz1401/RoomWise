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

    @Test
    fun testRoomWiseStandardResolution() {
        ui.setContent {
            Box(Modifier.size(1320.dp, 880.dp)) {
                RoomWiseApp()
            }
        }
        ui.onAllNodesWithText("Explore sample room").onFirst().performClick()
        ui.waitForIdle()

        ui.onAllNodesWithText("Sample room").onFirst().assertExists()
        ui.onAllNodesWithText("62 × 64 × 112 cm").onFirst().assertExists()
        ui.onNodeWithText("Fits captured geometry").assertExists()

        ui.onNodeWithText("+90°").performClick()
        ui.waitForIdle()
        ui.onNodeWithText("Rotation 90°").assertExists()

        ui.onNodeWithText("Reset").performClick()
        ui.waitForIdle()
        ui.onNodeWithText("Rotation 0°").assertExists()

        val image = ui.onRoot().captureToImage().toAwtImage()
        File("build").mkdirs()
        ImageIO.write(image, "png", File("build/ui-1320x880.png"))
    }

    @Test
    fun testRoomWiseCompactResolution() {
        ui.setContent {
            Box(Modifier.size(1024.dp, 768.dp)) {
                RoomWiseApp()
            }
        }
        ui.onAllNodesWithText("Explore sample room").onFirst().performClick()
        ui.waitForIdle()

        ui.onAllNodesWithText("Sample room").onFirst().assertExists()
        ui.onAllNodesWithText("62 × 64 × 112 cm").onFirst().assertExists()

        val image = ui.onRoot().captureToImage().toAwtImage()
        File("build").mkdirs()
        ImageIO.write(image, "png", File("build/ui-1024x768.png"))
    }
}

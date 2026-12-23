package com.robsquared.acidsolitaire.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.robsquared.acidsolitaire.game.GameController
import com.robsquared.acidsolitaire.model.Card
import com.robsquared.acidsolitaire.model.Suit
import com.robsquared.acidsolitaire.model.spokenName

/** Pick a card and it flashes on the board (face-down cards peek face-up for a moment). */
@Composable
fun CardFinderDialog(game: GameController, onDismiss: () -> Unit) {
    val cards = Suit.entries.flatMap { s -> (1..13).map { r -> Card(0, s, r, true) } }
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            shape = RoundedCornerShape(16.dp),
            modifier = Modifier.fillMaxWidth().padding(10.dp),
        ) {
            Column(Modifier.padding(10.dp)) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Card Finder", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(start = 6.dp))
                    TextButton(onClick = onDismiss) { Text("Done") }
                }
                LazyVerticalGrid(
                    columns = GridCells.Fixed(13),
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    items(cards) { card ->
                        Image(
                            sprite(card.imageName(game.settings.cardStyle)),
                            contentDescription = card.spokenName,
                            modifier = Modifier
                                .aspectRatio(72f / 100f)
                                .clickable {
                                    onDismiss()
                                    game.find(card.rank, card.suit)
                                },
                            contentScale = ContentScale.FillBounds,
                            filterQuality = FilterQuality.High,
                        )
                    }
                }
            }
        }
    }
}

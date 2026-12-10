# Board square accessibility

The board keeps its visual layout. Each square is a native button named for its coordinate and occupant (or “empty”). Its value describes the highlights already drawn on that square. A capture target keeps its piece name **and** the legal-destination marking. Selected uses the native selected trait. The duplicated file and rank gutters are visual guides only.

Disabled boards use native disabled buttons, not just touch hit-testing. The sync message remains a separate text element; the overlay must not intercept square touches.

## Offline verification on iPhone

1. With VoiceOver enabled, open the local board preview. Swipe over a rank: expect one stop per square, with no duplicate stops for the labels in the gutters.
2. Select e2; check that e2 is selected and e3/e4 are legal destinations. Play e4, d5, then select e4. d5 should report a black pawn, a legal destination, and the end of the last move. d7 should be empty and the start of that move.
3. Flip the board. Explore by touch; matching square names should follow the pieces, not the device coordinates.
4. In a preview with interaction disabled, verify the position can still be explored, double-tapping does not select/move, and the sync text is discoverable if supplied.
5. With VoiceOver off, repeat a move to check touch input still reaches the board.

The unit cases in `Tests/BoardSquareSpeechTests.swift` exercise the spoken text, not VoiceOver focus or speech order. Device verification is required before marking the interaction pass complete.

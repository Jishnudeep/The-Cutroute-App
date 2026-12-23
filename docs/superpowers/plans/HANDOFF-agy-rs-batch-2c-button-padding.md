# Restyle batch 2c: button padding must not move anything at 1x

Read `HANDOFF-agy-restyle.md` first. One commit:
`fix: give wrapped button labels room without widening buttons`.

Commit `1da776f` set `padding` on the text, elevated, outlined and filled button themes. A themed
`padding` also replaces the `.icon` variants' own padding and Flutter's large-text padding
scaling, so buttons changed at 1x:

- meal form at 390 wide: `Take a photo` and `Choose a photo` no longer fit on one row,
- `Add exercise` (routine editor) and `Add` (Workouts) moved.

Remove those four `padding` lines from `orange_theme.dart`. Give a wrapped label its vertical
room another way that leaves horizontal padding to Flutter, for example a themed
`foregroundBuilder` that pads the child vertically by 8. At 1x every button must have the same
size and position as before `1da776f`.

Test first: at 390 wide and 1x the two photo buttons are on the same row, and it fails on the
current code. The large-text tests from `1da776f` must still pass, unchanged.

## Final message

Test counts and the commit hash.

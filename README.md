# MetalText

Rendering Text in Metal in a way that might be useful for a terminal emulator.

## TODO

- The texture atlas is regenerated entirely when fonts change rather than dynamically updating with new glyphs as needed
- Glyphs are rendered one at a time to the atlas to an intermediate texture and then blitted. This is probably all very unnecessary and we could just render directly to the atlas texture.
- Definitely some performance left on the table, could render to an offscrene texture and only update the changed cells (and then draw the whole texture to the screen).
- Texture atlas would need to add unlimited glypths but keep a LRU cache to clean out unused glyphs.
- No bold or italic support yet.
- No support for ligatures/double-width characters.

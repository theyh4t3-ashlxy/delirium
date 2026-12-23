# gtk-4.0

css overrides for `libadwaita` apps. gnome still doesnt ship a real theming api for gtk4, which means hacking css is what im stuck with.

## files

- `settings.ini` has `MoreWaita` icons, `Google Sans Flex 10`, and `Windows-Aero` cursor (`24`). pretty much the only knobs gtk4 gives you.
- `gtk.css` and `gtk-dark.css` just import `matugen.css`.
- `matugen.css` stays gitignored since `matugen` regenerates it on wallpaper changes (`servers` is gitignored here too because nobody needs my mount history).

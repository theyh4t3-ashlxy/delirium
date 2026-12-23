# gtk-3.0

just old gtk3 theming so file pickers and older apps stop flashing `#ffffff` at me when i open them.

## files

- `settings.ini` sets `adw-gtk3-dark`, `MoreWaita` icons, UI font, `Windows-Aero` cursor, and `gtk-application-prefer-dark-theme=true`. but font, cursor, and dark/light mode sync live from `~/.local/state/quickshell/settings.conf` and `matugen.css` so i dont edit this by hand.
- `gtk.css` is just `@import url("matugen.css");`. nothing else.
- `matugen.css` is gitignored because `matugen` rewrites it on every wallpaper or dark/light change. dont commit it.
- `bookmarks` keeps my gtk file dialog shortcuts (`servers` stays gitignored so local mounts dont end up on github, which would be awkward).

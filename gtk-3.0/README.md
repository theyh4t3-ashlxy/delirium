# gtk-3.0

legacy gtk3 styling kept around purely so older apps and file pickers stop blasting a `#ffffff` window in my face at 3 am.

## files

- `settings.ini`: sets `adw-gtk3-dark`, `MoreWaita` icons, `Google Sans Flex 10`, `Windows-Aero` cursor, and `gtk-application-prefer-dark-theme=true` (updated dynamically from `quickshell/settings.conf` and `matugen.css`).
- `gtk.css`: single-line `@import url("matugen.css");` loader.
- `matugen.css`: gitignored runtime output overwritten by `matugen` on every wallpaper or dark/light switch (do not commit it).
- `bookmarks`: directory shortcuts for gtk file dialogs. (`servers` stays gitignored so local network mount history does not end up on github.)

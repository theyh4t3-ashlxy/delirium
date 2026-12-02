# gtk-3.0

legacy gtk3 toolkit config kept so file pickers and older apps do not open with a bright `#ffffff` background at 3 am.

## files

- `settings.ini`: forces `gtk-application-prefer-dark-theme`, disables light adwaita fallbacks, and sets font and cursor defaults.
- `gtk.css`: imports the generated palette and strips leftover client-side borders.
- `matugen.css`: overwritten by `matugen` on every wallpaper or mode switch so gtk3 windows match the active theme instead of defaulting to white.
- `bookmarks`: pinned directory shortcuts for gtk file dialogs.

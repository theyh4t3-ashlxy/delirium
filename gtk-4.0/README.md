# gtk-4.0

css and settings overrides for `libadwaita` apps.

libadwaita ships with no official theming api because gnome maintainers want every app to look identical. since upstream provides no clean toggle for custom colors or spacing, this directory applies user stylesheets directly at runtime.

## files

- `settings.ini`: enables dark mode and sets the gtk4 icon theme.
- `gtk.css` and `gtk-dark.css`: stylesheet overrides adjusting libadwaita padding, margins, corner radii, and contrast.
- `matugen.css`: written by `matugen` on every palette change and imported by `gtk.css` and `gtk-dark.css` so kde breeze does not overwrite `colors.css`.

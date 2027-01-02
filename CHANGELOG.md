# Changelog

## 0.1.2

- A Downloads tile, when the box has [offline-downloads](https://github.com/togetherings-org/offline-downloads).
- The Phone apps tile is now Android apps, at `/downloads/android`. It needs
  [offline-android-apps](https://github.com/togetherings-org/offline-android-apps) 0.3.0, the new name of Offline app store.
- The same blue as Edugame, in the light and dark themes. In the dark theme, links and outlines are a lighter blue, so they're
  easy to see. The menu has a thin light outline on other apps' pages, so it stands out from a blue header like Nextcloud's.

## 0.1.1

- Calibre-Web can be at another address than `/books`, such as `/library` (IIAB's `calibreweb_url1`). Front Desk reads it
  from the box, for the tiles, the search, signing in, and the Passwords page.

## 0.1.0

- The first version, moved out of [Faya Spot's recipe](https://github.com/togetherings-org/faya-spot) so it works on any
  Internet-in-a-Box, in four parts that can each be turned on or off: Home page, Menu, Sign in with Kolibri, and Admin
  passwords.
- Turning on Sign in with Kolibri turns on Menu too, which it needs. On a new install, Sign in with Kolibri and Admin
  passwords start only when someone says so, since they change how people sign in.
- One shared step adds every script to the box's pages. Other projects can add theirs with a small file.
- If the web server doesn't accept the new settings, its files go back to how they were.
- The home page's starting groups can come from a file of your own.
- One Calibre-Web library for everything, in place of Faya Spot's second one for videos (togetherings-org/faya-spot#61): the
  Books and Videos tiles open its page for each, and the menu knows which one you're in.
